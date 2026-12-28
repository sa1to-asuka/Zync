import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:zync/core/settings/app_settings.dart';
import 'package:zync/ui/design/design.dart';
import 'package:zync/core/utils/lru_image_cache.dart';
import 'package:zync/engine/transfer/export_history_manager.dart';
import 'package:zync/protocol/camera_driver.dart';
import 'package:zync/ui/screens/gallery_screen.dart';

import 'download_integrity_test.dart' show FakeDriver;

/// 两张照片的假驱动，供相机查看器使用。
class _TwoItemDriver extends FakeDriver {
  _TwoItemDriver() : super(payload: _pngBytes());

  final List<CameraFileItem> items = [
    CameraFileItem(
      handle: 0x1001,
      storageId: 1,
      format: 0x3801,
      size: 4096,
      fileName: 'DSC_0001.JPG',
      captureDate: '2026.10.11 10:00',
    ),
    CameraFileItem(
      handle: 0x1002,
      storageId: 1,
      format: 0x3801,
      size: 4096,
      fileName: 'DSC_0002.JPG',
      captureDate: '2026.10.11 10:01',
    ),
  ];

  @override
  Future<List<int>> listObjectHandles([int? storageId]) async =>
      items.map((e) => e.handle).toList();

  @override
  Future<CameraFileItem?> getObjectInfo(int handle) async {
    for (final e in items) {
      if (e.handle == handle) return e;
    }
    return null;
  }

  @override
  Future<Uint8List> getThumbnail(int handle) async => _pngBytes();
}

Uint8List _pngBytes() {
  final image = img.Image(width: 40, height: 60);
  for (var y = 0; y < image.height; y++) {
    for (var x = 0; x < image.width; x++) {
      image.setPixelRgb(x, y, 180, 90, 40);
    }
  }
  return Uint8List.fromList(img.encodePng(image));
}

/// 有界推进真实异步（图片解码）+ 帧，替代会卡死的 pumpAndSettle。
Future<void> _settle(WidgetTester tester, [int rounds = 40]) async {
  for (var i = 0; i < rounds; i++) {
    await tester.pump(const Duration(milliseconds: 30));
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 15)),
    );
    await tester.pump();
  }
}

/// 记录发生了多少次 route pop，用来精确断言「没有触发返回」。
class _PopObserver extends NavigatorObserver {
  int pops = 0;

  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) {
    pops++;
    super.didPop(route, previousRoute);
  }
}

/// 打开查看器的宿主页，用于断言 route 是否被 pop。
class _Host extends StatelessWidget {
  const _Host({required this.viewer});

  final Widget viewer;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Center(
        child: ElevatedButton(
          onPressed: () =>
              Navigator.of(context)
                  .push(MaterialPageRoute<void>(builder: (_) => viewer)),
          child: const Text('打开大图'),
        ),
      ),
    );
  }
}

TransformationController _transformController(WidgetTester tester) => tester
    .widget<InteractiveViewer>(find.byType(InteractiveViewer))
    .transformationController!;

double _scale(WidgetTester tester) =>
    _transformController(tester).value.getMaxScaleOnAxis();

double? _page(WidgetTester tester) =>
    tester.widget<PageView>(find.byType(PageView)).controller!.page;

Future<void> _doubleTapAt(WidgetTester tester, Offset position) async {
  await tester.tapAt(position);
  await tester.pump(const Duration(milliseconds: 60));
  await tester.tapAt(position);
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 260));
}

