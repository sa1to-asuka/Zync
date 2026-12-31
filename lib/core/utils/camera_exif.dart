part of 'raw_range_preview.dart';

/// Read the primary TIFF, EXIF, and GPS directories. Nikon's embedded JPEG
/// often omits exposure tags and can have its own, unrelated TIFF directory.
class CameraExif {
  CameraExif._(
    this.date,
    this.metadata, {
    this.preciseCaptureDate,
    this.nikonContinuous,
  });
  final String? preciseCaptureDate;
  final bool? nikonContinuous;
  final String date;
  final PhotoMetadata metadata;

  factory CameraExif.fromDate(String date) => CameraExif._(
    date,
    PhotoMetadata(capturedDate: formatCaptureDate(date), width: 0, height: 0),
  );

  static Future<CameraExif?> fromBytes(
    Uint8List bytes, {
    bool includeDimensions = false,
  }) => read(
    bytes.length,
    (offset, length) async =>
        Uint8List.sublistView(bytes, offset, offset + length),
    () => true,
    includeDimensions: includeDimensions,
  );

  static Future<CameraExif?> read(
    int size,
    Future<Uint8List> Function(int, int) readRange,
    bool Function() active, {
    bool includeDimensions = false,
  }) async {
    if (size < 8 || !active()) return null;
    final source = RawRangePreview(
      size,
      readRange,
      active,
      maxBytes: 32 * 1024,
    );
    return _ExifReader(source, includeDimensions: includeDimensions).extract();
  }
}

class _ExifReader {
  _ExifReader(this.source, {required this.includeDimensions})
    : limit = source.fileSize;
  final RawRangePreview source;
  final bool includeDimensions;
  final tags = <int, String>{};
  int width = 0;
  int height = 0;
  int base = 0;
  int? gpsIfdOffset;
  bool? nikonContinuous;
  double? latitude;
  double? longitude;
  double? altitude;
  int limit;
  late Endian order;

  Future<CameraExif?> extract() async {
    try {
      final head = await source._readMetadata(0, 8);
      if (head[0] == 0xff && head[1] == 0xd8) {
        try {
          await _readJpegMarkers();
        } catch (_) {
          // The EXIF segment can still be usable if a later marker is not.
        }
        if (base == 0) return _result();
      } else if (includeDimensions &&
          ByteData.sublistView(head).getUint32(0) == 0x89504e47 &&
          ByteData.sublistView(head).getUint32(4) == 0x0d0a1a0a) {
        final header = ByteData.sublistView(await source._readMetadata(8, 16));
        if (header.getUint32(0) == 13 && header.getUint32(4) == 0x49484452) {
          width = header.getUint32(8);
          height = header.getUint32(12);
        }
        return _result();
      }
      final header = ByteData.sublistView(await _at(0, 8));
      order = switch (header.getUint16(0)) {
        0x4949 => Endian.little,
        0x4d4d => Endian.big,
        _ => throw const FormatException('Invalid TIFF order'),
      };
      if (header.getUint16(2, order) != 42) return null;
      final first = header.getUint32(4, order);
      final exif = await _directory(first);
      if (exif != null && exif != first) await _directory(exif);
      final gps = gpsIfdOffset;
      if (gps != null) await _readGpsDirectory(gps);
    } catch (_) {
      // A missing secondary directory must not discard a usable primary date.
    }
    return _result();
  }

  CameraExif? _result() {
    if (!source.isActive()) return null;
    if (includeDimensions && (width == 0 || height == 0)) {
      width = int.tryParse(tags[0xa002] ?? '') ?? 0;
      height = int.tryParse(tags[0xa003] ?? '') ?? 0;
    }
    if (tags.isEmpty &&
        (width == 0 || height == 0) &&
        (latitude == null || longitude == null)) {
      return null;
    }
    final date = tags[0x9003] ?? tags[0x9004] ?? tags[0x0132] ?? '';
    final orientation = int.tryParse(tags[0x0112] ?? '') ?? 1;
    final subSecond = tags[0x9291];
    final precise =
        tags[0x9003] != null &&
            subSecond != null &&
            RegExp(r'^\d{1,6}$').hasMatch(subSecond)
        ? '$date.$subSecond'
        : null;
    return CameraExif._(
      date,
      ExifHelper.fromCameraTags(tags, date).copyWith(
        orientation: orientation,
        width: width,
        height: height,
        latitude: latitude,
        longitude: longitude,
        altitude: altitude,
      ),
      preciseCaptureDate: precise,
      nikonContinuous: nikonContinuous,
    );
  }

