import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zync/core/settings/app_settings.dart';
import 'package:zync/core/utils/capture_date.dart';
import 'package:zync/core/utils/video_capture_date.dart';
import 'package:zync/engine/transfer/download_manager.dart';
import 'package:zync/engine/transfer/export_history_manager.dart';
import 'package:zync/engine/transfer/shoot_and_transfer.dart';
import 'package:zync/protocol/camera_driver.dart';
import 'package:zync/ui/design/design.dart';
import 'package:zync/ui/screens/gallery_screen.dart';

import 'download_integrity_test.dart' show FakeDriver;

Uint8List _be32(int value) {
  final bd = ByteData(4)..setUint32(0, value, Endian.big);
  return bd.buffer.asUint8List();
}

Uint8List _be64(int value) {
  final bd = ByteData(8)
    ..setUint32(0, (value >> 32) & 0xffffffff, Endian.big)
    ..setUint32(4, value & 0xffffffff, Endian.big);
  return bd.buffer.asUint8List();
}

Uint8List _box(String type, List<int> body, {bool extended64 = false}) {
  final typeBytes = Uint8List.fromList(type.codeUnits);
  if (extended64) {
    final total = 16 + body.length;
    final b = BytesBuilder(copy: false)
      ..add(_be32(1))
      ..add(typeBytes)
      ..add(_be64(total))
      ..add(body);
    return b.takeBytes();
  }
  final total = 8 + body.length;
  final b = BytesBuilder(copy: false)
    ..add(_be32(total))
    ..add(typeBytes)
    ..add(body);
  return b.takeBytes();
}

Uint8List _mvhd({required DateTime utc, int version = 0}) {
  final seconds = utc.difference(DateTime.utc(1904, 1, 1)).inSeconds;
  if (version == 1) {
    final data = Uint8List(32);
    final bd = ByteData.sublistView(data);
    data[0] = 1;
    bd.setUint32(4, (seconds >> 32) & 0xffffffff, Endian.big);
    bd.setUint32(8, seconds & 0xffffffff, Endian.big);
    return _box('mvhd', data);
  }
  final data = Uint8List(24);
  final bd = ByteData.sublistView(data);
  data[0] = 0;
  bd.setUint32(4, seconds, Endian.big);
  return _box('mvhd', data);
}

Uint8List _nctgEntry(int tag, String ascii) {
  final payload = Uint8List.fromList([...ascii.codeUnits, 0]);
  final header = ByteData(8)
    ..setUint32(0, tag, Endian.big)
    ..setUint16(4, 2, Endian.big)
    ..setUint16(6, payload.length, Endian.big);
  return (BytesBuilder(copy: false)
        ..add(header.buffer.asUint8List())
        ..add(payload))
      .takeBytes();
}

Uint8List _nikonMp4({
  required DateTime mvhdUtc,
  String? nikonDate,
  String? nikonZone,
  int mvhdVersion = 0,
  bool moovAtEnd = false,
  int mdatPayloadBytes = 4096,
}) {
  final ftyp = _box('ftyp', 'mp42\x00\x00\x00\x00mp42isom'.codeUnits);
  final moovChildren = BytesBuilder(copy: false)
    ..add(_mvhd(utc: mvhdUtc, version: mvhdVersion));
  if (nikonDate != null || nikonZone != null) {
    final nctgBody = BytesBuilder(copy: false);
    if (nikonDate != null) {
      nctgBody
        ..add(_nctgEntry(0x11, nikonDate))
        ..add(_nctgEntry(0x12, nikonDate))
        ..add(_nctgEntry(0x1002, nikonDate));
    }
    if (nikonZone != null) {
      nctgBody.add(_nctgEntry(0x19, nikonZone));
    }
    final nctg = _box('NCTG', nctgBody.takeBytes());
    final ncdt = _box('NCDT', nctg);
    final udta = _box('udta', ncdt);
    moovChildren.add(udta);
  }
  final moov = _box('moov', moovChildren.takeBytes());
  final mdat = _box('mdat', Uint8List(mdatPayloadBytes));
  final file = BytesBuilder(copy: false)..add(ftyp);
  if (moovAtEnd) {
    file
      ..add(mdat)
      ..add(moov);
  } else {
    file
      ..add(moov)
      ..add(mdat);
  }
  return file.takeBytes();
}

