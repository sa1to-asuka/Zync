import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:zync/core/utils/raw_range_preview.dart';

Uint8List _jpegBytes() {
  final image = img.Image(width: 48, height: 32);
  for (var y = 0; y < image.height; y++) {
    for (var x = 0; x < image.width; x++) {
      image.setPixelRgb(x, y, (x * 9) & 0xff, (y * 13) & 0xff, 0x80);
    }
  }
  return Uint8List.fromList(img.encodeJpg(image, quality: 90));
}

/// Adds harmless APP2 comment segments after SOI. The result remains a valid
/// JPEG while exercising payload sizes much larger than the metadata cache.
Uint8List _largeJpeg(Uint8List base, int minimumPaddingBytes) {
  final padding = BytesBuilder(copy: false);
  var remaining = minimumPaddingBytes;
  while (remaining > 0) {
    final payloadLength = math.min(65533 - 4, remaining);
    padding.add(<int>[0xff, 0xe2]);
    final length = payloadLength + 2;
    padding.add(<int>[(length >> 8) & 0xff, length & 0xff]);
    padding.add(List<int>.filled(payloadLength, 0x5a));
    remaining -= payloadLength;
  }
  final padded = BytesBuilder(copy: false)
    ..add(base.sublist(0, 2))
    ..add(padding.takeBytes())
    ..add(base.sublist(2));
  return padded.takeBytes();
}

void _writeU16(Uint8List data, int offset, int value, {required bool little}) {
  final bytes = ByteData.sublistView(data);
  bytes.setUint16(offset, value, little ? Endian.little : Endian.big);
}

void _writeU32(Uint8List data, int offset, int value, {required bool little}) {
  final bytes = ByteData.sublistView(data);
  bytes.setUint32(offset, value, little ? Endian.little : Endian.big);
}

Uint8List _singleSubIfdBigEndian(
  Uint8List jpeg, {
  int jpegOffset = 96,
  int tailBytes = 2 * 1024 * 1024,
}) {
  final file = Uint8List(jpegOffset + jpeg.length + tailBytes);
  file.setRange(0, 2, const <int>[0x4d, 0x4d]);
  _writeU16(file, 2, 42, little: false);
  _writeU32(file, 4, 8, little: false);

  _writeU16(file, 8, 1, little: false);
  _writeU16(file, 10, 330, little: false); // SubIFDs
  _writeU16(file, 12, 13, little: false); // IFD offset type
  _writeU32(file, 14, 1, little: false);
  _writeU32(file, 18, 32, little: false);
  _writeU32(file, 22, 0, little: false);

  _writeU16(file, 32, 2, little: false);
  _writeU16(file, 34, 513, little: false);
  _writeU16(file, 36, 4, little: false);
  _writeU32(file, 38, 1, little: false);
  _writeU32(file, 42, jpegOffset, little: false);
  _writeU16(file, 46, 514, little: false);
  _writeU16(file, 48, 4, little: false);
  _writeU32(file, 50, 1, little: false);
  _writeU32(file, 54, jpeg.length, little: false);
  _writeU32(file, 58, 0, little: false);
  file.setRange(jpegOffset, jpegOffset + jpeg.length, jpeg);
  return file;
}

Uint8List _multiStripLittleEndian(
  Uint8List jpeg, {
  bool overlap = false,
  int gap = 37,
}) {
  final firstLength = jpeg.length ~/ 2;
  final secondLength = jpeg.length - firstLength;
  final firstOffset = 96;
  final secondOffset = overlap
      ? firstOffset + 10
      : firstOffset + firstLength + gap;
  final file = Uint8List(secondOffset + secondLength);
  file.setRange(0, 2, const <int>[0x49, 0x49]);
  _writeU16(file, 2, 42, little: true);
  _writeU32(file, 4, 8, little: true);

  _writeU16(file, 8, 3, little: true);
  _writeU16(file, 10, 259, little: true); // Compression
  _writeU16(file, 12, 3, little: true);
  _writeU32(file, 14, 1, little: true);
  _writeU16(file, 18, 6, little: true); // Old-style JPEG

  _writeU16(file, 22, 273, little: true); // StripOffsets
  _writeU16(file, 24, 4, little: true);
  _writeU32(file, 26, 2, little: true);
  _writeU32(file, 30, 64, little: true);

  _writeU16(file, 34, 279, little: true); // StripByteCounts
  _writeU16(file, 36, 4, little: true);
  _writeU32(file, 38, 2, little: true);
  _writeU32(file, 42, 72, little: true);
  _writeU32(file, 46, 0, little: true);

  _writeU32(file, 64, firstOffset, little: true);
  _writeU32(file, 68, secondOffset, little: true);
  _writeU32(file, 72, firstLength, little: true);
  _writeU32(file, 76, secondLength, little: true);
  file.setRange(firstOffset, firstOffset + firstLength, jpeg, 0);
  file.setRange(
    secondOffset,
    secondOffset + secondLength,
    jpeg,
    overlap ? 0 : firstLength,
  );
  return file;
}