void main() {
  late Directory dir;
  late List<ExportedMediaItem> items;

  setUp(() {
    AppSettings.instance.resetForTest();
    dir = Directory.systemTemp.createTempSync('zync_gesture_');
    items = [
      for (var i = 1; i <= 2; i++)
        (() {
          final file = File('${dir.path}/photo_$i.png')
            ..writeAsBytesSync(_pngBytes());
          return ExportedMediaItem(
            file: file,
            fileName: 'photo_$i.png',
            baseName: 'PHOTO_$i',
            size: file.lengthSync(),
            modifiedTime: DateTime(2026, 10, 14),
          );
        })(),
    ];
  });

  tearDown(() {
    AppSettings.instance.resetForTest();
    if (dir.existsSync()) dir.deleteSync(recursive: true);
  });

  Widget localViewer() => MaterialApp(
    theme: ZyncTheme.lightTheme,
    home: _Host(
      viewer: FullScreenLocalImageViewer(items: items, initialIndex: 0),
    ),
  );

  testWidgets('双击放大到 2.2×，再次双击回到 1×', (tester) async {
    tester.view.physicalSize = const Size(400, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(localViewer());
    await tester.tap(find.text('打开大图'));
    await _settle(tester, 20);

    final center = tester.getCenter(find.byType(InteractiveViewer).first);
    expect(_scale(tester), closeTo(1.0, 0.01), reason: '初始不应放大');

    await _doubleTapAt(tester, center);
    expect(_scale(tester), greaterThan(2.0), reason: '双击应放大到 2.2×');

    await _doubleTapAt(tester, center);
    expect(_scale(tester), closeTo(1.0, 0.01), reason: '再次双击应还原');
    expect(tester.takeException(), isNull);
  });

  testWidgets('未放大时水平滑动仍能翻到下一张', (tester) async {
    tester.view.physicalSize = const Size(400, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(localViewer());
    await tester.tap(find.text('打开大图'));
    await _settle(tester, 20);
    expect(_page(tester), 0);

    await tester.fling(
      find.byType(InteractiveViewer).first,
      const Offset(-320, 0),
      1200,
    );
    await _settle(tester, 20);

    expect(_page(tester), 1, reason: '未放大时水平滑动必须仍然翻页');
    expect(tester.takeException(), isNull);
  });

  testWidgets('未放大时向下拖超过阈值会关闭查看器', (tester) async {
    tester.view.physicalSize = const Size(400, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(localViewer());
    await tester.tap(find.text('打开大图'));
    await _settle(tester, 20);
    expect(find.byType(FullScreenLocalImageViewer), findsOneWidget);

    await tester.timedDrag(
      find.byType(InteractiveViewer).first,
      const Offset(0, 200),
      const Duration(milliseconds: 300),
    );
    await _settle(tester, 20);

    expect(
      find.byType(FullScreenLocalImageViewer),
      findsNothing,
      reason: '下拉 200dp 应关闭大图',
    );
    expect(find.text('打开大图'), findsOneWidget, reason: '应回到宿主页');
    expect(tester.takeException(), isNull);
  });

  testWidgets('未放大时向下拖不足阈值不会关闭查看器', (tester) async {
    tester.view.physicalSize = const Size(400, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(localViewer());
    await tester.tap(find.text('打开大图'));
    await _settle(tester, 20);

    await tester.timedDrag(
      find.byType(InteractiveViewer).first,
      const Offset(0, 60),
      const Duration(milliseconds: 300),
    );
    await _settle(tester, 20);

    expect(
      find.byType(FullScreenLocalImageViewer),
      findsOneWidget,
      reason: '轻拖应回弹而不是关闭',
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('放大后向下拖动是平移图片，不会关闭查看器', (tester) async {
    tester.view.physicalSize = const Size(400, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(localViewer());
    await tester.tap(find.text('打开大图'));
    await _settle(tester, 20);

    await _doubleTapAt(
      tester,
      tester.getCenter(find.byType(InteractiveViewer).first),
    );
    expect(_scale(tester), greaterThan(2.0));

    await tester.timedDrag(
      find.byType(InteractiveViewer).first,
      const Offset(0, 200),
      const Duration(milliseconds: 300),
    );
    await _settle(tester, 20);

    expect(
      find.byType(FullScreenLocalImageViewer),
      findsOneWidget,
      reason: '放大状态下下拉应平移图片而不是关闭',
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('双指缩放不会触发返回（回归：一放大就退出）', (tester) async {
    tester.view.physicalSize = const Size(400, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final observer = _PopObserver();
    await tester.pumpWidget(
      MaterialApp(
        theme: ZyncTheme.lightTheme,
        navigatorObservers: [observer],
        home: _Host(
          viewer: FullScreenLocalImageViewer(items: items, initialIndex: 0),
        ),
      ),
    );
    await tester.tap(find.text('打开大图'));
    await _settle(tester, 20);
    expect(find.byType(FullScreenLocalImageViewer), findsOneWidget);

    final center = tester.getCenter(find.byType(InteractiveViewer).first);
    final g1 = await tester.startGesture(
      center - const Offset(60, 0),
      pointer: 1,
    );
    final g2 = await tester.startGesture(
      center + const Offset(60, 0),
      pointer: 2,
    );
    await tester.pump();

    // 双指张开：真实捏合放大
    await g1.moveBy(const Offset(-60, 0));
    await g2.moveBy(const Offset(60, 0));
    await tester.pump();
    expect(_scale(tester), greaterThan(1.0), reason: '双指张开应放大');

    // 继续带明显向下分量移动：旧实现会在这里把两指位移误判成下拉关闭
    await g1.moveBy(const Offset(0, 160));
    await g2.moveBy(const Offset(0, 160));
    await tester.pump();

    await g1.up();
    await g2.up();
    await tester.pump();
    await _settle(tester, 20);

    expect(observer.pops, 0, reason: '双指缩放 / 双指平移绝不能触发返回上一级');
    expect(find.byType(FullScreenLocalImageViewer), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('先横滑再加入第二指，能锁定当前照片并连续放大缩小', (tester) async {
    tester.view.physicalSize = const Size(400, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(localViewer());
    await tester.tap(find.text('打开大图'));
    await _settle(tester, 18);

    final left = await tester.startGesture(const Offset(170, 400));
    await left.moveBy(const Offset(-35, 0));
    await left.moveBy(const Offset(-25, 0));
    await tester.pump();
    final right = await tester.startGesture(const Offset(230, 400));
    await left.moveTo(const Offset(50, 400));
    await right.moveTo(const Offset(290, 400));
    await tester.pump();
    expect(_scale(tester), closeTo(2, 0.05));
    expect(tester.widget<PageView>(find.byType(PageView)).controller!.page, 0);
    await right.moveTo(const Offset(220, 400));
    await left.moveTo(const Offset(120, 400));
    await tester.pump();
    expect(_scale(tester), closeTo(1, 0.01));
    await right.up();
    await left.moveBy(const Offset(0, 170));
    await left.up();
    await _settle(tester, 15);
    expect(_page(tester), 0);
  });

  testWidgets('放大后横向拖动只移动照片，双击还原后可翻页', (tester) async {
    tester.view.physicalSize = const Size(400, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(localViewer());
    await tester.tap(find.text('打开大图'));
    await _settle(tester, 18);
    const center = Offset(200, 400);
    await _doubleTapAt(tester, center);
    final controller = _transformController(tester);
    final start = controller.value.getTranslation().x;
    await tester.flingFrom(const Offset(350, 400), const Offset(-290, 0), 1200);
    await _settle(tester, 18);
    expect(_page(tester), 0);
    expect(controller.value.getTranslation().x, lessThan(start - 50));
    await _doubleTapAt(tester, center);
    await tester.flingFrom(const Offset(350, 400), const Offset(-290, 0), 1200);
    await _settle(tester, 18);
    expect(_page(tester), 1);
  });

  testWidgets('双指以触点为中心缩放，松开一指能继续平移，松手后可再次缩小', (tester) async {
    tester.view.physicalSize = const Size(400, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(localViewer());
    await tester.tap(find.text('打开大图'));
    await _settle(tester, 18);
    final controller = _transformController(tester);
    const focus = Offset(160, 370);
    final left = await tester.startGesture(focus.translate(-50, 0));
    final right = await tester.startGesture(focus.translate(50, 0));
    await left.moveBy(const Offset(-50, 0));
    await right.moveBy(const Offset(50, 0));
    await tester.pump();
    expect(_scale(tester), closeTo(2, 0.02));
    expect((controller.toScene(focus) - focus).distance, lessThan(1));
    await right.up();
    final x = controller.value.getTranslation().x;
    await left.moveBy(const Offset(55, 0));
    await tester.pump();
    expect(controller.value.getTranslation().x, closeTo(x + 55, 1));
    await left.up();
    await tester.pump(const Duration(milliseconds: 300));
    final a = await tester.startGesture(const Offset(75, 400));
    final b = await tester.startGesture(const Offset(325, 400));
    await a.moveBy(const Offset(85, 0));
    await b.moveBy(const Offset(-85, 0));
    await a.up();
    await b.up();
    await _settle(tester, 10);
    expect(_scale(tester), closeTo(1, 0.01));
    expect(_page(tester), 0);
  });

  testWidgets('照片超过最大倍率后仅短暂弹性放大，松手回到上限', (tester) async {
    tester.view.physicalSize = const Size(400, 800);
    tester.view.devicePixelRatio = 1;
    AppSettings.instance.maxPhotoScale = 5;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(localViewer());
    await tester.tap(find.text('打开大图'));
    await _settle(tester, 18);

    final left = await tester.startGesture(const Offset(190, 400));
    final right = await tester.startGesture(const Offset(210, 400));
    await left.moveTo(const Offset(-40, 400));
    await right.moveTo(const Offset(440, 400));
    await tester.pump();

    expect(_scale(tester), greaterThan(5.0));
    expect(_scale(tester), lessThan(5.4));

    await left.up();
    await right.up();
    await _settle(tester, 12);
    expect(_scale(tester), closeTo(5.0, 0.01));
    expect(tester.takeException(), isNull);
  });

  testWidgets('高清分块实时跟随手势，横滑回弹后重新显示', (tester) async {
    tester.view.physicalSize = const Size(400, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    const nativeChannel = MethodChannel('com.zync.app/native_camera');
    const pathChannel = MethodChannel('plugins.flutter.io/path_provider');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(pathChannel, (_) async => dir.path);
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(nativeChannel, (call) async {
          return switch (call.method) {
            'photoSize' => <int>[40, 60],
            'photoMemory' => 128,
            'photoRegion' => _pngBytes(),
            _ => null,
          };
        });
    addTearDown(() {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(pathChannel, null);
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(nativeChannel, null);
    });

    await tester.pumpWidget(localViewer());
    await tester.tap(find.text('打开大图'));
    await _settle(tester, 18);
    const center = Offset(200, 400);
    await _doubleTapAt(tester, center);
    await _settle(tester, 30);

    const layerKey = ValueKey<String>('photo-detail-tile-layer');
    expect(find.byKey(layerKey), findsOneWidget);
    final visibleTiles = find.descendant(
      of: find.byKey(layerKey),
      matching: find.byType(RawImage),
    );
    expect(visibleTiles, findsOneWidget);
    final controller = _transformController(tester);

    final pan = await tester.startGesture(center);
    await pan.moveBy(const Offset(-35, 20));
    await tester.pump();
    final moved = tester.widget<Transform>(find.byKey(layerKey));
    expect(
      moved.transform.storage,
      orderedEquals(controller.value.storage),
      reason: '分块图层应在拖动当帧与 InteractiveViewer 使用同一个矩阵',
    );
    await pan.up();
    await _settle(tester, 12);

    await _doubleTapAt(tester, center);
    expect(_scale(tester), closeTo(1, 0.01));
    expect(visibleTiles, findsNothing);

    final pageDrag = await tester.startGesture(center);
    await pageDrag.moveBy(const Offset(-60, 0));
    await tester.pump();
    expect(
      find.byKey(layerKey),
      findsNothing,
      reason: '页面开始横向移动后，固定坐标的分块图层必须暂时隐藏',
    );
    await tester.pump(const Duration(milliseconds: 300));
    await pageDrag.up();
    await _settle(tester, 25);

    expect(_page(tester), 0);
    expect(
      find.byKey(layerKey),
      findsOneWidget,
      reason: '页面弹回原图后必须恢复分块图层，不能永久停留在隐藏状态',
    );
    await _doubleTapAt(tester, center);
    expect(visibleTiles, findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('图片尚未解码完成时双击也会在尺寸就绪后正确放大', (tester) async {
    tester.view.physicalSize = const Size(400, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      MaterialApp(
        theme: ZyncTheme.lightTheme,
        home: FullScreenLocalImageViewer(items: items, initialIndex: 0),
      ),
    );
    await tester.pump();
    final center = tester.getCenter(find.byType(InteractiveViewer).first);
    await _doubleTapAt(tester, center);
    await _settle(tester, 20);

    expect(_scale(tester), closeTo(2.2, 0.02));
    expect(tester.takeException(), isNull);
  });

  testWidgets('单击显隐工具栏，撤回下拉及系统取消均留在原图', (tester) async {
    await tester.pumpWidget(localViewer());
    await tester.tap(find.text('打开大图'));
    await _settle(tester, 18);
    final center = tester.getCenter(find.byType(InteractiveViewer));
    expect(find.byIcon(ZIcons.back).hitTestable(), findsNothing);
    expect(
      tester.widget<Scaffold>(find.byType(Scaffold).last).backgroundColor,
      Colors.black,
    );
    for (final visible in [true, false, true]) {
      await tester.tapAt(center);
      await tester.pump(const Duration(milliseconds: 350));
      await tester.pump(const Duration(milliseconds: 300));
      expect(
        find.byIcon(ZIcons.back).hitTestable(),
        visible ? findsOneWidget : findsNothing,
      );
      expect(
        find.byIcon(Icons.screen_rotation_outlined).hitTestable(),
        visible ? findsOneWidget : findsNothing,
      );
    }
    final pull = await tester.startGesture(center);
    await pull.moveBy(const Offset(0, 170));
    await tester.pump();
    await pull.moveTo(center.translate(0, -5));
    await pull.up();
    await _settle(tester, 12);
    expect(_page(tester), 0);
    final drag = await tester.startGesture(center);
    await drag.moveBy(const Offset(-250, 0));
    await tester.pump();
    await drag.cancel();
    await _settle(tester, 12);
    expect(tester.widget<PageView>(find.byType(PageView)).controller!.page, 0);
  });

  testWidgets('横屏切换沿用手机操作栏，退出后释放方向锁定', (tester) async {
    tester.view.physicalSize = const Size(400, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final orientations = <Object?>[];
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'SystemChrome.setPreferredOrientations') {
        orientations.add(call.arguments);
      }
      return null;
    });
    addTearDown(
      () => messenger.setMockMethodCallHandler(SystemChannels.platform, null),
    );

    await tester.pumpWidget(localViewer());
    await tester.tap(find.text('打开大图'));
    await _settle(tester, 18);
    await tester.tapAt(const Offset(200, 450));
    await _settle(tester, 24);
    final rotate = find.byIcon(Icons.screen_rotation_outlined);
    await tester.tap(rotate);
    expect(orientations.single, [
      'DeviceOrientation.landscapeLeft',
      'DeviceOrientation.landscapeRight',
    ]);

    tester.view.physicalSize = const Size(900, 400);
    await _settle(tester, 10);
    final dock = tester.getRect(find.byKey(const ValueKey('viewerBottomDock')));
    expect(dock.center.dx, closeTo(450, 1));
    expect(_page(tester), 0);
    await tester.tap(rotate);
    expect(orientations.last, ['DeviceOrientation.portraitUp']);
    await tester.tap(find.byIcon(ZIcons.back));
    await _settle(tester, 18);
    expect(orientations.last, isEmpty);
    expect(tester.takeException(), isNull);
  });

  testWidgets('横图保持垂直居中，双击平滑放大且拖到边缘能立即反向', (tester) async {
    tester.view.physicalSize = const Size(400, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    items.first.file.writeAsBytesSync(
      img.encodePng(img.Image(width: 120, height: 60)),
    );
    await tester.pumpWidget(localViewer());
    await tester.tap(find.text('打开大图'));
    await _settle(tester, 18);
    const center = Offset(200, 400);
    await tester.tapAt(center);
    await tester.pump(const Duration(milliseconds: 60));
    await tester.tapAt(center);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 40));
    expect(_scale(tester), inExclusiveRange(1.0, 2.2));
    await tester.pump(const Duration(milliseconds: 300));
    final controller = _transformController(tester);
    final finger = await tester.startGesture(center);
    await finger.moveBy(const Offset(320, 260));
    await tester.pump();
    expect(controller.toScene(center).dy, closeTo(400, 0.1));
    expect(controller.value.getTranslation().x, closeTo(0, 0.1));
    await finger.moveBy(const Offset(-35, 0));
    await tester.pump();
    expect(controller.value.getTranslation().x, closeTo(-35, 0.1));
    await finger.up();
    await _settle(tester, 10);
  });

  testWidgets('相机查看器可以一键导出当前这张', (tester) async {
    tester.view.physicalSize = const Size(400, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final driver = _TwoItemDriver();
    final exported = <CameraMediaGroup>[];

    await tester.pumpWidget(
      MaterialApp(
        theme: ZyncTheme.lightTheme,
        home: FullScreenPhotoViewer(
          groups: [
            CameraMediaGroup(baseName: 'DSC_0001', jpegItem: driver.items[0]),
            CameraMediaGroup(baseName: 'DSC_0002', jpegItem: driver.items[1]),
          ],
          initialIndex: 0,
          thumbCache: LruImageCache(),
          fullCache: LruImageCache(),
          driver: driver,
          resolveThumb: (file) => driver.getThumbnail(file.handle),
          onExportSingle: exported.add,
        ),
      ),
    );
    await _settle(tester, 20);

    final first = await tester.startGesture(const Offset(160, 400));
    final second = await tester.startGesture(const Offset(240, 400));
    await first.moveBy(const Offset(-40, 0));
    await second.moveBy(const Offset(40, 0));
    await tester.pump();
    expect(_scale(tester), closeTo(2, 0.01));
    await first.up();
    await second.up();
    await tester.pump(const Duration(milliseconds: 350));
    final exportButton = find.byIcon(ZIcons.download).hitTestable();
    expect(exportButton, findsNothing);
    await tester.tapAt(const Offset(200, 400));
    await tester.pump(const Duration(milliseconds: 350));
    await tester.pump(const Duration(milliseconds: 300));
    expect(exportButton, findsOneWidget, reason: '相机大图应提供「导出这张」入口');

    await tester.tap(exportButton);
    await tester.pump();

    expect(exported.length, 1, reason: 'onExportSingle 必须真的被调用');
    expect(exported.single.baseName, 'DSC_0001');
    expect(tester.takeException(), isNull);
  });

  testWidgets('本地查看器不显示导出按钮（图片已在本地）', (tester) async {
    tester.view.physicalSize = const Size(400, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      MaterialApp(
        theme: ZyncTheme.lightTheme,
        home: FullScreenLocalImageViewer(items: items, initialIndex: 0),
      ),
    );
    await _settle(tester, 20);

    await tester.tapAt(tester.getCenter(find.byType(InteractiveViewer)));
    await tester.pump(const Duration(milliseconds: 350));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.byIcon(ZIcons.share).hitTestable(), findsOneWidget);
    expect(find.byIcon(ZIcons.download), findsNothing);
    await tester.tap(find.byIcon(Icons.favorite_border_rounded));
    await tester.pumpAndSettle();
    expect(find.byIcon(Icons.favorite_rounded).hitTestable(), findsOneWidget);
    expect(
      AppSettings.instance.isGalleryPhotoFavorite(
        items.first.file.absolute.path,
      ),
      isTrue,
    );
    await tester.tap(find.byIcon(Icons.favorite_rounded));
    await tester.pumpAndSettle();
    expect(
      find.byIcon(Icons.favorite_border_rounded).hitTestable(),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
  });
}
