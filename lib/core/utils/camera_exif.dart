part of 'raw_range_preview.dart';

/// Only follow the primary TIFF and EXIF directories. Nikon's embedded JPEG
/// often omits exposure tags and can have its own, unrelated TIFF directory.
class CameraExif {
  CameraExif._(this.date, this.metadata);
  final String date;
  final PhotoMetadata metadata;

  factory CameraExif.fromDate(String date) => CameraExif._(
    date,
    PhotoMetadata(capturedDate: formatCaptureDate(date)),
  );

  static Future<CameraExif?> fromBytes(Uint8List bytes) => read(
    bytes.length,
    (offset, length) async =>
        Uint8List.sublistView(bytes, offset, offset + length),
    () => true,
  );

  static Future<CameraExif?> read(
    int size,
    Future<Uint8List> Function(int, int) readRange,
    bool Function() active,
  ) async {
    if (size < 8 || !active()) return null;
    final source = RawRangePreview(
      size,
      readRange,
      active,
      maxBytes: 32 * 1024,
    );
    return _ExifReader(source).extract();
  }
}

class _ExifReader {
  _ExifReader(this.source) : limit = source.fileSize;
  final RawRangePreview source;
  final tags = <int, String>{};
  int base = 0;
  int limit;
  late Endian order;

  Future<CameraExif?> extract() async {
    try {
      final head = await source._readMetadata(0, 8);
      if (head[0] == 0xff && head[1] == 0xd8) {
        if (!await _locateApp1()) return null;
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
    } catch (_) {
      // A missing secondary directory must not discard a usable primary date.
    }
    if (tags.isEmpty || !source.isActive()) return null;
    final date = tags[0x9003] ?? tags[0x9004] ?? tags[0x0132] ?? '';
    return CameraExif._(date, ExifHelper.fromCameraTags(tags, date));
  }

  Future<bool> _locateApp1() async {
    var pos = 2;
    for (var i = 0; i < 64 && pos + 4 <= limit; i++) {
      final marker = await source._readMetadata(pos, 4);
      if (marker[0] != 0xff || marker[1] == 0xda || marker[1] == 0xd9) {
        return false;
      }
      if (marker[1] == 0xff) {
        pos++;
        continue;
      }
      final length = (marker[2] << 8) | marker[3];
      final end = pos + 2 + length;
      if (length < 2 || end > limit) return false;
      if (marker[1] == 0xe1 && length >= 16) {
        final id = await source._readMetadata(pos + 4, 6);
        if (String.fromCharCodes(id) == 'Exif\x00\x00') {
          base = pos + 10;
          limit = end;
          return true;
        }
      }
      pos = end;
    }
    return false;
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
      } else if (const {
        0x010f,
        0x0110,
        0xa434,
        0x0132,
        0x9003,
        0x9004,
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
      } else if ((tag == 0x8827 || tag == 0x8833) && n == 1) {
        if (type != 3 && type != 4) continue;
        final iso = type == 3 ? table.getUint16(pos + 8, order) : value;
        if (iso > 0 && iso != 65535) tags[tag] = iso.toString();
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
}