  Future<void> _readJpegMarkers() async {
    const frameMarkers = {
      0xc0,
      0xc1,
      0xc2,
      0xc3,
      0xc5,
      0xc6,
      0xc7,
      0xc9,
      0xca,
      0xcb,
      0xcd,
      0xce,
      0xcf,
    };
    var pos = 2;
    for (var i = 0; i < 64 && pos + 4 <= source.fileSize; i++) {
      final marker = await source._readMetadata(pos, 4);
      if (marker[0] != 0xff || marker[1] == 0xda || marker[1] == 0xd9) {
        return;
      }
      if (marker[1] == 0xff) {
        pos++;
        continue;
      }
      final length = (marker[2] << 8) | marker[3];
      final end = pos + 2 + length;
      if (length < 2 || end > source.fileSize) return;
      if (base == 0 && marker[1] == 0xe1 && length >= 16) {
        final id = await source._readMetadata(pos + 4, 6);
        if (String.fromCharCodes(id) == 'Exif\x00\x00') {
          base = pos + 10;
          limit = end;
        }
      } else if (includeDimensions &&
          frameMarkers.contains(marker[1]) &&
          length >= 8) {
        final frame = ByteData.sublistView(
          await source._readMetadata(pos + 5, 4),
        );
        height = frame.getUint16(0);
        width = frame.getUint16(2);
      }
      if (base != 0 && (!includeDimensions || width > 0)) return;
      pos = end;
    }
  }

  Future<Uint8List> _at(int relative, int length) {
    if (base + relative + length > limit) {
      throw const FormatException('Bad EXIF offset');
    }
    return source._readMetadata(base + relative, length);
  }

  Future<int?> _directory(int offset) async {
    if (offset < 8) return null;
    final count = ByteData.sublistView(await _at(offset, 2))
        .getUint16(0, order);
    if (count == 0 || count > 512) return null;
    final bytes = await _at(offset + 2, count * 12);
    final table = ByteData.sublistView(bytes);
    int? exif;
    for (var pos = 0; pos < bytes.length; pos += 12) {
      final tag = table.getUint16(pos, order);
      final type = table.getUint16(pos + 2, order);
      final n = table.getUint32(pos + 4, order);
      final value = table.getUint32(pos + 8, order);
      if (tag == 0x8769 && n == 1 && type == 4) {
        exif = value;
      } else if (tag == 0x8825 && n == 1 && type == 4) {
        gpsIfdOffset = value;
      } else if (tag == 0x927c &&
          type == 7 &&
          n >= 18 &&
          value >= 8 &&
          base + value + n <= limit) {
        await _readNikonShootingMode(value, n);
      } else if (const {
        0x010f,
        0x0110,
        0xa434,
        0x0132,
        0x9003,
        0x9004,
        0x9291,
      }.contains(tag)) {
        if (type != 2 || n == 0 || n > 256) continue;
        if (n > 4 && (value < 8 || base + value + n > limit)) continue;
        final data = n <= 4
            ? Uint8List.sublistView(bytes, pos + 8, pos + 8 + n)
            : await _at(value, n);
        final text = String.fromCharCodes(data.takeWhile((v) => v != 0)).trim();
        if (text.isEmpty) continue;
        if (const {0x0132, 0x9003, 0x9004}.contains(tag) &&
            captureDateSortKey(text) == null) {
          continue;
        }
        tags[tag] = text;
      } else if (n == 1 &&
          (tag == 0x8827 ||
              tag == 0x8833 ||
              includeDimensions &&
                  (tag == 0x0112 || tag == 0xa002 || tag == 0xa003))) {
        if (type != 3 && type != 4) continue;
        final scalar = type == 3 ? table.getUint16(pos + 8, order) : value;
        if (scalar > 0 && scalar != 65535) tags[tag] = scalar.toString();
      } else if (const {0x829a, 0x829d, 0x920a}.contains(tag) &&
          type == 5 &&
          n == 1) {
        if (value < 8 || base + value + 8 > limit) continue;
        final ratio = ByteData.sublistView(await _at(value, 8));
        final numerator = ratio.getUint32(0, order);
        final denominator = ratio.getUint32(4, order);
        if (numerator > 0 && denominator > 0) {
          tags[tag] = '$numerator/$denominator';
        }
      }
    }
    return exif;
  }

