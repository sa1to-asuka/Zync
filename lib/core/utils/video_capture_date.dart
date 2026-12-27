import 'dart:collection';
import 'dart:math' as math;
import 'dart:typed_data';

import 'capture_date.dart';

/// 分段读取 MP4/MOV 容器元数据并提取拍摄时间（相机本地墙钟）。
///
/// 优先级：
/// 1. 尼康 `moov/udta/NCDT/NCTG` 内嵌原始拍摄时间（`0x11`/`0x12`/`0x1002`）。
/// 2. QuickTime `©day` 或 `moov/meta` 的 `com.apple.quicktime.creationdate`
///    （带时区或本地墙钟字符串，保留拍摄地当地时间）。
/// 3. `moov/mvhd` 创建时间（1904-01-01 UTC 纪元），若容器内含尼康时区（`0x19`）
///    则按拍摄地时区换算，否则按设备当前系统时区换算。
class VideoCaptureDate {
  VideoCaptureDate._();

  static const int _blockSize = 4096;
  static const int _defaultMaxBytes = 256 * 1024;
  static const int _maxTopLevelBoxes = 128;
  static const int _maxChildBoxes = 128;
  static const int _maxNctgEntries = 256;
  static const int _maxNctgBytes = 64 * 1024;
  static const int _maxMetaBytes = 64 * 1024;
  static const int _maxMvhdBytes = 128;

  /// 从完整字节缓冲中读取视频拍摄时间，格式为 `YYYY:MM:DD HH:MM:SS`。
  static Future<String?> fromBytes(
    Uint8List bytes, {
    DateTime Function(DateTime utc)? toLocal,
  }) => read(
    bytes.length,
    (offset, length) async =>
        Uint8List.sublistView(bytes, offset, offset + length),
    () => true,
    toLocal: toLocal,
  );

  /// 按范围分段读取视频元数据，跳过 `mdat` 主体以兼容大文件和 Wi-Fi/USB 传输。
  static Future<String?> read(
    int size,
    Future<Uint8List> Function(int offset, int length) readRange,
    bool Function() active, {
    int maxBytes = _defaultMaxBytes,
    DateTime Function(DateTime utc)? toLocal,
  }) async {
    if (size < 16 || !active()) return null;
    final reader = _IsoBmffDateReader(
      size: size,
      readRange: readRange,
      active: active,
      maxBytes: maxBytes,
      toLocal: toLocal ?? (utc) => utc.toLocal(),
    );
    return reader.extract();
  }
}

class _BoxHeader {
  const _BoxHeader({
    required this.type,
    required this.offset,
    required this.headerSize,
    required this.totalSize,
  });

  final String type;
  final int offset;
  final int headerSize;
  final int totalSize;

  int get bodyOffset => offset + headerSize;
  int get bodySize => totalSize - headerSize;
  int get end => offset + totalSize;
}

class _IsoBmffDateReader {
  _IsoBmffDateReader({
    required this.size,
    required this.readRange,
    required this.active,
    required this.maxBytes,
    required this.toLocal,
  });

  final int size;
  final Future<Uint8List> Function(int offset, int length) readRange;
  final bool Function() active;
  final int maxBytes;
  final DateTime Function(DateTime utc) toLocal;

  final LinkedHashMap<int, Uint8List> _blocks = LinkedHashMap<int, Uint8List>();
  int _downloaded = 0;

  String? _nikonDateOriginal;
  String? _nikonDateDigitized;
  String? _nikonDateAlt;
  int? _nikonZoneOffsetMinutes;
  String? _containerDateWithZone;
  String? _containerLocalDate;
  DateTime? _mvhdUtc;

  Future<String?> extract() async {
    try {
      final moov = await _findTopLevelMoov();
      if (moov == null || !active()) return null;
      await _parseMoov(moov);
    } catch (_) {
      // 忽略截断、越界或部分子盒损坏，保留已解析出的有效日期。
    }
    if (!active()) return null;
    return _resolveBestDate();
  }

  String? _resolveBestDate() {
    final nikon = _nikonDateOriginal ?? _nikonDateDigitized ?? _nikonDateAlt;
    if (nikon != null) return nikon;

    if (_containerDateWithZone != null) return _containerDateWithZone;
    if (_containerLocalDate != null) return _containerLocalDate;

    final mvhd = _mvhdUtc;
    if (mvhd != null) {
      if (_nikonZoneOffsetMinutes != null) {
        final wall = mvhd.add(Duration(minutes: _nikonZoneOffsetMinutes!));
        return _formatWallClock(wall);
      }
      final local = toLocal(mvhd);
      return _formatWallClock(local);
    }
    return null;
  }