void main() {
  testWidgets('从大端 TIFF 的 IFD 13 类型 SubIFD 只读取内嵌 JPEG 区域', (tester) async {
    final jpeg = _jpegBytes();
    final raw = _singleSubIfdBigEndian(jpeg);
    var bytesRead = 0;

    final result = await tester.runAsync(
      () => RawRangePreview(raw.length, (offset, length) async {
        bytesRead += length;
        return Uint8List.sublistView(raw, offset, offset + length);
      }, () => true).extract(),
    );

    expect(result, jpeg);
    expect(bytesRead, lessThan(raw.length ~/ 100));
  });

  testWidgets('拼合多段 Strip 并保留分段之间的真实偏移', (tester) async {
    final jpeg = _jpegBytes();
    final raw = _multiStripLittleEndian(jpeg);

    final result = await tester.runAsync(
      () => RawRangePreview(
        raw.length,
        (offset, length) async =>
            Uint8List.sublistView(raw, offset, offset + length),
        () => true,
      ).extract(),
    );

    expect(result, jpeg);
  });

  testWidgets('拒绝互相重叠的 Strip 范围，避免拼出损坏图像', (tester) async {
    final jpeg = _jpegBytes();
    final raw = _multiStripLittleEndian(jpeg, overlap: true);

    final result = await tester.runAsync(
      () => RawRangePreview(
        raw.length,
        (offset, length) async =>
            Uint8List.sublistView(raw, offset, offset + length),
        () => true,
      ).extract(),
    );

    expect(result, isNull);
  });

  testWidgets('读取预算不足时放弃预览而不读取 RAW 图像平面', (tester) async {
    final jpeg = _jpegBytes();
    final raw = _singleSubIfdBigEndian(jpeg, jpegOffset: 8192, tailBytes: 0);
    var bytesRead = 0;

    final result = await tester.runAsync(
      () => RawRangePreview(
        raw.length,
        (offset, length) async {
          bytesRead += length;
          return Uint8List.sublistView(raw, offset, offset + length);
        },
        () => true,
        maxBytes: 4096,
      ).extract(),
    );

    expect(result, isNull);
    expect(bytesRead, lessThanOrEqualTo(4096));
  });

  testWidgets('调用方失活后不再发起任何相机读取', (tester) async {
    var reads = 0;
    final result = await tester.runAsync(
      () => RawRangePreview(4096, (offset, length) async {
        reads++;
        return Uint8List(length);
      }, () => false).extract(),
    );

    expect(result, isNull);
    expect(reads, 0);
  });

  testWidgets('大内嵌 JPEG 使用大块连续读取，不按元数据小块逐次请求', (tester) async {
    final jpeg = _largeJpeg(_jpegBytes(), 1200 * 1024);
    final raw = _singleSubIfdBigEndian(jpeg, tailBytes: 0);
    var readCalls = 0;
    var bytesRead = 0;

    final result = await tester.runAsync(
      () => RawRangePreview(raw.length, (offset, length) async {
        readCalls++;
        bytesRead += length;
        return Uint8List.sublistView(raw, offset, offset + length);
      }, () => true).extract(),
    );

    expect(result, jpeg);
    expect(readCalls, lessThanOrEqualTo(8));
    expect(bytesRead, lessThan(jpeg.length + 64 * 1024));
  });

  testWidgets('连续 Strip 合并为连续范围，并按 512 KiB 分块读取', (tester) async {
    final jpeg = _largeJpeg(_jpegBytes(), 1200 * 1024);
    final raw = _multiStripLittleEndian(jpeg, gap: 0);
    final offsets = <int>[];

    final result = await tester.runAsync(
      () => RawRangePreview(raw.length, (offset, length) async {
        offsets.add(offset);
        return Uint8List.sublistView(raw, offset, offset + length);
      }, () => true).extract(),
    );

    expect(result, jpeg);
    final payloadOffsets = offsets.where((offset) => offset >= 96).toList();
    expect(payloadOffsets, hasLength(3));
    expect(payloadOffsets[1] - payloadOffsets[0], 512 * 1024);
    expect(payloadOffsets[2] - payloadOffsets[1], 512 * 1024);
  });

  testWidgets('多段 Strip 之间的真实间隔不会被误拼进 JPEG', (tester) async {
    final jpeg = _largeJpeg(_jpegBytes(), 1200 * 1024);
    final raw = _multiStripLittleEndian(jpeg);
    final offsets = <int>[];

    final result = await tester.runAsync(
      () => RawRangePreview(raw.length, (offset, length) async {
        offsets.add(offset);
        return Uint8List.sublistView(raw, offset, offset + length);
      }, () => true).extract(),
    );

    expect(result, jpeg);
    final payloadOffsets = offsets.where((offset) => offset >= 96).toList();
    expect(payloadOffsets, hasLength(4));
    expect(payloadOffsets[2], 96 + jpeg.length ~/ 2 + 37);
  });
}