Uint8List _quickTimeMetaMov(String creationDateIso) {
  final ftyp = _box('ftyp', 'qt  \x00\x00\x00\x00qt  '.codeUnits);
  const keyName = 'com.apple.quicktime.creationdate';
  final keyEntry = (BytesBuilder(copy: false)
        ..add(_be32(8 + keyName.length))
        ..add('mdta'.codeUnits)
        ..add(keyName.codeUnits))
      .takeBytes();
  final keysBody = (BytesBuilder(copy: false)
        ..add(Uint8List(4))
        ..add(_be32(1))
        ..add(keyEntry))
      .takeBytes();
  final keys = _box('keys', keysBody);
  final dataBody = (BytesBuilder(copy: false)
        ..add(_be32(1))
        ..add(_be32(0))
        ..add(creationDateIso.codeUnits))
      .takeBytes();
  final dataBox = _box('data', dataBody);
  final ilstItem = (BytesBuilder(copy: false)
        ..add(_be32(8 + dataBox.length))
        ..add(_be32(1))
        ..add(dataBox))
      .takeBytes();
  final ilst = _box('ilst', ilstItem);
  final meta = _box('meta', [0, 0, 0, 0, ...keys, ...ilst]);
  final moov = _box('moov', [
    ..._mvhd(utc: DateTime.utc(2026, 12, 26, 20, 0, 0)),
    ...meta,
  ]);
  return (BytesBuilder(copy: false)
        ..add(ftyp)
        ..add(moov))
      .takeBytes();
}

class _VideoCameraDriver extends FakeDriver {
  _VideoCameraDriver({required this.videoBytes})
    : items = [
        CameraFileItem(
          handle: 676,
          storageId: 1,
          format: 0xB982,
          size: videoBytes.length,
          fileName: 'DSC_0676.MP4',
          captureDate: '',
        ),
        CameraFileItem(
          handle: 675,
          storageId: 1,
          format: 0x3801,
          size: 40960,
          fileName: 'DSC_0675.JPG',
          captureDate: '20261224T190001',
        ),
      ],
      super(payload: Uint8List(0));

  final Uint8List videoBytes;
  final List<CameraFileItem> items;
  final List<int> requestedOffsets = <int>[];
  int totalBytesRead = 0;

  @override
  Future<List<int>> listObjectHandles([int? storageId]) async =>
      items.reversed.map((e) => e.handle).toList();

  @override
  Future<CameraFileItem?> getObjectInfo(int handle) async {
    for (final e in items) {
      if (e.handle == handle) return e;
    }
    return null;
  }

  @override
  Future<Uint8List> getThumbnail(int handle) async => Uint8List(0);

  @override
  Future<Uint8List> downloadPartialObject(
    int handle,
    int offset,
    int maxBytes,
  ) async {
    if (handle != 676) return Uint8List(0);
    requestedOffsets.add(offset);
    final end = math.min(videoBytes.length, offset + maxBytes);
    if (offset >= end) return Uint8List(0);
    final slice = Uint8List.sublistView(videoBytes, offset, end);
    totalBytesRead += slice.length;
    return slice;
  }
}

class _QueueStub extends DownloadManager {
  _QueueStub(CameraDriver driver) : super(driver: driver);
}

Future<void> _flushTimers(WidgetTester tester) async {
  for (var i = 0; i < 20; i++) {
    await tester.pump(const Duration(milliseconds: 100));
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 10)),
    );
  }
}