  Future<_BoxHeader?> _findTopLevelMoov() async {
    var pos = 0;
    var visited = 0;
    var sawKnownTopBox = false;
    while (pos + 8 <= size &&
        visited < VideoCaptureDate._maxTopLevelBoxes &&
        active()) {
      final box = await _readBoxHeader(pos, size);
      if (box == null) break;
      visited++;
      if (_isKnownTopLevelBox(box.type)) {
        sawKnownTopBox = true;
      } else if (visited == 1 && !sawKnownTopBox) {
        return null;
      }
      if (box.type == 'moov') return box;
      if (box.end <= pos) break;
      pos = box.end;
    }
    return null;
  }

  static bool _isKnownTopLevelBox(String type) {
    return const <String>{
      'ftyp',
      'moov',
      'mdat',
      'free',
      'skip',
      'wide',
      'uuid',
      'meta',
      'pdin',
      'moof',
      'mfra',
      'styp',
      'sidx',
      'junk',
      'pict',
      'pnot',
    }.contains(type);
  }

  Future<void> _parseMoov(_BoxHeader moov) async {
    var pos = moov.bodyOffset;
    final end = moov.end;
    var count = 0;
    while (pos + 8 <= end &&
        count < VideoCaptureDate._maxChildBoxes &&
        active()) {
      final child = await _readBoxHeader(pos, end);
      if (child == null) break;
      count++;
      try {
        if (child.type == 'mvhd' && _mvhdUtc == null) {
          await _parseMvhd(child);
        } else if (child.type == 'udta') {
          await _parseUdta(child);
        } else if (child.type == 'meta') {
          await _parseMeta(child);
        }
      } catch (_) {
        // 单个子盒异常不应中断其他元数据的解析。
      }
      if (child.end <= pos) break;
      pos = child.end;
    }
  }

  Future<void> _parseMvhd(_BoxHeader box) async {
    if (box.bodySize < 20) return;
    final length = math.min(box.bodySize, VideoCaptureDate._maxMvhdBytes);
    final bytes = await _read(box.bodyOffset, length);
    if (bytes.length < 12) return;
    final data = ByteData.sublistView(bytes);
    final version = bytes[0];
    int seconds = 0;
    if (version == 0) {
      if (bytes.length < 8) return;
      seconds = data.getUint32(4, Endian.big);
    } else if (version == 1) {
      if (bytes.length < 12) return;
      final high = data.getUint32(4, Endian.big);
      final low = data.getUint32(8, Endian.big);
      seconds = (high << 32) | low;
    } else {
      return;
    }
    if (seconds <= 0) return;
    // QuickTime / ISO BMFF 纪元为 1904-01-01 00:00:00 UTC。
    // 过滤 1970 年之前（未校时默认值）和 2100 年之后的异常值。
    const minValidSeconds = 2082844800; // 1970-01-01 UTC
    const maxValidSeconds = 6185174400; // 2100-01-01 UTC
    if (seconds < minValidSeconds || seconds > maxValidSeconds) return;
    final utc = DateTime.utc(1904, 1, 1).add(Duration(seconds: seconds));
    if (utc.year < 1970 || utc.year > 2099) return;
    _mvhdUtc = utc;
  }

  Future<void> _parseUdta(_BoxHeader udta) async {
    var pos = udta.bodyOffset;
    final end = udta.end;
    var count = 0;
    while (pos + 8 <= end &&
        count < VideoCaptureDate._maxChildBoxes &&
        active()) {
      final child = await _readBoxHeader(pos, end);
      if (child == null) break;
      count++;
      try {
        if (child.type == 'NCDT') {
          await _parseNcdt(child);
        } else if (child.type == 'NCTG') {
          await _parseNctg(child);
        } else if (child.type == 'meta') {
          await _parseMeta(child);
        } else if (child.type == '\u00a9day') {
          await _parseQuickTimeDay(child);
        }
      } catch (_) {}
      if (child.end <= pos) break;
      pos = child.end;
    }
  }

