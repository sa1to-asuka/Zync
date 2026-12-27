import 'dart:collection';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'capture_date.dart';
import 'exif_helper.dart';

part 'camera_exif.dart';

/// Reads narrow ranges from a TIFF-based RAW and returns a full-resolution
/// embedded JPEG without downloading or decoding the RAW image plane.
class RawRangePreview {
  RawRangePreview(
    this.fileSize,
    this.read,
    this.isActive, {
    this.maxBytes = 24 * 1024 * 1024,
  });

  final int fileSize;
  final Future<Uint8List> Function(int offset, int length) read;
  final bool Function() isActive;
  final int maxBytes;

  static const int _blockSize = 4096;
  static const int _payloadBlockSize = 512 * 1024;
  static const int _maxIfds = 32;
  static const int _maxCandidates = 64;
  static const int _maxJpegBytes = 16 * 1024 * 1024;
  static const int _maxDirectoryBytes = 1024 * 1024;

  final LinkedHashMap<int, Uint8List> _blocks = LinkedHashMap<int, Uint8List>();
  int _downloaded = 0;
  int _directoryBytes = 0;
  late Endian _endian;

  Future<Uint8List?> extract() async {
    if (fileSize < 8 || !isActive()) return null;
    try {
      final header = await _readMetadata(0, 8);
      final byteOrder = (header[0] << 8) | header[1];
      _endian = switch (byteOrder) {
        0x4949 => Endian.little,
        0x4d4d => Endian.big,
        _ => throw const FormatException('not a TIFF container'),
      };
      if (_u16(header, 2) != 42) return null;

      final pending = <int>[_u32(header, 4)];
      final visited = <int>{};
      final candidates = <_JpegCandidate>[];
      var inspected = 0;
      while (pending.isNotEmpty &&
          inspected < _maxIfds &&
          candidates.length < _maxCandidates &&
          isActive()) {
        final offset = pending.removeLast();
        if (offset < 8 || offset + 6 > fileSize || !visited.add(offset)) {
          continue;
        }
        inspected++;
        final countData = await _readDirectory(offset, 2);
        final count = _u16(countData, 0);
        if (count == 0 || count > 512) continue;
        final directory = await _readDirectory(offset + 2, count * 12 + 4);
        final next = _u32(directory, count * 12);
        if (next != 0) pending.add(next);

        final integerTags = <int, int>{};
        for (var i = 0; i < count; i++) {
          final entry = i * 12;
          final tag = _u16(directory, entry);
          final type = _u16(directory, entry + 2);
          final length = _u32(directory, entry + 4);
          if (tag == 330) {
            pending.addAll(
              await _offsets(directory, entry, type, length, maxItems: 16),
            );
            continue;
          }
          if (tag == 34665) {
            final exifOffset = _singleInteger(directory, entry, type, length);
            if (exifOffset != null) pending.add(exifOffset);
            continue;
          }
          final value = _singleInteger(directory, entry, type, length);
          if (value != null) integerTags[tag] = value;
        }

        final shortOffset = integerTags[513];
        final shortLength = integerTags[514];
        if (shortOffset != null && shortLength != null) {
          candidates.add(
            _JpegCandidate(<_ByteRange>[_ByteRange(shortOffset, shortLength)]),
          );
        }

        final compression = integerTags[259];
        if (compression == 6 || compression == 7) {
          final offsets = await _offsetsAt(
            directory,
            count,
            273,
            maxItems: 256,
          );
          final lengths = await _offsetsAt(
            directory,
            count,
            279,
            maxItems: 256,
          );
          if (offsets.isNotEmpty && offsets.length == lengths.length) {
            final ranges = <_ByteRange>[
              for (var i = 0; i < offsets.length; i++)
                if (lengths[i] > 0) _ByteRange(offsets[i], lengths[i]),
            ];
            if (ranges.isNotEmpty) candidates.add(_JpegCandidate(ranges));
          }
        }
      }

      candidates.sort((a, b) => b.length.compareTo(a.length));
      final tried = <_JpegCandidate>{};
      for (final candidate in candidates) {
        if (!isActive()) return null;
        if (!tried.add(candidate) ||
            !candidate.isPlausible(fileSize, _maxJpegBytes)) {
          continue;
        }
        if (_downloaded + candidate.length > maxBytes) {
          continue;
        }
        final builder = BytesBuilder(copy: false);
        for (final range in _contiguousRanges(candidate.ranges)) {
          var offset = range.offset;
          var remaining = range.length;
          while (remaining > 0) {
            final length = math.min(_payloadBlockSize, remaining);
            builder.add(await _readPayload(offset, length));
            offset += length;
            remaining -= length;
          }
        }
        final data = builder.takeBytes();
        if (!_hasValidJpegEnds(data) || !await _canDecode(data)) continue;
        return data;
      }
    } catch (_) {
      // Unsupported RAW layouts retain the existing thumbnail fallback.
    }
    return null;
  }

