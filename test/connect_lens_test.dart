import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zync/l10n/l10n.dart';
import 'package:zync/protocol/camera_driver.dart';
import 'package:zync/ui/design/design.dart';
import 'package:zync/ui/root_scaffold.dart';
import 'package:zync/ui/screens/connect/link_camera_screen.dart';
import 'package:zync/ui/screens/connect_screen.dart';

import 'download_integrity_test.dart' show FakeDriver;
import 'helpers/pump_app.dart';

/// 可设定镜头参数的假驱动（FakeDriver 默认即为已连接状态）。
class _LensDriver extends FakeDriver {
  _LensDriver(this.params) : super(payload: Uint8List(0));

  CameraExposureParams params;

  @override
  Future<CameraExposureParams> fetchExposureParams() async => params;
}

void main() {
  /// 已连接状态挂载连接页（页面 initState 会读取一次镜头参数）。
  Future<void> mountConnected(WidgetTester tester, _LensDriver driver) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: ZyncTheme.lightTheme,
        home: ConnectScreen(driver: driver, onConnected: () {}),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('连接后展示相机真实镜头参数（不再显示写死的 50-250）', (tester) async {
    final driver = _LensDriver(
      const CameraExposureParams(
        lensInfo: '16-50mm',
        focalLength: '35mm',
        aperture: 'f/5.6',
      ),
    );
    await mountConnected(tester, driver);

    // 大字与「焦距范围」格都显示真实焦段
    expect(find.text('16-50mm'), findsWidgets);
    expect(find.text('35mm'), findsOneWidget);
    expect(find.text('f/5.6'), findsOneWidget);
    expect(find.text('已识别'), findsOneWidget);
    // 旧的写死占位数据必须消失
    expect(find.textContaining('50-250'), findsNothing);
    expect(find.text('Lens ID 12'), findsNothing);
    expect(find.text('VR'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('相机读不到镜头时显示占位与「未读取」', (tester) async {
    final driver = _LensDriver(const CameraExposureParams());
    await mountConnected(tester, driver);

    expect(find.text('未读取'), findsOneWidget);
    expect(find.textContaining('50-250'), findsNothing);
    expect(tester.takeException(), isNull);
  });
  testWidgets('未连接时主页只保留「前往连接」入口', (tester) async {
    final driver = _LensDriver(const CameraExposureParams());
    driver.state = CameraConnectionState.disconnected;
    await tester.pumpWidget(
      MaterialApp(
        theme: ZyncTheme.lightTheme,
        home: ConnectScreen(driver: driver, onConnected: () {}),
      ),
    );
    await tester.pumpAndSettle();

    final lang = L10n.current.localeName;
    expect(find.text(EngineL10n.linkGoConnect(lang)), findsOneWidget);
    expect(find.text('蓝牙实验'), findsNothing);
    expect(find.text('相机热点'), findsNothing);
    expect(find.text('USB'), findsNothing);

    await tester.tap(find.text(EngineL10n.linkGoConnect(lang)));
    await tester.pumpAndSettle();
    expect(find.byType(LinkCameraScreen), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('平板工作台限制相机宽度，传输入口排在快捷功能末行', (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(1240, 800);
    addTearDown(tester.view.reset);
    final driver = _LensDriver(const CameraExposureParams());
    driver.state = CameraConnectionState.disconnected;
    var transferOpens = 0;
    await tester.pumpWidget(
      MaterialApp(
        theme: ZyncTheme.lightTheme,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        locale: const Locale('en'),
        home: ConnectScreen(
          driver: driver,
          onConnected: () {},
          onOpenTransferCenter: () => transferOpens++,
        ),
      ),
    );
    await tester.pumpAndSettle();

    final cockpit = find.byType(ZInstrument);
    final l10n = AppLocalizations.of(tester.element(cockpit));
    final quickTransfer = find.text(l10n.hubBentoQuickTransferTitle);
    final transfers = find.text(l10n.hubBentoTransfersTitle);
    final liveView = find.text(l10n.hubBentoLiveViewTitle);
    final recent = find.text(l10n.hubRecentPhotosTitle);

    for (final width in [1240.0, 840.0]) {
      tester.view.physicalSize = Size(width, 800);
      await tester.pump();
      final cameraBounds = tester.getRect(cockpit);
      expect(cameraBounds.width, inInclusiveRange(320, 380));
      expect(
        tester.getTopLeft(quickTransfer).dx,
        greaterThan(cameraBounds.right),
      );
      expect(
        tester.getCenter(transfers).dy,
        greaterThan(tester.getCenter(quickTransfer).dy),
      );
      expect(
        tester.getCenter(transfers).dx,
        greaterThan(tester.getCenter(liveView).dx),
      );
      expect(
        tester.getTopLeft(recent).dy,
        greaterThan(tester.getBottomLeft(transfers).dy),
      );
      await tester.tap(transfers);
      expect(tester.takeException(), isNull);
    }
    expect(transferOpens, 2);

    tester.view.physicalSize = const Size(430, 800);
    await tester.pump();
    expect(
      tester.getTopLeft(quickTransfer).dy,
      greaterThan(tester.getRect(cockpit).bottom),
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('横屏工作台共用栏头边界，主体在可用区域纵向居中', (tester) async {
    await pumpZyncApp(
      tester,
      const RootScaffold(),
      locale: const Locale('en'),
      surfaceSize: const Size(1280, 720),
    );
    await tester.pumpAndSettle();

    final page = find.byType(ConnectScreen);
    final l10n = AppLocalizations.of(tester.element(page));
    final navigation = find.byKey(const ValueKey('zync_right_rail'));
    final heading = find.text(l10n.hubTitle);
    final help = find.widgetWithIcon(IconButton, Icons.help_outline_rounded);
    final camera = find.byType(ZInstrument);
    final transfer = find.ancestor(
      of: find.text(l10n.hubBentoTransfersTitle),
      matching: find.byType(ZCard),
    );
    final recent = find.text(l10n.hubRecentPhotosTitle);
    final content = find.byKey(const ValueKey('connect-dashboard-content'));
    final viewport = find.ancestor(
      of: content,
      matching: find.byType(FittedBox),
    );
    final verticalScroll = find.ancestor(
      of: content,
      matching: find.byType(SingleChildScrollView),
    );

    for (final size in [const Size(1280, 720), const Size(1600, 900)]) {
      tester.view.physicalSize = size;
      await tester.pump();
      final pane = tester.getRect(page);
      final left = tester.getRect(camera).left;
      final right = tester.getRect(transfer).right;
      expect(pane.right, lessThan(tester.getRect(navigation).left));
      expect(left - pane.left, closeTo(pane.right - right, 0.01));
      expect(tester.getRect(heading).left, closeTo(left, 0.01));
      expect(tester.getRect(recent).left, closeTo(left, 0.01));
      expect(tester.getRect(help).right, closeTo(right, 0.01));
      final area = tester.getRect(viewport);
      final dashboard = tester.getRect(content);
      expect(dashboard.center.dy, closeTo(area.center.dy, 0.01));
      expect(dashboard.bottom, lessThan(area.bottom));
      expect(verticalScroll, findsNothing);
      expect(tester.takeException(), isNull);
    }

    tester.view.physicalSize = const Size(1280, 360);
    await tester.pump();
    final area = tester.getRect(viewport);
    final dashboard = tester.getRect(content);
    expect(dashboard.top, greaterThanOrEqualTo(area.top - 0.01));
    expect(dashboard.bottom, lessThanOrEqualTo(area.bottom + 0.01));
    expect(dashboard.center, area.center);
    expect(verticalScroll, findsNothing);
    expect(
      find.text(l10n.hubBentoTransfersTitle).hitTestable(),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
  });
}
