import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data' show Endian;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:zync/core/settings/app_settings.dart';
import 'package:zync/core/utils/raw_range_preview.dart';
import 'package:zync/engine/transfer/download_manager.dart';
import 'package:zync/engine/transfer/export_history_manager.dart';
import 'package:zync/engine/transfer/shoot_and_transfer.dart';
import 'package:zync/protocol/camera_driver.dart';
import 'package:zync/ui/design/design.dart';
import 'package:zync/ui/screens/gallery_screen.dart';

import 'download_integrity_test.dart' show FakeDriver;

Uint8List _pngBytes() {
  final image = img.Image(width: 8, height: 8);
  for (var y = 0; y < 8; y++) {
    for (var x = 0; x < 8; x++) {
      image.setPixelRgb(x, y, 80, 140, 200);
    }
  }
  return Uint8List.fromList(img.encodePng(image));
}

class _GalleryPaintProbe implements FlowPaintingContext {
  _GalleryPaintProbe(this.size, this.flow);

  @override
  final Size size;
  final Flow flow;
  final opacityByKey = <Key?, double>{};

  @override
  int get childCount => flow.children.length;

  @override
  Size? getChildSize(int i) => flow.delegate
      .getConstraintsForChild(i, BoxConstraints.tight(size))
      .biggest;

  @override
  void paintChild(int i, {Matrix4? transform, double opacity = 1.0}) {
    opacityByKey[flow.children[i].key] = opacity;
  }
}

class _DatedDriver extends FakeDriver {
  _DatedDriver({this.storageInfo, required this.items})
    : super(payload: _pngBytes());

  final CameraStorageInfo? storageInfo;
  final List<CameraFileItem> items;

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
  Future<Uint8List> getThumbnail(int handle) async => _pngBytes();

  @override
  Future<CameraStorageInfo?> getStorageInfo(int storageId) async => storageInfo;
}

class _IncrementalGalleryDriver extends _DatedDriver {
  _IncrementalGalleryDriver({required super.items});

  final StreamController<CameraFileItem> captured =
      StreamController<CameraFileItem>.broadcast();
  int handleListCalls = 0;
  final objectInfoCalls = <int>[];

  @override
  Stream<CameraFileItem> get onPhotoCaptured => captured.stream;

  @override
  Future<List<int>> listObjectHandles([int? storageId]) async {
    handleListCalls++;
    return items.reversed.map((item) => item.handle).toList();
  }

  @override
  Future<CameraFileItem?> getObjectInfo(int handle) async {
    objectInfoCalls.add(handle);
    return super.getObjectInfo(handle);
  }

  Future<void> dispose() => captured.close();
}

CameraFileItem _galleryJpeg(int handle) => CameraFileItem(
  handle: handle,
  storageId: 1,
  format: 0x3801,
  size: 1024,
  fileName: 'DSC_${handle.toString().padLeft(4, '0')}.JPG',
  captureDate: '20261228T120000',
);

// Two noncontiguous blocks, like a Z 30 NEF with its EXIF IFD after the preview.
Uint8List _cameraHeader({Endian order = Endian.little}) {
  final data = ByteData(40960);
  void short(int pos, int value) => data.setUint16(pos, value, order);
  void long(int pos, int value) => data.setUint32(pos, value, order);
  void field(int pos, int tag, int type, int count, int value) {
    short(pos, tag);
    short(pos + 2, type);
    long(pos + 4, count);
    if (type == 3) {
      short(pos + 8, value);
    } else {
      long(pos + 8, value);
    }
  }

  short(0, order == Endian.little ? 0x4949 : 0x4d4d);
  short(2, 42);
  long(4, 8);
  short(8, 2);
  field(10, 0x0132, 2, 20, 100);
  field(22, 0x8769, 4, 1, 33388);
  short(33388, 3);
  field(33390, 0x9003, 2, 20, 33892);
  field(33402, 0x8827, 3, 1, 200);
  field(33414, 0x829a, 5, 1, 33876);
  long(33876, 10);
  long(33880, 200);
  return data.buffer.asUint8List()
    ..setRange(100, 119, '2025:01:01 00:00:00'.codeUnits)
    ..setRange(33892, 33911, '2026:12:24 19:52:24'.codeUnits);
}

class _MetadataCamera extends _DatedDriver {
  _MetadataCamera({this.gate})
    : super(
        items: [
          CameraFileItem(
            handle: 668,
            storageId: 1,
            format: 0xb101,
            size: 40960,
            fileName: 'DSC_0668.NEF',
            captureDate: '',
          ),
          CameraFileItem(
            handle: 669,
            storageId: 1,
            format: 0x3801,
            size: 40960,
            fileName: 'DSC_0669.JPG',
            captureDate: '20261223T190001',
          ),
        ],
      );
  final Completer<void>? gate;
  final requests = <int>[];
  final data = _cameraHeader();
  @override
  Future<Uint8List> downloadPartialObject(
    int handle,
    int offset,
    int maxBytes,
  ) async {
    if (handle != 668) return Uint8List(0);
    requests.add(offset);
    await gate?.future;
    return Uint8List.sublistView(data, offset, offset + maxBytes);
  }
}

class _QueueProbe extends DownloadManager {
  _QueueProbe(CameraDriver driver) : super(driver: driver);
  int added = 0;
  @override
  void enqueue(CameraFileItem file) {
    added++;
    notifyListeners();
  }

  @override
  int enqueueAll(List<CameraFileItem> files) {
    added = files.length;
    notifyListeners();
    return added;
  }

  @override
  int get totalCount => added;
  @override
  int get pendingCount => added;

  void completeCurrentTransfer() => notifyListeners();
}

Future<_QueueProbe> _openGallery(
  WidgetTester tester,
  _DatedDriver driver,
) async {
  tester.view.physicalSize = const Size(400, 860);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  final downloads = _QueueProbe(driver);
  final shoot = ShootAndTransferController(
    driver: driver,
    downloadManager: downloads,
  );
  addTearDown(() {
    shoot.dispose();
    downloads.dispose();
  });
  if (driver is _IncrementalGalleryDriver) {
    addTearDown(driver.dispose);
  }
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
  return downloads;
}