  Future<Uint8List> _readDirectory(int offset, int length) async {
    if (length <= 0 || _directoryBytes + length > _maxDirectoryBytes) {
      throw const FormatException('TIFF directory limit exceeded');
    }
    _directoryBytes += length;
    return _readMetadata(offset, length);
  }

  /// TIFF directories are small and clustered, so cache them in 4 KiB blocks.
  /// Embedded JPEG data is intentionally read separately in large payload
  /// chunks; caching it in 4 KiB blocks would turn a normal preview into
  /// thousands of PTP round trips.
  Future<Uint8List> _readMetadata(int offset, int length) async {
    _validateRange(offset, length);
    final firstBlock = offset ~/ _blockSize;
    final lastBlock = (offset + length - 1) ~/ _blockSize;
    for (var block = firstBlock; block <= lastBlock; block++) {
      await _loadBlock(block);
    }
    final output = Uint8List(length);
    for (var block = firstBlock; block <= lastBlock; block++) {
      final data = _blocks[block]!;
      final blockStart = block * _blockSize;
      final from = math.max(offset, blockStart);
      final to = math.min(offset + length, blockStart + data.length);
      output.setRange(from - offset, to - offset, data, from - blockStart);
    }
    return output;
  }

  Future<Uint8List> _readPayload(int offset, int length) async {
    _validateRange(offset, length);
    if (_downloaded + length > maxBytes) {
      throw const FormatException('RAW preview byte budget exceeded');
    }
    final data = await read(offset, length);
    if (!isActive()) throw StateError('cancelled');
    if (data.length != length) {
      throw const FormatException('invalid camera range length');
    }
    _downloaded += data.length;
    return data;
  }

  void _validateRange(int offset, int length) {
    if (!isActive()) throw StateError('cancelled');
    if (offset < 0 || length <= 0 || offset + length > fileSize) {
      throw const FormatException('range outside file');
    }
  }

  Future<void> _loadBlock(int index) async {
    if (_blocks.containsKey(index)) {
      final hit = _blocks.remove(index)!;
      _blocks[index] = hit;
      return;
    }
    final offset = index * _blockSize;
    final length = math.min(_blockSize, fileSize - offset);
    if (_downloaded + length > maxBytes) {
      throw const FormatException('RAW preview byte budget exceeded');
    }
    final data = await read(offset, length);
    if (!isActive()) throw StateError('cancelled');
    if (data.length != length) {
      throw const FormatException('invalid camera range length');
    }
    _downloaded += data.length;
    _blocks[index] = data;
  }

  int _u16(Uint8List data, int offset) =>
      ByteData.sublistView(data).getUint16(offset, _endian);

  int _u32(Uint8List data, int offset) =>
      ByteData.sublistView(data).getUint32(offset, _endian);

  int? _singleInteger(Uint8List directory, int entry, int type, int count) {
    if (count != 1) return null;
    if (type == 3) return _u16(directory, entry + 8);
    if (type == 4 || type == 13) {
      return _u32(directory, entry + 8);
    }
    return null;
  }