  Future<void> _readNikonShootingMode(int offset, int length) async {
    final header = await _at(offset, 18);
    if (String.fromCharCodes(header.take(6)) != 'Nikon\u0000' || header[6] != 2)
      return;
    final data = ByteData.sublistView(header, 10);
    final endian = switch (data.getUint16(0)) {
      0x4949 => Endian.little,
      0x4d4d => Endian.big,
      _ => null,
    };
    if (endian == null || data.getUint16(2, endian) != 42) return;
    final entries = data.getUint32(4, endian) + 10;
    if (entries < 18 || entries + 2 > length) return;
    final count = ByteData.sublistView(await _at(offset + entries, 2))
        .getUint16(0, endian);
    if (count > 256 || entries + 2 + count * 12 > length) return;
    final ifd = ByteData.sublistView(
      await _at(offset + entries + 2, count * 12),
    );
    for (var pos = 0; pos < ifd.lengthInBytes; pos += 12) {
      if (ifd.getUint16(pos, endian) == 0x89 &&
          ifd.getUint16(pos + 2, endian) == 3 &&
          ifd.getUint32(pos + 4, endian) == 1) {
        nikonContinuous = (ifd.getUint16(pos + 8, endian) & 1) != 0;
        return;
      }
    }
  }

  Future<void> _readGpsDirectory(int offset) async {
    if (offset < 8) return;
    final count = ByteData.sublistView(await _at(offset, 2))
        .getUint16(0, order);
    if (count == 0 || count > 128) return;
    final bytes = await _at(offset + 2, count * 12);
    final table = ByteData.sublistView(bytes);
    String? latitudeRef;
    String? longitudeRef;
    List<double>? latitudeParts;
    List<double>? longitudeParts;
    int? altitudeRef;
    double? altitudeValue;

    for (var pos = 0; pos < bytes.length; pos += 12) {
      final tag = table.getUint16(pos, order);
      final type = table.getUint16(pos + 2, order);
      final n = table.getUint32(pos + 4, order);
      final value = table.getUint32(pos + 8, order);
      if ((tag == 0x0001 || tag == 0x0003) && type == 2 && n > 0 && n <= 8) {
        final data = n <= 4
            ? Uint8List.sublistView(bytes, pos + 8, pos + 8 + n)
            : await _at(value, n);
        final text = String.fromCharCodes(data.takeWhile((byte) => byte != 0));
        if (tag == 0x0001) latitudeRef = text;
        if (tag == 0x0003) longitudeRef = text;
      } else if ((tag == 0x0002 || tag == 0x0004) && type == 5 && n == 3) {
        final parts = await _readGpsRationals(value, n);
        if (tag == 0x0002) latitudeParts = parts;
        if (tag == 0x0004) longitudeParts = parts;
      } else if (tag == 0x0005 && type == 1 && n == 1) {
        altitudeRef = bytes[pos + 8];
      } else if (tag == 0x0006 && type == 5 && n == 1) {
        final values = await _readGpsRationals(value, n);
        if (values.isNotEmpty) altitudeValue = values.first;
      }
    }

    latitude = _coordinateFromGps(latitudeParts, latitudeRef, 90);
    longitude = _coordinateFromGps(longitudeParts, longitudeRef, 180);
    if (altitudeValue != null) {
      altitude = altitudeRef == 1 ? -altitudeValue : altitudeValue;
    }
  }

  Future<List<double>> _readGpsRationals(int offset, int count) async {
    if (offset < 8 || count <= 0 || base + offset + count * 8 > limit) {
      return const [];
    }
    final data = ByteData.sublistView(await _at(offset, count * 8));
    final values = <double>[];
    for (var index = 0; index < count; index++) {
      final numerator = data.getUint32(index * 8, order);
      final denominator = data.getUint32(index * 8 + 4, order);
      if (denominator == 0) return const [];
      values.add(numerator / denominator);
    }
    return values;
  }

  double? _coordinateFromGps(List<double>? parts, String? ref, int max) {
    if (parts == null ||
        parts.length != 3 ||
        parts.any((part) => !part.isFinite || part < 0) ||
        ref == null ||
        (max == 90 && !const {'N', 'S'}.contains(ref)) ||
        (max == 180 && !const {'E', 'W'}.contains(ref))) {
      return null;
    }
    var value = parts[0] + parts[1] / 60 + parts[2] / 3600;
    if (value > max) return null;
    if (ref == 'S' || ref == 'W') value = -value;
    return value;
  }
}