Future<void> _flushTimers(WidgetTester tester) async {
  for (var i = 0; i < 20; i++) {
    await tester.pump(const Duration(milliseconds: 100));
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 10)),
    );
  }
}

final _fixtureYear = DateTime.now().year;
final _previousFixtureYear = _fixtureYear - 1;

void main() {
  late Directory directory;
  const paths = MethodChannel('plugins.flutter.io/path_provider');
  const native = MethodChannel('com.zync.app/native_camera');
  List<Map<String, dynamic>> mockSavedMedia = <Map<String, dynamic>>[];

  setUp(() async {
    AppSettings.instance.resetForTest();
    mockSavedMedia = <Map<String, dynamic>>[];
    await TestWidgetsFlutterBinding.instance.runAsync(() async {
      directory = await Directory.systemTemp.createTemp('zync_gallery_new_');
    });
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(paths, (call) async => directory.path);
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(native, (call) async {
          if (call.method == 'listSavedMedia') return mockSavedMedia;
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

  testWidgets(
    'camera refresh fetches only new handles and removes stale cached handles',
    (tester) async {
      final driver = _IncrementalGalleryDriver(
        items: <CameraFileItem>[_galleryJpeg(301), _galleryJpeg(302)],
      );
      await _openGallery(tester, driver);
      expect(driver.handleListCalls, 1);
      expect(driver.objectInfoCalls.toSet(), <int>{301, 302});
      expect(find.byKey(const ValueKey<String>('DSC_0301')), findsOneWidget);
      expect(find.byKey(const ValueKey<String>('DSC_0302')), findsOneWidget);

      driver.objectInfoCalls.clear();
      driver.items.removeWhere((item) => item.handle == 301);
      driver.items.add(_galleryJpeg(303));
      tester
          .state<GalleryScreenState>(find.byType(GalleryScreen))
          .reloadFiles();
      await _flushTimers(tester);

      expect(driver.handleListCalls, 2);
      expect(driver.objectInfoCalls, <int>[303]);
      expect(find.byKey(const ValueKey<String>('DSC_0301')), findsNothing);
      expect(find.byKey(const ValueKey<String>('DSC_0302')), findsOneWidget);
      expect(find.byKey(const ValueKey<String>('DSC_0303')), findsOneWidget);
    },
  );

  testWidgets(
    'captured media updates camera gallery without re-enumerating handles',
    (tester) async {
      AppSettings.instance.setShootAndTransferEnabled(true);
      final driver = _IncrementalGalleryDriver(
        items: <CameraFileItem>[_galleryJpeg(401)],
      );
      final downloads = await _openGallery(tester, driver);
      final initialInfoCalls = driver.objectInfoCalls.length;
      expect(driver.handleListCalls, 1);

      final captured = _galleryJpeg(402);
      driver.items.add(captured);
      driver.captured.add(captured);
      await _flushTimers(tester);

      expect(driver.handleListCalls, 1);
      expect(driver.objectInfoCalls.length, initialInfoCalls);
      expect(find.byKey(const ValueKey<String>('DSC_0402')), findsOneWidget);
      expect(downloads.added, 1);
      downloads.completeCurrentTransfer();
      await tester.pump();
      // Transfer progress notifications must not trigger a rescan.
      expect(find.byType(GalleryScreen), findsOneWidget);
      expect(driver.handleListCalls, 1);
    },
  );

  test('JPEG APP1 and TIFF read EXIF pointers, keep seconds, and reject corrupt offsets', () async {
    for (final order in [Endian.little, Endian.big]) {
      final tiff = _cameraHeader(order: order);
      final length = tiff.length + 8;
      final jpeg = Uint8List.fromList([
        0xff,
        0xd8,
        0xff,
        0xe0,
        0,
        2,
        0xff,
        0xe1,
        length >> 8,
        length & 255,
        ...'Exif'.codeUnits,
        0,
        0,
        ...tiff,
        0xff,
        0xc0,
        0,
        8,
        8,
        0,
        20,
        0,
        30,
        0,
        0xff,
        0xd9,
      ]);
      final data = await CameraExif.fromBytes(jpeg);
      expect(data?.date, '2026:12:24 19:52:24');
      expect(data?.metadata.iso, 'ISO 200');
      expect(data?.metadata.shutterSpeed, '1/20s');
      final inspector = await CameraExif.fromBytes(
        jpeg,
        includeDimensions: true,
      );
      expect(inspector?.metadata.width, 30);
      expect(inspector?.metadata.height, 20);
      expect(inspector?.metadata.shutterSpeed, '1/20s');
      tiff.fillRange(30, 34, 255);
      expect((await CameraExif.fromBytes(tiff))?.date, '2025:01:01 00:00:00');
      expect(
        await CameraExif.fromBytes(Uint8List.sublistView(jpeg, 0, 20)),
        isNull,
      );
    }
  });

  test('inspector reads JPEG and PNG dimensions without EXIF', () async {
    final image = img.Image(width: 32, height: 19);
    for (final bytes in [img.encodeJpg(image), img.encodePng(image)]) {
      final data = await CameraExif.fromBytes(bytes, includeDimensions: true);
      expect(data?.metadata.width, 32);
      expect(data?.metadata.height, 19);
      expect(data?.metadata.capturedDate, isEmpty);
      expect(await CameraExif.fromBytes(bytes), isNull);
    }
  });

  test(
    'camera and exported photo metadata parser reads GPS IFD coordinates',
    () async {
      final bytes = ByteData(256);
      void short(int offset, int value) =>
          bytes.setUint16(offset, value, Endian.little);
      void long(int offset, int value) =>
          bytes.setUint32(offset, value, Endian.little);
      void field(int offset, int tag, int type, int count, int value) {
        short(offset, tag);
        short(offset + 2, type);
        long(offset + 4, count);
        long(offset + 8, value);
      }

      short(0, 0x4949);
      short(2, 42);
      long(4, 8);
      short(8, 2);
      field(10, 0x010f, 2, 6, 200);
      field(22, 0x8825, 4, 1, 44);
      short(44, 4);
      field(46, 0x0001, 2, 2, 0x004e);
      field(58, 0x0002, 5, 3, 128);
      field(70, 0x0003, 2, 2, 0x0045);
      field(82, 0x0004, 5, 3, 152);
      long(128, 31);
      long(132, 1);
      long(136, 12);
      long(140, 1);
      long(144, 0);
      long(148, 1);
      long(152, 121);
      long(156, 1);
      long(160, 28);
      long(164, 1);
      long(168, 0);
      long(172, 1);
      bytes.buffer.asUint8List().setRange(200, 206, 'Nikon\u0000'.codeUnits);

      final metadata = (await CameraExif.fromBytes(bytes.buffer.asUint8List()))
          ?.metadata;
      expect(metadata?.latitude, closeTo(31.2, 0.000001));
      expect(metadata?.longitude, closeTo(121.466667, 0.000001));
      expect(metadata?.hasGps, isTrue);
    },
  );

  testWidgets('相机旧缓存中的未知日期由分段 EXIF 补回并按日重排，下载标识保持原值', (tester) async {
    final driver = _MetadataCamera();
    final cache = File(
      '${directory.path}/gallery_cache/camera_list_FAKE_${identityHashCode(driver)}_all.json',
    );
    cache.parent.createSync();
    cache.writeAsStringSync(jsonEncode(driver.items));
    await _openGallery(tester, driver);
    expect(driver.requests, [0, 32768]);
    expect(find.text('未知日期'), findsNothing);
    expect(
      tester.getTopLeft(find.textContaining('12月24日')).dy,
      lessThan(tester.getTopLeft(find.textContaining('12月23日')).dy),
    );
    final saved = (jsonDecode(cache.readAsStringSync()) as List)
        .map((v) => CameraFileItem.fromJson(v))
        .firstWhere((i) => i.handle == 668);
    expect(saved.captureDate, '');
    expect(saved.effectiveCaptureDate, '2026:12:24 19:52:24');
    final pair = CameraMediaGroup(
      baseName: 'pair',
      jpegItem: driver.items.first,
      rawItem: saved,
    );
    expect(pair.captureDate, saved.effectiveCaptureDate);
  });

  testWidgets('打开详情后补齐迟到的曝光参数', (tester) async {
    final gate = Completer<void>();
    final driver = _MetadataCamera(gate: gate);
    await _openGallery(tester, driver);
    await tester.tap(find.byKey(const ValueKey('DSC_0668')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
    expect(find.byIcon(Icons.center_focus_strong_outlined), findsNothing);
    expect(find.byIcon(ZIcons.info).hitTestable(), findsNothing);
    await tester.tapAt(tester.getCenter(find.byType(InteractiveViewer)));
    await tester.pump(const Duration(milliseconds: 350));
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(find.byIcon(ZIcons.info).hitTestable());
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
    gate.complete();
    await _flushTimers(tester);
    expect(find.text('1/20s'), findsOneWidget);
    expect(find.text('200'), findsOneWidget);
    expect(find.text('2026.12.24 19:52'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('入队后数量从同步按钮飞向传输中心', (tester) async {
    AppSettings.instance.askFormat = false;
    await _openGallery(tester, _MetadataCamera());
    await tester.longPress(find.byKey(const ValueKey('DSC_0669')));
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(find.byTooltip('同步到手机'));
    await tester.pump();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    final start = tester.getCenter(find.text('+1'));
    await tester.pump(const Duration(milliseconds: 350));
    expect(tester.getCenter(find.text('+1')).dy, lessThan(start.dy));
    expect(find.textContaining('已加入传输队列'), findsNothing);
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('+1'), findsNothing);
    expect(find.byIcon(Icons.cloud_download_outlined), findsOneWidget);
  });

  testWidgets('缩略图缓存淘汰与刷新重试不会留下永久空白', (tester) async {
    final history = ExportHistoryManager();
    final file = File('${directory.path}/poster.png')
      ..writeAsBytesSync(_pngBytes());
    ExportedMediaItem video(int i) => ExportedMediaItem(
      file: file,
      fileName: 'preview_$i.mp4',
      baseName: 'preview_$i',
      mediaUri: 'content://zync-test/video/$i',
      size: i,
      modifiedTime: DateTime(2026, 12, 21),
    );
    final item = video(0);
    history.cacheVideoThumb(item, file);
    Widget app(ExportedMediaItem media, {int retry = 0, int width = 360}) =>
        MaterialApp(
          home: Center(
            child: SizedBox.square(
              dimension: 80,
              child: ExportedMediaImage(
                item: media,
                retryGeneration: retry,
                cacheWidth: width,
                showVideoOverlay: false,
              ),
            ),
          ),
        );
    await tester.pumpWidget(app(item));
    expect(find.byType(Image), findsOneWidget);
    for (var i = 1; i <= 121; i++) {
      history.cacheVideoThumb(video(i), file);
    }
    expect(history.peekVideoThumb(item), isNull);
    await tester.pumpWidget(app(item, width: 96));
    expect(find.byType(Image), findsOneWidget);

    var available = false;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(native, (call) async {
          if (call.method == 'getVideoThumbnail') {
            return available ? file.path : null;
          }
          return null;
        });
    final retryItem = video(122);
    await tester.pumpWidget(app(retryItem));
    await tester.pumpAndSettle();
    expect(find.byIcon(Icons.broken_image_outlined), findsOneWidget);
    available = true;
    await tester.pumpWidget(app(retryItem, retry: 1));
    for (var i = 0; i < 10 && find.byType(Image).evaluate().isEmpty; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 10)),
      );
      await tester.pump();
    }
    expect(find.byType(Image), findsOneWidget);
    expect(find.byIcon(Icons.broken_image_outlined), findsNothing);
  });

  test('resolveSectionedGridIndex 跨日期分组坐标映射与标题吸附', () {
    // 3 列，宽 308，padding 左右 4 -> gridW=300，spacing=3 -> itemW=(300-6)/3=98, itemH=98
    // header=42, gap=12
    // 分组0: 4张 (2行: 98+3+98=199)，header [0,42)，grid [42,241)，gap [241,253)
    // 分组1: 2张 (1行: 98)，header [253,295)，grid [295,393)
    int? at(double x, double y, {double scroll = 0}) =>
        resolveSectionedGridIndex(
          localPosition: Offset(x, y),
          viewportWidth: 308,
          scrollOffset: scroll,
          crossAxisCount: 3,
          gridPadding: const EdgeInsets.fromLTRB(4, 0, 4, 0),
          spacing: 3,
          childAspectRatio: 1.0,
          headerHeight: 42,
          sectionBottomGap: 12,
          sectionCounts: const [4, 2],
        );

    expect(at(50, 10), 0); // 标题吸附首行第0列
    expect(at(50, 50), 0); // 第0组第0张
    expect(at(150, 50), 1); // 第0组第1张
    expect(at(250, 160), 3); // 第0组第2行右侧夹到最后一张 (3)
    expect(at(50, 245), 3); // 底部间距吸附第0组最后一行
    expect(at(50, 310), 4); // 第1组第0张 (global 4)
    expect(at(150, 310), 5); // 第1组第1张 (global 5)
    expect(at(150, 200, scroll: 110), 5); // 考虑 scrollOffset
  });

  testWidgets('相机卡：日期分组倒序、存储空间进度条展示、隐藏文件名与大小', (tester) async {
    tester.view.physicalSize = const Size(400, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    const gib = 1024 * 1024 * 1024;
    final storage = CameraStorageInfo(
      storageId: 1,
      maxCapacityBytes: 256 * gib,
      freeSpaceBytes: 256 * gib - (5.4 * gib).round(),
    );
    final items = <CameraFileItem>[
      CameraFileItem(
        handle: 1,
        storageId: 1,
        format: 0x3801,
        size: (6.4 * 1024 * 1024).round(),
        fileName: 'DSC_0253.JPG',
        captureDate: '${_fixtureYear}1217T090000',
      ),
      CameraFileItem(
        handle: 2,
        storageId: 1,
        format: 0x3801,
        size: (6.4 * 1024 * 1024).round(),
        fileName: 'DSC_0254.JPG',
        captureDate: '${_fixtureYear}1216T180000',
      ),
      CameraFileItem(
        handle: 3,
        storageId: 1,
        format: 0x3801,
        size: (8.2 * 1024 * 1024).round(),
        fileName: 'DSC_0100.JPG',
        captureDate: '${_previousFixtureYear}1201T120000',
      ),
    ];

    final driver = _DatedDriver(storageInfo: storage, items: items);
    final downloads = DownloadManager(driver: driver);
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

    for (var i = 0; i < 60 && find.text('12月17日').evaluate().isEmpty; i++) {
      await tester.pump(const Duration(milliseconds: 50));
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 10)),
      );
      await tester.pump();
    }

    // 日期标题按新到旧排列
    expect(find.text('12月17日'), findsOneWidget);
    expect(find.text('12月16日'), findsOneWidget);
    expect(find.text('${_previousFixtureYear}年12月1日'), findsOneWidget);
    final y17 = tester.getTopLeft(find.text('12月17日')).dy;
    final y16 = tester.getTopLeft(find.text('12月16日')).dy;
    final yLastYear = tester.getTopLeft(find.text('${_previousFixtureYear}年12月1日')).dy;
    expect(y17, lessThan(y16));
    expect(y16, lessThan(yLastYear));

    // 存储空间条展示
    expect(find.text('5.4GB/256GB'), findsOneWidget);
    expect(find.byType(LinearProgressIndicator), findsOneWidget);

    // 不再显示文件名与文件大小
    expect(find.text('DSC_0253.JPG'), findsNothing);
    expect(find.text('DSC_0254.JPG'), findsNothing);
    expect(find.text('6.4 MB'), findsNothing);

    await _flushTimers(tester);
  });

  testWidgets('相机卡：不支持存储容量读取时自动隐藏进度条', (tester) async {
    tester.view.physicalSize = const Size(400, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final driver = _DatedDriver(
      storageInfo: null,
      items: [
        CameraFileItem(
          handle: 1,
          storageId: 1,
          format: 0x3801,
          size: 4096,
          fileName: 'DSC_0001.JPG',
          captureDate: '${_fixtureYear}1217T090000',
        ),
      ],
    );
    final downloads = DownloadManager(driver: driver);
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

    for (var i = 0; i < 60 && find.text('12月17日').evaluate().isEmpty; i++) {
      await tester.pump(const Duration(milliseconds: 50));
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 10)),
      );
      await tester.pump();
    }

    expect(find.byType(LinearProgressIndicator), findsNothing);
    await _flushTimers(tester);
  });

  testWidgets('已导出按 EXIF 和媒体拍摄日分组，清理大图临时文件后仍显示缩略图', (tester) async {
    final bytes = _pngBytes();
    final header = _cameraHeader();
    final copy = File(directory.path + '/viewer.tmp')..writeAsBytesSync(bytes);
    final exported = DateTime(2026, 12, 27).millisecondsSinceEpoch;
    const uri = 'content://media/external/images/media/5867';
    mockSavedMedia = [
      {
        'uri': uri,
        'name': 'DSC_0668.JPG',
        'size': header.length,
        'modified': exported,
        'taken': exported,
      },
      {
        'uri': uri + '1',
        'name': 'DSC_0600.JPG',
        'size': bytes.length,
        'modified': exported,
        'taken': DateTime(2026, 12, 13).millisecondsSinceEpoch,
      },
    ];
    var copies = 0;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(native, (call) async {
          switch (call.method) {
            case 'listSavedMedia':
              return mockSavedMedia;
            case 'savedMetadataBlock':
              if (call.arguments['uri'] != uri) return null;
              final start = call.arguments['offset'] as int;
              return Uint8List.sublistView(
                header,
                start,
                start + (call.arguments['length'] as int),
              );
            case 'savedThumbnail':
              return bytes;
            case 'materializeMedia':
              copies++;
              return copy.path;
            default:
              return null;
          }
        });
    await tester.runAsync(() => ExportHistoryManager().refresh());
    await _openGallery(
      tester,
      _MetadataCamera()..state = CameraConnectionState.disconnected,
    );
    await tester.tap(find.text('相机卡'));
    await tester.pumpAndSettle();
    final notice = find.byType(ZDialog);
    expect(notice, findsOneWidget);
    expect(
      find.descendant(of: notice, matching: find.byType(ZGlass)),
      findsOneWidget,
    );
    await tester.tap(
      find.descendant(of: notice, matching: find.byType(ZButton)),
    );
    await tester.pumpAndSettle();
    expect(copies, 0);
    expect(find.textContaining('12月27日'), findsNothing);
    expect(
      tester.getTopLeft(find.textContaining('12月24日')).dy,
      lessThan(tester.getTopLeft(find.textContaining('12月13日')).dy),
    );
    final card = find.byKey(const ValueKey('exported_DSC_0668.JPG'));
    final heart = find.descendant(
      of: card,
      matching: find.byIcon(Icons.favorite_rounded),
    );
    expect(heart, findsNothing);
    await tester.tap(card);
    await _flushTimers(tester);
    expect(find.byType(FullScreenLocalImageViewer), findsOneWidget);
    expect(find.byIcon(Icons.center_focus_strong_outlined), findsNothing);
    expect(find.text('原片 100%'), findsNothing);
    expect(copies, greaterThan(0));
    copy.deleteSync();
    PaintingBinding.instance.imageCache.clear();
    await tester.tapAt(tester.getCenter(find.byType(InteractiveViewer)));
    await tester.pump(const Duration(milliseconds: 350));
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(find.byIcon(Icons.favorite_border_rounded).hitTestable());
    await tester.pump();
    await tester.tap(find.byIcon(ZIcons.back).hitTestable());
    await _flushTimers(tester);
    expect(card, findsOneWidget);
    expect(heart, findsOneWidget);
    final icon = tester.getCenter(heart);
    final thumbnail = tester.getRect(card);
    expect(icon.dx, greaterThan(thumbnail.center.dx));
    expect(icon.dy, greaterThan(thumbnail.center.dy));
    AppSettings.instance.setGalleryPhotoFavorite(uri, false);
    await tester.pump();
    expect(heart, findsNothing);
    expect(find.byIcon(Icons.broken_image), findsNothing);
    expect(find.byIcon(Icons.broken_image_outlined), findsNothing);
    expect(
      find.descendant(of: card, matching: find.byType(Image)),
      findsOneWidget,
    );
  });

  testWidgets('已导出相册：按日期倒序分组、隐藏文件名与大小及重复角标', (tester) async {
    tester.view.physicalSize = const Size(400, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final f1 = File('${directory.path}/DSC_0301.JPG')
      ..writeAsBytesSync(_pngBytes());
    final f2 = File('${directory.path}/DSC_0302.JPG')
      ..writeAsBytesSync(_pngBytes());
    mockSavedMedia = [
      {
        'uri': f1.path,
        'name': 'DSC_0301.JPG',
        'size': (6.4 * 1024 * 1024).round(),
        'modified': DateTime(_fixtureYear, 12, 17, 10, 0).millisecondsSinceEpoch,
        'path': f1.path,
      },
      {
        'uri': f2.path,
        'name': 'DSC_0302.JPG',
        'size': (4.2 * 1024 * 1024).round(),
        'modified': DateTime(_previousFixtureYear, 12, 1, 10, 0).millisecondsSinceEpoch,
        'path': f2.path,
      },
    ];

    final driver = _DatedDriver(items: const [])
      ..state = CameraConnectionState.disconnected;
    final downloads = DownloadManager(driver: driver);
    final shoot = ShootAndTransferController(
      driver: driver,
      downloadManager: downloads,
    );
    addTearDown(() {
      shoot.dispose();
      downloads.dispose();
    });

    await tester.runAsync(() => ExportHistoryManager().refresh());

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

    for (var i = 0; i < 60 && find.text('12月17日').evaluate().isEmpty; i++) {
      await tester.pump(const Duration(milliseconds: 50));
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 10)),
      );
      await tester.pump();
    }

    expect(find.text('12月17日'), findsOneWidget);
    expect(find.text('${_previousFixtureYear}年12月1日'), findsOneWidget);
    expect(find.text('DSC_0301.JPG'), findsNothing);
    expect(find.text('DSC_0302.JPG'), findsNothing);
    expect(find.text('6.4 MB'), findsNothing);
    expect(find.text('4.2 MB'), findsNothing);

    // 卡片为 1:1 正方形
    final cardRect = tester.getSize(
      find.byKey(const ValueKey('exported_DSC_0301.JPG')).first,
    );
    expect(cardRect.width, closeTo(cardRect.height, 0.5));

    await _flushTimers(tester);
  });

  testWidgets('跨日期分组长按滑动多选与日期标题全选当日', (tester) async {
    tester.view.physicalSize = const Size(400, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final items = <CameraFileItem>[
      CameraFileItem(
        handle: 1,
        storageId: 1,
        format: 0x3801,
        size: 4096,
        fileName: 'DSC_0401.JPG',
        captureDate: '${_fixtureYear}1217T100000',
      ),
      CameraFileItem(
        handle: 2,
        storageId: 1,
        format: 0x3801,
        size: 4096,
        fileName: 'DSC_0402.JPG',
        captureDate: '${_fixtureYear}1217T090000',
      ),
      CameraFileItem(
        handle: 3,
        storageId: 1,
        format: 0x3801,
        size: 4096,
        fileName: 'DSC_0403.JPG',
        captureDate: '${_fixtureYear}1216T120000',
      ),
    ];

    final driver = _DatedDriver(items: items);
    final downloads = DownloadManager(driver: driver);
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

    final card1 = find.byKey(const ValueKey<String>('DSC_0401'));
    final card3 = find.byKey(const ValueKey<String>('DSC_0403'));
    for (var i = 0; i < 60 && card3.evaluate().isEmpty; i++) {
      await tester.pump(const Duration(milliseconds: 50));
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 10)),
      );
      await tester.pump();
    }

    // 跨日期分组从 card1 长按拖动到 card3，应选中 3 组
    final from = tester.getCenter(card1);
    final to = tester.getCenter(card3);
    final gesture = await tester.startGesture(from);
    await tester.pump(const Duration(milliseconds: 700));
    for (var i = 1; i <= 6; i++) {
      await gesture.moveTo(Offset.lerp(from, to, i / 6)!);
      await tester.pump(const Duration(milliseconds: 16));
    }
    await gesture.up();
    await tester.pump();
    expect(find.textContaining('已选择 3 组媒体'), findsOneWidget);

    // 点击 12月17日 的标题复选圈，取消当天 2 张，剩余 1 张
    final day17Header = find.ancestor(
      of: find.text('12月17日'),
      matching: find.byType(Row),
    );
    final day17Toggle = find.descendant(
      of: day17Header,
      matching: find.byIcon(Icons.check_circle),
    );
    await tester.tap(day17Toggle.first);
    await tester.pump();
    expect(find.textContaining('已选择 1 组媒体'), findsOneWidget);

    await _flushTimers(tester);
  });

  test('GalleryZoomTier 列数映射与 computeItemTopOffsetInSections 计算正确', () {
    expect(GalleryZoomTier.dayLarge.columnsForWidth(390), 4);
    expect(GalleryZoomTier.dayCompact.columnsForWidth(390), 5);
    expect(GalleryZoomTier.month.columnsForWidth(390), 8);
    expect(GalleryZoomTier.year.columnsForWidth(390), 16);

    expect(GalleryZoomTier.dayLarge.columnsForWidth(600), 8);
    expect(GalleryZoomTier.dayCompact.columnsForWidth(800), 9);
    expect(GalleryZoomTier.month.columnsForWidth(1024), 18);
    expect(GalleryZoomTier.year.columnsForWidth(1280), 36);

    expect(GalleryZoomTier.dayLarge.isDenseOverview, isFalse);
    expect(GalleryZoomTier.dayCompact.isDenseOverview, isFalse);
    expect(GalleryZoomTier.month.isDenseOverview, isTrue);
    expect(GalleryZoomTier.year.isDenseOverview, isTrue);

    // 3 列，宽 308，padding 左右 4 -> gridW=300，spacing=3 -> itemW=98, itemH=98
    // header=42, gap=12; 分组0有4张(2行), 分组1有2张
    double topOf(int idx) => computeItemTopOffsetInSections(
      flatIndex: idx,
      viewportWidth: 308,
      crossAxisCount: 3,
      gridPadding: const EdgeInsets.fromLTRB(4, 4, 4, 0),
      spacing: 3,
      childAspectRatio: 1.0,
      headerHeight: 42,
      sectionBottomGap: 12,
      sectionCounts: const [4, 2],
    );
    expect(topOf(0), closeTo(4 + 42, 0.01));
    expect(topOf(3), closeTo(4 + 42 + 98 + 3, 0.01));
    expect(topOf(4), closeTo(4 + 42 + 98 + 3 + 98 + 12 + 42, 0.01));
  });

  test('AppSettings 独立记忆相机卡与已导出缩放档位', () {
    AppSettings.instance.resetForTest();
    expect(AppSettings.instance.cameraGalleryZoomTier, 0);
    expect(AppSettings.instance.exportedGalleryZoomTier, 0);

    AppSettings.instance.setCameraGalleryZoomTier(2);
    AppSettings.instance.setExportedGalleryZoomTier(3);
    expect(AppSettings.instance.cameraGalleryZoomTier, 2);
    expect(AppSettings.instance.exportedGalleryZoomTier, 3);

    // 钳制到 0..3
    AppSettings.instance.setCameraGalleryZoomTier(99);
    AppSettings.instance.setExportedGalleryZoomTier(-5);
    expect(AppSettings.instance.cameraGalleryZoomTier, 3);
    expect(AppSettings.instance.exportedGalleryZoomTier, 0);

    AppSettings.instance.resetForTest();
    expect(AppSettings.instance.cameraGalleryZoomTier, 0);
    expect(AppSettings.instance.exportedGalleryZoomTier, 0);
  });

  testWidgets('双指缩放 4→5→8(按月)→16(按年)、后两档隐藏角标且点击放大至 5 列', (tester) async {
    tester.view.physicalSize = const Size(400, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final items = <CameraFileItem>[
      CameraFileItem(
        handle: 1,
        storageId: 1,
        format: 0xB101,
        size: 16 * 1024 * 1024,
        fileName: 'DSC_0501.NEF',
        captureDate: '${_fixtureYear}1217T100000',
      ),
      CameraFileItem(
        handle: 2,
        storageId: 1,
        format: 0x3801,
        size: 4096,
        fileName: 'DSC_0502.JPG',
        captureDate: '${_fixtureYear}1105T100000',
      ),
      CameraFileItem(
        handle: 3,
        storageId: 1,
        format: 0x3801,
        size: 4096,
        fileName: 'DSC_0503.JPG',
        captureDate: '${_previousFixtureYear}1201T100000',
      ),
    ];

    final driver = _DatedDriver(items: items);
    final downloads = DownloadManager(driver: driver);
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

    for (var i = 0; i < 60 && find.text('12月17日').evaluate().isEmpty; i++) {
      await tester.pump(const Duration(milliseconds: 50));
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 10)),
      );
      await tester.pump();
    }
    // 推进完成波浪入场动画
    await tester.pump(const Duration(milliseconds: 550));

    int currentCols() {
      final grid = tester.widget<SliverGrid>(find.byType(SliverGrid).first);
      return (grid.gridDelegate as SliverGridDelegateWithFixedCrossAxisCount)
          .crossAxisCount;
    }

    Future<void> pinchIn() async {
      const center = Offset(200, 450);
      final g1 = await tester.startGesture(center + const Offset(-120, 0));
      final g2 = await tester.startGesture(center + const Offset(120, 0));
      await tester.pump(const Duration(milliseconds: 16));
      await g1.moveTo(center + const Offset(-90, 0));
      await tester.pump(const Duration(milliseconds: 16));
      final moving = find.byKey(const ValueKey(('reflow', 0)));
      expect(moving, findsOneWidget);
      final startRect = tester.getRect(moving);
      final movingWidget = tester.widget(moving);
      final scrollView = tester.widget<CustomScrollView>(
        find.byType(CustomScrollView),
      );
      await g2.moveTo(center + const Offset(95, 0));
      await tester.pump(const Duration(milliseconds: 16));
      final nextRect = tester.getRect(moving);
      expect(nextRect.width, lessThan(startRect.width));
      expect(tester.widget(moving), same(movingWidget));
      expect(tester.widget(find.byType(CustomScrollView)), same(scrollView));
      expect(find.byType(CustomScrollView), findsOneWidget);
      expect(find.textContaining(RegExp(r'按[日月年] ·')), findsNothing);
      await g1.moveTo(center + const Offset(-65, 0));
      await g2.moveTo(center + const Offset(65, 0));
      await tester.pump(const Duration(milliseconds: 16));
      await g1.up();
      await g2.up();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
    }

    final rawBadge = find.descendant(
      of: find.byKey(const ValueKey<String>('DSC_0501')),
      matching: find.text('RAW'),
    );

    // 默认 4 列，显示 RAW 角标与按日标题
    expect(currentCols(), 4);
    expect(find.text('12月17日'), findsOneWidget);
    expect(rawBadge, findsOneWidget);

    // 4 → 5（按日）
    await pinchIn();
    expect(currentCols(), 5);
    expect(AppSettings.instance.cameraGalleryZoomTier, 1);
    expect(rawBadge, findsOneWidget);

    // 5 → 8（按月：当年 12 月 / 当年 11 月 / 去年 12 月，隐藏角标）
    await pinchIn();
    expect(currentCols(), 8);
    expect(AppSettings.instance.cameraGalleryZoomTier, 2);
    expect(find.text('${_fixtureYear}年12月'), findsOneWidget);
    expect(find.text('${_fixtureYear}年11月'), findsOneWidget);
    expect(find.text('${_previousFixtureYear}年12月'), findsOneWidget);
    expect(rawBadge, findsNothing);

    // 在 8 列点击照片：不打开 FullScreenPhotoViewer，而是平滑放大至 5 列
    await tester.tap(find.byKey(const ValueKey<String>('DSC_0501')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 320));
    expect(find.byType(FullScreenPhotoViewer), findsNothing);
    expect(currentCols(), 5);
    expect(find.text('12月17日'), findsOneWidget);

    // 5 → 8 → 16（按年：当年 / 去年）
    await pinchIn();
    await pinchIn();
    expect(currentCols(), 16);
    expect(AppSettings.instance.cameraGalleryZoomTier, 3);
    expect(find.text('${_fixtureYear}年'), findsOneWidget);
    expect(find.text('${_previousFixtureYear}年'), findsOneWidget);
    expect(rawBadge, findsNothing);

    // 在 16 列点击照片同样平滑放大至 5 列
    await tester.tap(find.byKey(const ValueKey<String>('DSC_0502')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 320));
    expect(find.byType(FullScreenPhotoViewer), findsNothing);
    expect(currentCols(), 5);

    // 在 5 列点击照片正常打开全屏查看器
    await tester.tap(find.byKey(const ValueKey<String>('DSC_0502')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.byType(FullScreenPhotoViewer), findsOneWidget);

    await _flushTimers(tester);
  });

  Future<Finder> pumpZoomGrid(WidgetTester tester, int count) async {
    tester.view.physicalSize = const Size(400, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    final driver = _DatedDriver(
      items: List.generate(
        count,
        (i) => CameraFileItem(
          handle: i + 1,
          storageId: 1,
          format: 0x3801,
          size: 4096,
          fileName: 'IMG_${(i + 1).toString().padLeft(4, '0')}.JPG',
          captureDate: '${_fixtureYear}1217T100000',
        ),
      ),
    );
    final downloads = DownloadManager(driver: driver);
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
    final grid = find.byType(CustomScrollView);
    for (var i = 0; i < 60 && grid.evaluate().isEmpty; i++) {
      await tester.pump(const Duration(milliseconds: 50));
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 10)),
      );
      await tester.pump();
    }
    await tester.pump(const Duration(milliseconds: 550));
    return grid;
  }

  testWidgets('过拉只放大照片，换列在同一格叠化，右侧新增列和末行独立淡入淡出', (tester) async {
    final grid = await pumpZoomGrid(tester, 9);
    final date = find.text('12月17日');
    final card = find.byKey(const ValueKey('IMG_0009'));
    final image = find
        .descendant(of: card, matching: find.byType(Transform))
        .first;
    final dateRect = tester.getRect(date);
    final cardRect = tester.getRect(card);
    double scale() =>
        tester.widget<Transform>(image).transform.getMaxScaleOnAxis();
    final center = tester.getCenter(grid);
    final left = await tester.startGesture(center.translate(-90, 0));
    final right = await tester.startGesture(center.translate(90, 0));
    Future<void> spread(double radius) async {
      await left.moveTo(center.translate(-radius, 0));
      await right.moveTo(center.translate(radius, 0));
      await tester.pump(const Duration(milliseconds: 16));
    }

    await spread(135);
    expect(tester.getRect(date), dateRect);
    expect(tester.getRect(card), cardRect);
    expect(scale(), inExclusiveRange(1.0, 1.10));
    await spread(71);
    final secondRow = find.byKey(const ValueKey(('reflow', 4)));
    final replacement = find.byKey(const ValueKey(('reflow-in', 5)));
    final newColumn = find.byKey(const ValueKey(('reflow-in', 4)));
    final oldTail = find.byKey(const ValueKey(('reflow', 8)));
    final rect = tester.getRect(secondRow);
    expect(rect.left, closeTo(cardRect.left, 0.01));
    expect(tester.getRect(replacement), rectMoreOrLessEquals(rect));
    expect(tester.getRect(newColumn).left, greaterThan(300));
    expect(tester.getRect(newColumn).top, lessThan(rect.top));
    expect(tester.getRect(oldTail).top, greaterThan(rect.top));
    expect(find.byKey(const ValueKey(('reflow-in', 0))), findsNothing);
    double alpha(Finder tile) {
      final overlay = find.byType(Flow);
      final flow = tester.widget<Flow>(overlay);
      final probe = _GalleryPaintProbe(tester.getSize(overlay), flow);
      flow.delegate.paintChildren(probe);
      return probe.opacityByKey[tester.widget(tile).key]!;
    }

    expect(alpha(secondRow), 1.0);
    expect(alpha(replacement), inExclusiveRange(0.4, 0.6));
    expect(alpha(newColumn), inExclusiveRange(0.3, 0.7));
    expect(alpha(oldTail), closeTo(1 - alpha(replacement), 0.01));
    await spread(78);
    expect(alpha(newColumn), lessThan(0.3));
    expect(alpha(oldTail), greaterThan(0.7));
    await spread(90);
    expect(find.byType(Flow), findsNothing);
    expect(scale(), 1.0);
    await left.up();
    await right.up();
    await _flushTimers(tester);
  });

  testWidgets('双指跨档保持滚动锚点，回弹可中断且取消不提交档位', (tester) async {
    final grid = await pumpZoomGrid(tester, 160);
    final controller = tester.widget<CustomScrollView>(grid).controller!;
    controller.jumpTo(1450);
    await tester.pump();
    final viewport = tester.getRect(grid);
    final cards = find.descendant(
      of: grid,
      matching: find.byWidgetPredicate((w) {
        final key = w.key;
        return key is ValueKey<String> && key.value.startsWith('IMG_');
      }),
    );
    final visibleCards = cards.evaluate().where((e) {
      return viewport.contains(tester.getCenter(find.byWidget(e.widget)));
    });
    final anchorWidget = visibleCards.reduce((a, b) {
      double distance(Element e) =>
          (tester.getCenter(find.byWidget(e.widget)) - viewport.center)
              .distanceSquared;
      return distance(a) < distance(b) ? a : b;
    }).widget;
    final anchor = find.byKey(anchorWidget.key!);
    final center = tester.getCenter(anchor);
    final startPosition = controller.offset;
    final scrollElement = tester.element(grid);
    final g1 = await tester.startGesture(center.translate(-120, 0));
    final g2 = await tester.startGesture(center.translate(120, 0));
    await g1.moveTo(center.translate(-102, 0));
    await g2.moveTo(center.translate(102, 0));
    await tester.pump(const Duration(milliseconds: 16));
    final reflow = find.byType(Flow);
    expect(reflow, findsOneWidget);
    final anchorName = (anchorWidget.key! as ValueKey<String>).value;
    final index = 160 - int.parse(anchorName.substring(4));
    final moving = find.byKey(ValueKey(('reflow', index)));
    final beforePan = tester.getCenter(moving);
    await g1.moveBy(const Offset(0, 30));
    await g2.moveBy(const Offset(0, 30));
    await tester.pump(const Duration(milliseconds: 16));
    expect(tester.getCenter(moving).dy, greaterThan(beforePan.dy + 3));
    expect(controller.offset, startPosition);
    expect(tester.element(grid), same(scrollElement));

    await g1.moveTo(center.translate(-42, 30));
    await g2.moveTo(center.translate(42, 30));
    await tester.pump(const Duration(milliseconds: 16));
    expect(AppSettings.instance.cameraGalleryZoomTier, 2);
    expect(controller.offset, lessThan(startPosition));
    expect(tester.element(grid), same(scrollElement));
    await g1.up();
    await g2.up();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));
    expect(tester.getCenter(anchor).dy, closeTo(center.dy + 30, 1));

    final current = tester.getCenter(anchor);
    final left = await tester.startGesture(current.translate(-60, 0));
    final right = await tester.startGesture(current.translate(60, 0));
    await left.moveBy(const Offset(-8, 0));
    await right.moveBy(const Offset(8, 0));
    await tester.pump(const Duration(milliseconds: 16));
    await left.up();
    await right.up();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 20));
    expect(reflow, findsOneWidget);
    final widthBefore = tester.getRect(moving).width;
    final nextLeft = await tester.startGesture(current.translate(-60, 0));
    final nextRight = await tester.startGesture(current.translate(60, 0));
    await tester.pump(const Duration(milliseconds: 16));
    expect(tester.getRect(moving).width, closeTo(widthBefore, 0.1));
    await nextLeft.moveBy(const Offset(-20, 0));
    await nextRight.moveBy(const Offset(20, 0));
    await tester.pump(const Duration(milliseconds: 16));
    expect(tester.getRect(moving).width, greaterThan(widthBefore));
    await nextLeft.cancel();
    await nextRight.up();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));
    expect(reflow, findsNothing);
    expect(AppSettings.instance.cameraGalleryZoomTier, 2);
    expect(tester.takeException(), isNull);
    await _flushTimers(tester);
  });

  testWidgets('已导出与相机卡独立记忆缩放档位，且切回已导出不显示加载转圈与破损占位', (tester) async {
    tester.view.physicalSize = const Size(400, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final f1 = File('${directory.path}/DSC_0601.JPG')
      ..writeAsBytesSync(_pngBytes());
    mockSavedMedia = [
      {
        'uri': f1.path,
        'name': 'DSC_0601.JPG',
        'size': f1.lengthSync(),
        'modified': DateTime(_fixtureYear, 12, 17, 10, 0).millisecondsSinceEpoch,
        'path': f1.path,
      },
    ];
    await tester.runAsync(() => ExportHistoryManager().refresh());

    AppSettings.instance.setCameraGalleryZoomTier(1); // 5 列
    AppSettings.instance.setExportedGalleryZoomTier(2); // 8 列

    final driver = _DatedDriver(
      items: [
        CameraFileItem(
          handle: 1,
          storageId: 1,
          format: 0x3801,
          size: 4096,
          fileName: 'DSC_0602.JPG',
          captureDate: '${_fixtureYear}1217T100000',
        ),
      ],
    );
    final downloads = DownloadManager(driver: driver);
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

    for (var i = 0; i < 60 && find.text('12月17日').evaluate().isEmpty; i++) {
      await tester.pump(const Duration(milliseconds: 50));
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 10)),
      );
      await tester.pump();
    }
    await tester.pump(const Duration(milliseconds: 500));

    int currentCols() {
      final grid = tester.widget<SliverGrid>(find.byType(SliverGrid).first);
      return (grid.gridDelegate as SliverGridDelegateWithFixedCrossAxisCount)
          .crossAxisCount;
    }

    expect(currentCols(), 5);

    // 切到已导出：应直接呈现 8 列与当年 12 月，且不出现转圈或破损图标
    await tester.tap(find.textContaining('已导出'));
    await tester.pump();
    expect(find.byType(CircularProgressIndicator), findsNothing);
    expect(find.byIcon(Icons.broken_image), findsNothing);
    expect(find.byIcon(Icons.broken_image_outlined), findsNothing);
    expect(currentCols(), 8);
    expect(find.text('${_fixtureYear}年12月'), findsOneWidget);

    await _flushTimers(tester);
  });
}
