import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:zync/core/constants/open_source_credits.dart';
import 'package:zync/engine/ai/ai_provider_config.dart';
import 'package:zync/engine/retouch/retouch_models.dart';
import 'package:zync/engine/transfer/export_history_manager.dart';
import 'package:zync/l10n/app_localizations.dart';
import 'package:zync/ui/design/design.dart';
import 'package:zync/ui/screens/gallery_screen.dart';
import 'package:zync/ui/screens/settings_screen.dart';
import 'package:zync/ui/screens/watermark_screen.dart';
import 'package:zync/ui/widgets/ai_api_key_guide.dart';

Uint8List _sampleJpg() {
  final i = img.Image(width: 48, height: 32);
  img.fill(i, color: img.ColorRgb8(120, 130, 140));
  return Uint8List.fromList(img.encodeJpg(i));
}

void main() {
  group('API Key 配置指南修复验证', () {
    test('三语标题不再包含 3.0.1，且大图入口文案为 处理 / Process / 現像', () async {
      final zh = await AppLocalizations.delegate.load(const Locale('zh'));
      final en = await AppLocalizations.delegate.load(const Locale('en'));
      final ja = await AppLocalizations.delegate.load(const Locale('ja'));

      expect(zh.aiGuideModalTitle, isNot(contains('3.0.1')));
      expect(en.aiGuideModalTitle, isNot(contains('3.0.1')));
      expect(ja.aiGuideModalTitle, isNot(contains('3.0.1')));
      expect(zh.galleryActionGradeShort, '处理');
      expect(en.galleryActionGradeShort, 'Process');
      expect(ja.galleryActionGradeShort, '現像');
      expect(zh.wmDockRetouch, '精修消除');
    });

    testWidgets('AI 设置页内打开教程点击立即配置不会套娃推入第二个 AiSettingsPage',
        (tester) async {
      final tmp = Directory.systemTemp.createTempSync('zync_guide_test_');
      const channel = MethodChannel('plugins.flutter.io/path_provider');
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (call) async => tmp.path);
      addTearDown(() {
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(channel, null);
        try {
          if (tmp.existsSync()) tmp.deleteSync(recursive: true);
        } catch (_) {}
      });
      await tester.runAsync(
        () => AiSettingsStore.instance.ensureInitialized(overrideDirectory: tmp),
      );

      var callbackFired = false;
      final observer = _CountingNavObserver();

      await tester.pumpWidget(
        MaterialApp(
          locale: const Locale('zh'),
          supportedLocales: AppLocalizations.supportedLocales,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          theme: ZyncTheme.lightTheme,
          navigatorObservers: [observer],
          home: Builder(
            builder: (context) => Scaffold(
              body: ElevatedButton(
                onPressed: () => showAiApiKeyTutorialModal(
                  context,
                  alreadyInAiSettings: true,
                  onConfigureTap: () => callbackFired = true,
                ),
                child: const Text('open'),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      expect(find.text('AI API Key 配置指南'), findsOneWidget);

      await tester.tap(find.text('立即配置 API Key'));
      await tester.pumpAndSettle();

      expect(callbackFired, isTrue);
      expect(observer.pushedAiSettingsPages, 0);
      expect(find.byType(AiSettingsPage), findsNothing);
    });
  });

  group('JPG + NEF 混选拼图过滤修复', () {
    test('filterLocalCollageItems 保留 JPG/PNG/NEF 混选，仅剔除视频', () {
      ExportedMediaItem item(String name) => ExportedMediaItem(
            file: File(name),
            fileName: name,
            baseName: name.split('.').first,
            size: 1024,
            modifiedTime: DateTime(2026, 11, 29),
          );

      final mixed = [
        item('DSC_0001.JPG'),
        item('DSC_0002.NEF'),
        item('DSC_0003.MOV'),
        item('DSC_0004.PNG'),
      ];
      final filtered = GalleryScreen.filterLocalCollageItems(mixed);
      expect(filtered.map((e) => e.fileName).toList(),
          ['DSC_0001.JPG', 'DSC_0002.NEF', 'DSC_0004.PNG']);

      final jpgPlusNef = [item('A.JPG'), item('B.NEF')];
      expect(GalleryScreen.filterLocalCollageItems(jpgPlusNef).length, 2);
    });
  });

  group('RetouchState / History / 模型镜像目录', () {
    test('RetouchHistory 支持撤销与重做且不触发冗余状态', () {
      final h = RetouchHistory();
      expect(h.canUndo, isFalse);
      expect(h.current.isActive, isFalse);

      final s1 = h.current.copyWith(skinSmooth: 0.4);
      h.commit(s1);
      h.commit(s1);
      expect(h.current.isActive, isTrue);
      expect(h.canUndo, isTrue);

      final s2 = s1.copyWith(
        eraseOps: const [
          EraseStrokeOp(
            id: 'e1',
            engine: EraseEngine.aiLama,
            points: [0.1, 0.2, 0.3, 0.4, 0.25, 0.35],
            brushRadiusNorm: 0.04,
            isLasso: true,
          ),
        ],
      );
      h.commit(s2);
      expect(h.current.eraseOps.length, 1);
      expect(h.current.eraseOps.first.isLasso, isTrue);

      expect(h.undo(), s1);
      expect(h.canRedo, isTrue);
      expect(h.redo(), s2);

      final roundTrip = RetouchState.fromMap(s2.toMap());
      expect(roundTrip, s2);
      expect(roundTrip.eraseOps.first.isLasso, isTrue);
    });

    test('14 项人像精修参数与 5 套预设可正常应用并判定 isPortraitActive', () {
      const base = RetouchState();
      expect(base.isPortraitActive, isFalse);

      expect(
        base
            .applyPortraitPreset(RetouchPortraitPreset.naturalTexture)
            .applyPortraitPreset(RetouchPortraitPreset.reset)
            .isPortraitActive,
        isFalse,
      );

      for (final preset in RetouchPortraitPreset.values
          .where((p) => p != RetouchPortraitPreset.reset)) {
        final applied = base.applyPortraitPreset(preset);
        expect(applied.isPortraitActive, isTrue);
        expect(applied.isActive, isTrue);
      }

      final sculpted = base.copyWith(
        shineReduction: 0.35,
        nasolabial: 0.4,
        eyeBrighten: 0.3,
        lipEnhance: 0.25,
        eyeEnlarge: 0.2,
        noseSlim: 0.18,
      );
      expect(sculpted.isPortraitActive, isTrue);
      expect(RetouchState.fromMap(sculpted.toMap()), sculpted);
    });

    test('模型多镜像顺序：MODNet/BiRefNet FP16 为国内 ModelScope 优先且速率格式化正确',
        () {
      expect(RetouchModelId.birefnetTiny.approxSizeMb, '109.2');
      expect(RetouchModelId.birefnetTiny.repoRelPath, 'onnx/model_fp16.onnx');

      final modnetUrls = RetouchModelCatalog.mirrorUrlsFor(RetouchModelId.modnet);
      expect(modnetUrls.length, 3);
      expect(modnetUrls[0], startsWith('https://www.modelscope.cn/models/'));
      expect(modnetUrls[1], startsWith('https://hf-mirror.com/'));
      expect(modnetUrls[2], startsWith('https://huggingface.co/'));

      final birefUrls =
          RetouchModelCatalog.mirrorUrlsFor(RetouchModelId.birefnetTiny);
      expect(birefUrls[0], startsWith('https://www.modelscope.cn/models/'));

      final lamaUrls =
          RetouchModelCatalog.mirrorUrlsFor(RetouchModelId.lamaFast);
      expect(lamaUrls[0], startsWith('https://hf-mirror.com/'));
      expect(lamaUrls[1], startsWith('https://huggingface.co/'));

      const fastEv = RetouchDownloadEvent(
        modelId: 'modnet',
        status: 'downloading',
        progress: 0.4,
        downloadedBytes: 1024 * 1024 * 10,
        totalBytes: 1024 * 1024 * 25,
        speedBytesPerSec: 12 * 1024 * 1024,
      );
      expect(fastEv.isActive, isTrue);
      expect(fastEv.speedLabel, '12.0 MB/s');

      const slowEv = RetouchDownloadEvent(
        modelId: 'modnet',
        status: 'connecting',
        progress: 0.0,
        downloadedBytes: 0,
        totalBytes: 0,
        speedBytesPerSec: 512 * 1024,
      );
      expect(slowEv.isActive, isTrue);
      expect(slowEv.speedLabel, '512 KB/s');
    });

    test('开源致谢包含 3.2.0 端侧精修依赖', () {
      final names = openSourceCredits.map((c) => c.name).toSet();
      expect(names, containsAll(<String>[
        'ONNX Runtime',
        'Google ML Kit Face Mesh',
        'LaMa (Large Mask Inpainting)',
        'MODNet',
        'BiRefNet',
        'ImageToolbox',
      ]));
    });
  });

  group('工作台横向可滑动 6 栏结构', () {
    testWidgets('6 栏按 画框版式 / 预设调节 / 胶片模拟 / 精修消除 / 降噪 / 裁切几何 顺序可点',
        (tester) async {
      final dir = Directory.systemTemp.createTempSync('zync_retouch_tabs_');
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(
        const MethodChannel('plugins.flutter.io/path_provider'),
        (call) async => dir.path,
      );
      addTearDown(() {
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(
          const MethodChannel('plugins.flutter.io/path_provider'),
          null,
        );
        try {
          if (dir.existsSync()) dir.deleteSync(recursive: true);
        } catch (_) {}
      });

      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(
        MaterialApp(
          theme: ZyncTheme.lightTheme,
          locale: const Locale('zh'),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: WatermarkScreen(initialImageBytes: _sampleJpg()),
        ),
      );
      for (var i = 0; i < 30; i++) {
        await tester.pump(const Duration(milliseconds: 30));
        await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 10)));
      }

      final tabBar = tester.widget<TabBar>(find.byType(TabBar));
      expect(tabBar.isScrollable, isTrue);
      expect(tabBar.tabs.length, 6);

      // 确认外层 TabBarView 已禁用横向整页滑动，避免与内部滑杆/选项冲突
      final tabBarView = tester.widget<TabBarView>(find.byType(TabBarView));
      expect(tabBarView.physics, isA<NeverScrollableScrollPhysics>());

      const expected = ['画框版式', '预设调节', '胶片模拟', '精修消除', '降噪', '裁切几何'];
      var prevX = double.negativeInfinity;
      for (final label in expected) {
        final f = find.descendant(
          of: find.byType(TabBar),
          matching: find.text(label),
        );
        expect(f, findsOneWidget);
        final cx = tester.getCenter(f).dx;
        expect(cx, greaterThan(prevX));
        prevX = cx;
      }

      final retouchTab = find.descendant(
        of: find.byType(TabBar),
        matching: find.text('精修消除'),
      );
      await tester.ensureVisible(retouchTab);
      await tester.tap(retouchTab);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));
      expect(tester.takeException(), isNull);
      expect(find.text('人像精修'), findsOneWidget);
      expect(find.text('魔法消除'), findsOneWidget);
      expect(find.text('手推液化'), findsOneWidget);
      expect(find.text('抠图虚化'), findsOneWidget);

      // 人像精修：3 大分类 + 预设均不溢出
      expect(find.text('美肤匀净'), findsOneWidget);
      expect(find.text('五官精雕'), findsOneWidget);
      expect(find.text('骨相美型'), findsOneWidget);
      expect(find.text('原生质感'), findsOneWidget);

      // 魔法消除：画笔 / 套索均可见
      await tester.tap(find.text('魔法消除'));
      await tester.pumpAndSettle();
      expect(find.text('画笔涂抹'), findsOneWidget);
      expect(find.text('套索圈选'), findsOneWidget);
      expect(tester.takeException(), isNull);

      // 抠图虚化：MODNet 与 BiRefNet 卡片同屏展示且无裁剪溢出
      await tester.tap(find.text('抠图虚化'));
      await tester.pumpAndSettle();
      expect(find.text('MODNet 人像'), findsOneWidget);
      expect(find.text('BiRefNet 高精'), findsOneWidget);
      expect(tester.takeException(), isNull);

      await tester.pumpWidget(const SizedBox());
      await tester.pump();
    });
  });
}

class _CountingNavObserver extends NavigatorObserver {
  int pushedAiSettingsPages = 0;

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) {
    if (route.settings.name == AiSettingsPage.routeName) {
      pushedAiSettingsPages++;
    }
    super.didPush(route, previousRoute);
  }
}