  Future<void> _parseNcdt(_BoxHeader ncdt) async {
    var pos = ncdt.bodyOffset;
    final end = ncdt.end;
    var count = 0;
    while (pos + 8 <= end &&
        count < VideoCaptureDate._maxChildBoxes &&
        active()) {
      final child = await _readBoxHeader(pos, end);
      if (child == null) break;
      count++;
      if (child.type == 'NCTG') {
        await _parseNctg(child);
      }
      if (child.end <= pos) break;
      pos = child.end;
    }
  }

  Future<void> _parseNctg(_BoxHeader nctg) async {
    if (nctg.bodySize < 8 || nctg.bodySize > VideoCaptureDate._maxNctgBytes) {
      return;
    }
    final bytes = await _read(nctg.bodyOffset, nctg.bodySize);
    final view = ByteData.sublistView(bytes);
    var pos = 0;
    var entries = 0;
    while (pos + 8 <= bytes.length &&
        entries < VideoCaptureDate._maxNctgEntries) {
      final tag = view.getUint32(pos, Endian.big);
      final type = view.getUint16(pos + 4, Endian.big);
      final count = view.getUint16(pos + 6, Endian.big);
      pos += 8;
      entries++;

      final unitSize = _tiffTypeSize(type);
      if (unitSize == 0) break;
      final payloadLength = count * unitSize;
      if (payloadLength < 0 || pos + payloadLength > bytes.length) break;

      if (type == 2 && payloadLength > 0) {
        final text = _decodeAscii(bytes, pos, payloadLength);
        if (text.isNotEmpty) {
          if (tag == 0x11) {
            _nikonDateOriginal ??= _normalizeCameraWallDate(text);
          } else if (tag == 0x12) {
            _nikonDateDigitized ??= _normalizeCameraWallDate(text);
          } else if (tag == 0x1002) {
            _nikonDateAlt ??= _normalizeCameraWallDate(text);
          } else if (tag == 0x19) {
            _nikonZoneOffsetMinutes ??= _parseTimeZoneOffsetMinutes(text);
          }
        }
      }
      pos += payloadLength;
    }
  }

  Future<void> _parseQuickTimeDay(_BoxHeader box) async {
    if (box.bodySize < 4 || box.bodySize > 256) return;
    final bytes = await _read(box.bodyOffset, box.bodySize);
    if (bytes.length < 4) return;
    final view = ByteData.sublistView(bytes);
    // QuickTime 国际文本原子：uint16 length + uint16 language + text
    final textLen = view.getUint16(0, Endian.big);
    if (textLen > 0 && 4 + textLen <= bytes.length) {
      _recordContainerDate(_decodeAscii(bytes, 4, textLen));
      return;
    }
    _recordContainerDate(_decodeAscii(bytes, 0, bytes.length));
  }

  Future<void> _parseMeta(_BoxHeader meta) async {
    if (meta.bodySize < 8 || meta.bodySize > VideoCaptureDate._maxMetaBytes) {
      return;
    }
    final bytes = await _read(meta.bodyOffset, meta.bodySize);
    if (bytes.length < 12) return;
    final view = ByteData.sublistView(bytes);

    // `meta` 在 ISO BMFF 中为 FullBox（前 4 字节为 version+flags），在部分 QuickTime 中直接跟子盒。
    var start = 0;
    if (bytes.length >= 12 &&
        !_isPlausibleMetaChild(bytes, 0) &&
        _isPlausibleMetaChild(bytes, 4)) {
      start = 4;
    }

    final keys = <String>[];
    Uint8List? ilstBytes;
    var pos = start;
    var count = 0;
    while (pos + 8 <= bytes.length &&
        count < VideoCaptureDate._maxChildBoxes) {
      final boxSize = view.getUint32(pos, Endian.big);
      final boxType = String.fromCharCodes(bytes.sublist(pos + 4, pos + 8));
      if (boxSize < 8 || pos + boxSize > bytes.length) break;
      count++;
      if (boxType == 'keys' && boxSize >= 16) {
        final entryCount = view.getUint32(pos + 12, Endian.big);
        var kpos = pos + 16;
        final limit = pos + boxSize;
        for (var i = 0; i < entryCount && i < 128 && kpos + 8 <= limit; i++) {
          final keySize = view.getUint32(kpos, Endian.big);
          if (keySize < 8 || kpos + keySize > limit) break;
          final name = _decodeAscii(bytes, kpos + 8, keySize - 8);
          keys.add(name);
          kpos += keySize;
        }
      } else if (boxType == 'ilst' && boxSize > 8) {
        ilstBytes = Uint8List.sublistView(bytes, pos + 8, pos + boxSize);
      }
      pos += boxSize;
    }

    if (ilstBytes == null) return;
    final ilstView = ByteData.sublistView(ilstBytes);
    var ipos = 0;
    var itemCount = 0;
    while (ipos + 8 <= ilstBytes.length &&
        itemCount < VideoCaptureDate._maxChildBoxes) {
      final itemSize = ilstView.getUint32(ipos, Endian.big);
      if (itemSize < 8 || ipos + itemSize > ilstBytes.length) break;
      itemCount++;
      final keyIndex = ilstView.getUint32(ipos + 4, Endian.big);
      final rawType = String.fromCharCodes(
        ilstBytes.sublist(ipos + 4, ipos + 8),
      );
      final isCreationKey =
          rawType == '\u00a9day' ||
          (keyIndex >= 1 &&
              keyIndex <= keys.length &&
              keys[keyIndex - 1] == 'com.apple.quicktime.creationdate');
      if (isCreationKey) {
        final value = _extractIlstDataText(
          ilstBytes,
          ipos + 8,
          ipos + itemSize,
        );
        if (value != null) _recordContainerDate(value);
      }
      ipos += itemSize;
    }
  }