  Future<List<int>> _offsets(
    Uint8List directory,
    int entry,
    int type,
    int count, {
    required int maxItems,
  }) async {
    if (!const <int>{3, 4, 13}.contains(type) ||
        count < 1 ||
        count > maxItems) {
      return const <int>[];
    }
    final itemSize = type == 3 ? 2 : 4;
    final byteCount = count * itemSize;
    final data = byteCount <= 4
        ? Uint8List.sublistView(directory, entry + 8, entry + 8 + byteCount)
        : await _readDirectory(_u32(directory, entry + 8), byteCount);
    final view = ByteData.sublistView(data);
    return <int>[
      for (var i = 0; i < count; i++)
        type == 3
            ? view.getUint16(i * 2, _endian)
            : view.getUint32(i * 4, _endian),
    ];
  }

  Future<List<int>> _offsetsAt(
    Uint8List directory,
    int count,
    int wantedTag, {
    required int maxItems,
  }) async {
    var entry = -1;
    for (var i = 0; i < count; i++) {
      if (_u16(directory, i * 12) == wantedTag) {
        entry = i * 12;
        break;
      }
    }
    if (entry < 0) return const <int>[];
    final type = _u16(directory, entry + 2);
    final itemCount = _u32(directory, entry + 4);
    return _offsets(directory, entry, type, itemCount, maxItems: maxItems);
  }

  static bool _hasValidJpegEnds(Uint8List data) =>
      data.length >= 4 &&
      data[0] == 0xff &&
      data[1] == 0xd8 &&
      data[data.length - 2] == 0xff &&
      data[data.length - 1] == 0xd9;

  /// Merge only truly adjacent TIFF strips. Sorting here would silently
  /// reorder a valid strip sequence, while touching a gap would copy unrelated
  /// RAW data into the reconstructed JPEG.
  static List<_ByteRange> _contiguousRanges(List<_ByteRange> ranges) {
    if (ranges.length < 2) return ranges;
    final merged = <_ByteRange>[ranges.first];
    for (var i = 1; i < ranges.length; i++) {
      final previous = merged.last;
      final current = ranges[i];
      if (previous.offset + previous.length == current.offset) {
        merged[merged.length - 1] = _ByteRange(
          previous.offset,
          previous.length + current.length,
        );
      } else {
        merged.add(current);
      }
    }
    return merged;
  }

  Future<bool> _canDecode(Uint8List jpeg) async {
    ui.Codec? codec;
    ui.FrameInfo? frame;
    try {
      codec = await ui.instantiateImageCodec(
        jpeg,
        targetWidth: 64,
        allowUpscaling: false,
      );
      frame = await codec.getNextFrame();
      return frame.image.width > 0 && frame.image.height > 0;
    } catch (_) {
      return false;
    } finally {
      frame?.image.dispose();
      codec?.dispose();
    }
  }
}

class _ByteRange {
  const _ByteRange(this.offset, this.length);

  final int offset;
  final int length;

  bool isPlausible(int fileSize, int maxBytes) =>
      offset >= 8 &&
      length >= 1 &&
      offset + length <= fileSize &&
      length <= maxBytes;

  @override
  bool operator ==(Object other) =>
      other is _ByteRange && offset == other.offset && length == other.length;

  @override
  int get hashCode => Object.hash(offset, length);
}

class _JpegCandidate {
  const _JpegCandidate(this.ranges);

  final List<_ByteRange> ranges;

  int get length => ranges.fold<int>(0, (sum, range) => sum + range.length);

  bool isPlausible(int fileSize, int maxBytes) {
    if (ranges.isEmpty || length > maxBytes) return false;
    if (ranges.any((range) => !range.isPlausible(fileSize, maxBytes))) {
      return false;
    }
    final sorted = List<_ByteRange>.of(ranges)
      ..sort((a, b) => a.offset.compareTo(b.offset));
    for (var i = 1; i < sorted.length; i++) {
      if (sorted[i - 1].offset + sorted[i - 1].length > sorted[i].offset) {
        return false;
      }
    }
    return true;
  }

  @override
  bool operator ==(Object other) {
    if (other is! _JpegCandidate || other.ranges.length != ranges.length) {
      return false;
    }
    for (var i = 0; i < ranges.length; i++) {
      if (ranges[i] != other.ranges[i]) return false;
    }
    return true;
  }

  @override
  int get hashCode => Object.hashAll(ranges);
}