void main() {
  group('VideoCaptureDate 容器解析与时区换算', () {
    test('匹配实拍 DSC_0676.MP4 结构：优先返回尼康本地时间 2026:12:27 12:12:54 并跳过 mdat', () async {
      final mp4 = _nikonMp4(
        mvhdUtc: DateTime.utc(2026, 12, 27, 4, 12, 54),
        nikonDate: '2026:12:27 12:12:54',
        nikonZone: '+08:00',
        mdatPayloadBytes: 256 * 1024,
      );
      var bytesRead = 0;
      final date = await VideoCaptureDate.read(
        mp4.length,
        (offset, length) async {
          bytesRead += length;
          return Uint8List.sublistView(mp4, offset, offset + length);
        },
        () => true,
        // 即使设备当前在 UTC-5，也应保留尼康原始拍摄时间。
        toLocal: (utc) => utc.subtract(const Duration(hours: 5)),
      );
      expect(date, '2026:12:27 12:12:54');
      expect(parseCaptureDateDay(date!), const CalendarDay(2026, 12, 27));
      expect(bytesRead, lessThanOrEqualTo(8192));
    });

    test('仅有 mvhd 时按手机系统时区跨日换算（UTC+8 与 UTC-5），支持版本 0/1', () async {
      final movV0 = _nikonMp4(
        mvhdUtc: DateTime.utc(2026, 12, 26, 18, 30, 5),
        mvhdVersion: 0,
      );
      final dateUtcPlus8 = await VideoCaptureDate.fromBytes(
        movV0,
        toLocal: (utc) => utc.add(const Duration(hours: 8)),
      );
      expect(dateUtcPlus8, '2026:12:27 02:30:05');

      final movV1 = _nikonMp4(
        mvhdUtc: DateTime.utc(2026, 12, 27, 2, 15, 0),
        mvhdVersion: 1,
      );
      final dateUtcMinus5 = await VideoCaptureDate.fromBytes(
        movV1,
        toLocal: (utc) => utc.subtract(const Duration(hours: 5)),
      );
      expect(dateUtcMinus5, '2026:12:26 21:15:00');
    });

    test('仅有 NCTG 时区而无日期标签时，按拍摄地时区换算 mvhd', () async {
      final mp4 = _nikonMp4(
        mvhdUtc: DateTime.utc(2026, 12, 26, 16, 45, 0),
        nikonZone: '+09:00',
      );
      final date = await VideoCaptureDate.fromBytes(
        mp4,
        toLocal: (utc) => utc.add(const Duration(hours: 8)),
      );
      expect(date, '2026:12:27 01:45:00');
    });

    test('支持 moov 位于超过 4 GiB 的 64 位 mdat 之后，跳过主体仅读元数据', () async {
      final ftyp = _box('ftyp', 'mp42\x00\x00\x00\x00mp42isom'.codeUnits);
      final moov = _box('moov', [
        ..._mvhd(utc: DateTime.utc(2026, 12, 27, 4, 12, 54)),
      ]);
      const hugeMdatSize = 5 * 1024 * 1024 * 1024; // 5 GiB
      final mdatHeader = (BytesBuilder(copy: false)
            ..add(_be32(1))
            ..add('mdat'.codeUnits)
            ..add(_be64(hugeMdatSize)))
          .takeBytes();
      final moovOffset = ftyp.length + hugeMdatSize;
      final virtualFileSize = moovOffset + moov.length;

      var bytesRead = 0;
      final date = await VideoCaptureDate.read(
        virtualFileSize,
        (offset, length) async {
          bytesRead += length;
          final out = Uint8List(length);
          void copySlice(int segStart, Uint8List seg) {
            final lo = math.max(offset, segStart);
            final hi = math.min(offset + length, segStart + seg.length);
            if (lo < hi) {
              out.setRange(lo - offset, hi - offset, seg, lo - segStart);
            }
          }
          copySlice(0, ftyp);
          copySlice(ftyp.length, mdatHeader);
          copySlice(moovOffset, moov);
          return out;
        },
        () => true,
        toLocal: (utc) => utc.add(const Duration(hours: 8)),
      );
      expect(date, '2026:12:27 12:12:54');
      expect(bytesRead, lessThanOrEqualTo(12 * 1024));
    });

    test('支持 QuickTime meta creationdate 保留拍摄地墙钟', () async {
      final mov = _quickTimeMetaMov('2026-12-27T12:12:54+0800');
      final date = await VideoCaptureDate.fromBytes(
        mov,
        toLocal: (utc) => utc.subtract(const Duration(hours: 5)),
      );
      expect(date, '2026:12:27 12:12:54');
    });

    test('支持末尾 moov、安全降级损坏/零值数据与取消', () async {
      final tailMoov = _nikonMp4(
        mvhdUtc: DateTime.utc(2026, 12, 27, 4, 12, 54),
        nikonDate: '2026:12:27 12:12:54',
        moovAtEnd: true,
        mdatPayloadBytes: 65536,
      );
      expect(
        await VideoCaptureDate.fromBytes(tailMoov),
        '2026:12:27 12:12:54',
      );

      // 零值 mvhd 时间不虚构日期
      final zeroMvhd = _box('ftyp', 'mp42\x00\x00\x00\x00'.codeUnits) +
          _box('moov', _box('mvhd', Uint8List(24)));
      expect(
        await VideoCaptureDate.fromBytes(Uint8List.fromList(zeroMvhd)),
        isNull,
      );

      // 截断或非视频字节安全返回 null
      expect(
        await VideoCaptureDate.fromBytes(Uint8List.fromList([0xff, 0xd8, 0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15])),
        isNull,
      );

      // 取消回调返回 false 时不再读取
      var called = false;
      final canceled = await VideoCaptureDate.read(
        tailMoov.length,
        (offset, length) async {
          called = true;
          return Uint8List(length);
        },
        () => false,
      );
      expect(canceled, isNull);
      expect(called, isFalse);
    });
  });

  group('相机相册旧缓存与已导出视频日期修复', () {
    late Directory directory;
    const paths = MethodChannel('plugins.flutter.io/path_provider');
    const native = MethodChannel('com.zync.app/native_camera');
    List<Map<String, dynamic>> mockSavedMedia = <Map<String, dynamic>>[];
    Uint8List? mockMediaStoreVideo;

    setUp(() async {
      AppSettings.instance.resetForTest();
      mockSavedMedia = <Map<String, dynamic>>[];
      mockMediaStoreVideo = null;
      await TestWidgetsFlutterBinding.instance.runAsync(() async {
        directory = await Directory.systemTemp.createTemp('zync_video_date_');
      });
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(paths, (call) async => directory.path);
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(native, (call) async {
            if (call.method == 'listSavedMedia') return mockSavedMedia;
            if (call.method == 'savedMetadataBlock' &&
                mockMediaStoreVideo != null) {
              final offset = (call.arguments['offset'] as num).toInt();
              final length = (call.arguments['length'] as num).toInt();
              final end = math.min(mockMediaStoreVideo!.length, offset + length);
              return Uint8List.sublistView(mockMediaStoreVideo!, offset, end);
            }
            return null;
          });
    });

    tearDown(() {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(paths, null);
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(native, null);
      try {
        if (directory.existsSync()) directory.deleteSync(recursive: true);
      } catch (_) {}
    });

    testWidgets('相机相册旧缓存中的未知日期视频通过分段读取补回并归入 12月27日', (tester) async {
      tester.view.physicalSize = const Size(400, 860);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      final mp4 = _nikonMp4(
        mvhdUtc: DateTime.utc(2026, 12, 27, 4, 12, 54),
        nikonDate: '2026:12:27 12:12:54',
        nikonZone: '+08:00',
        mdatPayloadBytes: 128 * 1024,
      );
      final driver = _VideoCameraDriver(videoBytes: mp4);
      final cache = File(
        '${directory.path}/gallery_cache/camera_list_FAKE_${identityHashCode(driver)}_all.json',
      );
      cache.parent.createSync(recursive: true);
      cache.writeAsStringSync(jsonEncode(driver.items));

      final downloads = _QueueStub(driver);
      final shoot = ShootAndTransferController(
        driver: driver,
        downloadManager: downloads,
      );
      addTearDown(() {
        shoot.dispose();
        downloads.dispose();
      });

      await tester.pumpWidget(
        MaterialApp(
          theme: ZyncTheme.lightTheme,
          home: GalleryScreen(
            driver: driver,
            downloadManager: downloads,
            shootAndTransferController: shoot,
          ),
        ),
      );
      await _flushTimers(tester);

      expect(driver.totalBytesRead, greaterThan(0));
      expect(driver.totalBytesRead, lessThanOrEqualTo(8192));
      expect(find.text('未知日期'), findsNothing);
      expect(find.textContaining('12月27日'), findsOneWidget);
      expect(
        tester.getTopLeft(find.textContaining('12月27日')).dy,
        lessThan(tester.getTopLeft(find.textContaining('12月24日')).dy),
      );

      // 缓存中保留原始 captureDate（去重标识不变），同时写入恢复后的 exifCaptureDate。
      final saved = (jsonDecode(cache.readAsStringSync()) as List)
          .map((v) => CameraFileItem.fromJson(Map<String, dynamic>.from(v)))
          .firstWhere((item) => item.handle == 676);
      expect(saved.captureDate, '');
      expect(saved.effectiveCaptureDate, '2026:12:27 12:12:54');
      await tester.pumpWidget(const SizedBox());
    });

    test('已导出本地视频文件与 MediaStore 视频按拍摄日期解析并正确排序', () async {
      final mp4 = _nikonMp4(
        mvhdUtc: DateTime.utc(2026, 12, 27, 4, 12, 54),
        nikonDate: '2026:12:27 12:12:54',
        nikonZone: '+08:00',
        mdatPayloadBytes: 32 * 1024,
      );
      final localVideo = File('${directory.path}/DSC_0676.MP4')
        ..writeAsBytesSync(mp4);
      final parsedLocal = await ExportHistoryManager.readFileDate(localVideo);
      expect(parsedLocal, DateTime(2026, 12, 27, 12, 12, 54));

      // 模拟 MediaStore 导出视频（修改时间晚于拍摄时间，且 DATE_TAKEN 缺失）
      mockMediaStoreVideo = mp4;
      mockSavedMedia = <Map<String, dynamic>>[
        {
          'name': 'DSC_0676.MP4',
          'uri': 'content://media/external/video/media/901',
          'path': '',
          'size': mp4.length,
          'modified': DateTime(2026, 12, 30, 9, 0).millisecondsSinceEpoch,
          'taken': 0,
        },
      ];
      final history = ExportHistoryManager();
      await history.refresh(silent: true);
      final item = history.items.firstWhere(
        (e) => e.fileName == 'DSC_0676.MP4',
      );
      expect(item.capturedAt, DateTime(2026, 12, 27, 12, 12, 54));
      expect(item.dateFormatted, '2026.12.27 12:12');
    });
  });
}