  static bool _isPlausibleMetaChild(Uint8List bytes, int offset) {
    if (offset + 8 > bytes.length) return false;
    final type = String.fromCharCodes(bytes.sublist(offset + 4, offset + 8));
    return const <String>{'hdlr', 'keys', 'ilst', 'free'}.contains(type);
  }

  static String? _extractIlstDataText(Uint8List bytes, int start, int end) {
    final view = ByteData.sublistView(bytes);
    var pos = start;
    while (pos + 16 <= end) {
      final size = view.getUint32(pos, Endian.big);
      if (size < 16 || pos + size > end) break;
      final type = String.fromCharCodes(bytes.sublist(pos + 4, pos + 8));
      if (type == 'data') {
        return _decodeAscii(bytes, pos + 16, size - 16);
      }
      pos += size;
    }
    return null;
  }

  void _recordContainerDate(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return;
    final match = _isoDateTimePattern.firstMatch(trimmed);
    if (match != null) {
      final year = int.tryParse(match.group(1) ?? '');
      final month = int.tryParse(match.group(2) ?? '');
      final day = int.tryParse(match.group(3) ?? '');
      final hour = int.tryParse(match.group(4) ?? '');
      final minute = int.tryParse(match.group(5) ?? '');
      final second = int.tryParse(match.group(6) ?? '') ?? 0;
      if (year == null ||
          month == null ||
          day == null ||
          hour == null ||
          minute == null) {
        return;
      }
      final zone = match.group(7);
      if (zone != null && zone.isNotEmpty) {
        if (zone == 'Z' || zone == 'z') {
          final utc = DateTime.utc(year, month, day, hour, minute, second);
          final local = _nikonZoneOffsetMinutes != null
              ? utc.add(Duration(minutes: _nikonZoneOffsetMinutes!))
              : toLocal(utc);
          _containerDateWithZone ??= _formatWallClock(local);
          return;
        }
        // 形如 2026-12-27T12:12:54+0800：左侧即拍摄地本地墙钟时间。
        final formatted = _normalizeCameraWallDate(
          '$year-${_two(month)}-${_two(day)} ${_two(hour)}:${_two(minute)}:${_two(second)}',
        );
        if (formatted != null) _containerDateWithZone ??= formatted;
        return;
      }
    }
    final wall = _normalizeCameraWallDate(trimmed);
    if (wall != null) _containerLocalDate ??= wall;
  }

  Future<_BoxHeader?> _readBoxHeader(int offset, int limit) async {
    if (offset < 0 || offset + 8 > limit) return null;
    final header = await _read(offset, 8);
    if (header.length < 8) return null;
    final view = ByteData.sublistView(header);
    final size32 = view.getUint32(0, Endian.big);
    final type = String.fromCharCodes(header.sublist(4, 8));
    if (size32 == 0) {
      final total = limit - offset;
      if (total < 8) return null;
      return _BoxHeader(
        type: type,
        offset: offset,
        headerSize: 8,
        totalSize: total,
      );
    }
    if (size32 == 1) {
      if (offset + 16 > limit) return null;
      final ext = await _read(offset + 8, 8);
      if (ext.length < 8) return null;
      final extView = ByteData.sublistView(ext);
      final high = extView.getUint32(0, Endian.big);
      final low = extView.getUint32(4, Endian.big);
      final size64 = (high << 32) | low;
      if (size64 < 16 || offset + size64 > limit) return null;
      return _BoxHeader(
        type: type,
        offset: offset,
        headerSize: 16,
        totalSize: size64,
      );
    }
    if (size32 < 8 || offset + size32 > limit) return null;
    return _BoxHeader(
      type: type,
      offset: offset,
      headerSize: 8,
      totalSize: size32,
    );
  }

  Future<Uint8List> _read(int offset, int length) async {
    if (!active()) throw StateError('cancelled');
    if (offset < 0 || length <= 0 || offset + length > size) {
      throw const FormatException('video range outside file');
    }
    final firstBlock = offset ~/ VideoCaptureDate._blockSize;
    final lastBlock = (offset + length - 1) ~/ VideoCaptureDate._blockSize;
    for (var block = firstBlock; block <= lastBlock; block++) {
      await _loadBlock(block);
    }
    final output = Uint8List(length);
    for (var block = firstBlock; block <= lastBlock; block++) {
      final data = _blocks[block]!;
      final blockStart = block * VideoCaptureDate._blockSize;
      final from = math.max(offset, blockStart);
      final to = math.min(offset + length, blockStart + data.length);
      output.setRange(from - offset, to - offset, data, from - blockStart);
    }
    return output;
  }

  Future<void> _loadBlock(int index) async {
    if (_blocks.containsKey(index)) {
      final hit = _blocks.remove(index)!;
      _blocks[index] = hit;
      return;
    }
    final offset = index * VideoCaptureDate._blockSize;
    final length = math.min(VideoCaptureDate._blockSize, size - offset);
    if (_downloaded + length > maxBytes) {
      throw const FormatException('video metadata byte budget exceeded');
    }
    final data = await readRange(offset, length);
    if (!active()) throw StateError('cancelled');
    if (data.length != length) {
      throw const FormatException('short video metadata range');
    }
    _downloaded += data.length;
    _blocks[index] = data;
  }

  static int _tiffTypeSize(int type) => switch (type) {
    1 || 2 || 6 || 7 => 1,
    3 || 8 => 2,
    4 || 9 || 11 => 4,
    5 || 10 || 12 => 8,
    _ => 0,
  };

  static String _decodeAscii(Uint8List bytes, int start, int length) {
    final end = math.min(bytes.length, start + length);
    final codes = <int>[];
    for (var i = start; i < end; i++) {
      final b = bytes[i];
      if (b == 0) break;
      codes.add(b);
    }
    return String.fromCharCodes(codes).trim();
  }

  static String? _normalizeCameraWallDate(String raw) {
    final key = captureDateSortKey(raw);
    if (key == null) return null;
    return '${key.substring(0, 4)}:${key.substring(4, 6)}:${key.substring(6, 8)} '
        '${key.substring(8, 10)}:${key.substring(10, 12)}:${key.substring(12, 14)}';
  }

  static int? _parseTimeZoneOffsetMinutes(String raw) {
    final match = _zoneOffsetPattern.firstMatch(raw.trim());
    if (match == null) return null;
    final sign = match.group(1) == '-' ? -1 : 1;
    final hours = int.tryParse(match.group(2) ?? '');
    final minutes = int.tryParse(match.group(3) ?? '');
    if (hours == null || minutes == null || hours > 14 || minutes > 59) {
      return null;
    }
    return sign * (hours * 60 + minutes);
  }

  static String _formatWallClock(DateTime dt) =>
      '${dt.year.toString().padLeft(4, '0')}:${_two(dt.month)}:${_two(dt.day)} '
      '${_two(dt.hour)}:${_two(dt.minute)}:${_two(dt.second)}';

  static String _two(int v) => v.toString().padLeft(2, '0');

  static final RegExp _isoDateTimePattern = RegExp(
    r'^(\d{4})[:.\-/](\d{1,2})[:.\-/](\d{1,2})[ T](\d{1,2}):(\d{2})(?::(\d{2}))?(?:\.\d+)?([Zz]|[+\-]\d{2}:?\d{2})?$',
  );

  static final RegExp _zoneOffsetPattern = RegExp(r'^([+\-])(\d{2}):?(\d{2})$');
}
