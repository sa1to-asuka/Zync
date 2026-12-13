import 'dart:typed_data';
import 'dart:io';
import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:zync/engine/editor/photo_edit_engine.dart';
import 'package:zync/engine/editor/photo_edit_controller.dart';
import 'package:zync/l10n/l10n.dart';
import 'package:zync/ui/design/theme.dart';
import 'package:zync/ui/screens/watermark_screen.dart';
import 'package:zync/ui/widgets/denoise_compare_view.dart';

Uint8List noiseImage(int width, int height) {
  final image = img.Image(width: width, height: height);
  for (var y = 0; y < height; y++) {
    for (var x = 0; x < width; x++) {
      final v = (x + y).isEven ? 108 : 148;
      image.setPixelRgb(x, y, v, v, v);
    }
  }
  return Uint8List.fromList(img.encodePng(image));
}

Future<void> advance(WidgetTester tester) async {
  for (var i = 0; i < 35; i++) {
    await tester.pump(const Duration(milliseconds: 40));
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 10)));
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const modelChannel = MethodChannel('com.zync.app/denoise');
  const modelEvents = MethodChannel('com.zync.app/denoise_events');
  late Directory temp;
  var modelCalls = 0;
  setUp(() {
    modelCalls = 0;
    temp = Directory.systemTemp.createTempSync('zync_model_test_');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(modelEvents, (_) async => null);
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(modelChannel, (call) async {
      if (call.method != 'runFull') return null;
      modelCalls++;
      final args = Map<String, dynamic>.from(call.arguments as Map);
      final source = args['width'] == null ? img.decodeImage(args['bytes'] as Uint8List)!
          : img.Image.fromBytes(width: args['width'] as int, height: args['height'] as int,
              bytes: (args['bytes'] as Uint8List).buffer, numChannels: 4);
      final clean = img.Image(width: source.width, height: source.height, numChannels: 4);
      for (final p in clean) { p.setRgba(128, 128, 128, 255); }
      final file = File('${temp.path}/clean_$modelCalls.rgba');
      file.writeAsBytesSync(clean.getBytes(order: img.ChannelOrder.rgba));
      return {'outputPath': file.path, 'width': clean.width, 'height': clean.height,
        'modelId': 'scunet-color-real-psnr', 'isFallback': false};
    });
  });
  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(modelChannel, null);
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(modelEvents, null);
    if (temp.existsSync()) temp.deleteSync(recursive: true);
  });
  for (final language in ['zh', 'en', 'ja']) {
    testWidgets('watermark denoise tab is between retouch and geometry ($language)', (tester) async {
      tester.view.physicalSize = const Size(420, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      addTearDown(() => L10n.syncWithLocale(const Locale('zh')));
      L10n.syncWithLocale(Locale(language));
      final l10n = L10n.current;
      await tester.pumpWidget(MaterialApp(
        theme: ZyncTheme.lightTheme,
        home: WatermarkScreen(initialImageBytes: noiseImage(48, 64)),
      ));
      await advance(tester);
      final tabs = tester.widgetList<Tab>(find.descendant(of: find.byType(TabBar), matching: find.byType(Tab))).toList();
      expect(tabs.map((t) => t.text).toList(), [
        l10n.wmDockTemplate, l10n.wmDockPresetGrade, l10n.wmDockSpektrafilm,
        l10n.wmDockRetouch, l10n.editorToolDenoise, l10n.wmDockGeometry,
      ]);
      final tab = find.byKey(const ValueKey('watermark-denoise-tab'));
      await tester.ensureVisible(tab);
      await tester.tap(tab);
      await advance(tester);
      await tester.tap(find.byKey(const ValueKey('watermark-denoise-apply')));
      await advance(tester);
      expect(find.byKey(const ValueKey('watermark-denoise-strength')), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('denoise-view-original')));
      await advance(tester);
      await tester.tapAt(tester.getCenter(find.byKey(const ValueKey('denoise-compare-canvas'))));
      await advance(tester);
      expect(find.text(l10n.denoiseBefore), findsOneWidget);
      expect(find.text(l10n.denoiseAfter), findsOneWidget);
      expect(find.text(l10n.denoiseBackOriginal), findsOneWidget);
      await tester.drag(find.byKey(const ValueKey('denoise-compare-canvas')), const Offset(20, 10));
      await advance(tester);
      expect(modelCalls, 1, reason: 'Comparison and pan reuse the original-resolution model result');
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    });
  }

  for (final scenario in [
    (size: const Size(390, 844), language: 'zh'),
    (size: const Size(800, 1100), language: 'en'),
    (size: const Size(1280, 800), language: 'ja'),
  ]) {
    testWidgets('pending model gates comparison and controls ${scenario.size} ${scenario.language}', (tester) async {
      tester.view.physicalSize = scenario.size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      L10n.syncWithLocale(Locale(scenario.language));
      addTearDown(() => L10n.syncWithLocale(const Locale('zh')));
      final response = Completer<Map<String, Object>>();
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(modelChannel, (call) async => call.method == 'runFull' ? response.future : null);
      await tester.pumpWidget(MaterialApp(theme: ZyncTheme.lightTheme,
          home: WatermarkScreen(initialImageBytes: noiseImage(48, 64))));
      await advance(tester);
      final tab = find.byKey(const ValueKey('watermark-denoise-tab'));
      await tester.ensureVisible(tab); await tester.tap(tab); await advance(tester);
      await tester.tap(find.byKey(const ValueKey('watermark-denoise-apply')));
      await advance(tester);
      final originalButton = tester.widget<FilledButton>(find.byKey(const ValueKey('denoise-view-original')));
      expect(originalButton.onPressed, isNull);
      expect(find.byKey(const ValueKey('watermark-denoise-strength')), findsNothing);
      expect(find.byKey(const ValueKey('denoise-cached-comparison')), findsNothing);
      expect(find.textContaining('not ready'), findsNothing);
      expect(find.textContaining('Bad state'), findsNothing);
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.handlePlatformMessage(
        'com.zync.app/denoise_events',
        const StandardMethodCodec().encodeSuccessEnvelope({'stage': 'cooling', 'progress': .25}),
        (_) {},
      );
      await tester.pump();
      expect(find.text(L10n.current.denoiseCooling), findsWidgets);
      expect(find.byKey(const ValueKey('watermark-denoise-strength')), findsNothing);
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.handlePlatformMessage(
        'com.zync.app/denoise_events',
        const StandardMethodCodec().encodeSuccessEnvelope({'stage': 'inference', 'progress': .26}),
        (_) {},
      );
      await tester.pump();
      expect(find.text(L10n.current.denoiseCooling), findsNothing);
      // Offstage geometry history buttons may still exist; denoise has none.
      expect(find.byTooltip(L10n.current.commonUndo), findsNothing);
      expect(find.byTooltip(L10n.current.commonRedo), findsNothing);
      final clean = img.Image(width: 48, height: 64, numChannels: 4);
      for (final p in clean) { p.setRgba(128,128,128,255); }
      final file = File('${temp.path}/delayed.rgba')..writeAsBytesSync(clean.getBytes(order: img.ChannelOrder.rgba));
      response.complete({'outputPath':file.path,'width':48,'height':64});
      await advance(tester);
      expect(tester.widget<FilledButton>(find.byKey(const ValueKey('denoise-view-original'))).onPressed, isNotNull);
      expect(find.byKey(const ValueKey('watermark-denoise-strength')), findsOneWidget);
      final strength = tester.widget<Slider>(find.byKey(const ValueKey('watermark-denoise-strength')));
      strength.onChanged!(55);
      await tester.pump();
      expect(find.byKey(const ValueKey('watermark-denoise-strength')), findsOneWidget,
          reason: 'The slider remains mounted while its preview refreshes');
      await advance(tester);
      await tester.tap(find.byKey(const ValueKey('denoise-view-original'))); await advance(tester);
      await tester.tapAt(tester.getCenter(find.byKey(const ValueKey('denoise-compare-canvas')))); await advance(tester);
      expect(find.byKey(const ValueKey('denoise-cached-comparison')), findsOneWidget);
      final rect = tester.getSize(find.byKey(const ValueKey('denoise-compare-canvas')));
      expect(rect.width, closeTo(rect.height, .1));
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    });
  }

  testWidgets('drag repaints cached identical coordinates without preparing images again', (tester) async {
    tester.view.physicalSize = const Size(600, 700); tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final controller = PhotoEditController(); addTearDown(controller.dispose);
    await tester.runAsync(() => controller.load(noiseImage(800, 800)));
    var prepares = 0;
    await tester.pumpWidget(MaterialApp(theme: ZyncTheme.lightTheme, home: Scaffold(body: DenoiseCompareView(
      controller: controller, prepareSource: () async {}, prepareComparison: () async { prepares++; },
    ))));
    await tester.tap(find.byKey(const ValueKey('denoise-view-original'))); await advance(tester);
    await tester.tapAt(tester.getCenter(find.byKey(const ValueKey('denoise-compare-canvas')))); await advance(tester);
    final painterFinder = find.byKey(const ValueKey('denoise-cached-comparison'));
    final first = tester.widget<CustomPaint>(painterFinder).painter! as DenoiseRegionPainter;
    final gesture = await tester.startGesture(tester.getCenter(painterFinder));
    await gesture.moveBy(const Offset(25,20)); await tester.pump();
    final next = tester.widget<CustomPaint>(painterFinder).painter! as DenoiseRegionPainter;
    expect(next.center, isNot(first.center), reason: 'Updates on the drag frame without debounce/worker roundtrip');
    expect(identical(next.before,first.before), isTrue);
    expect(identical(next.after,first.after), isTrue);
    expect(prepares,1);
    await gesture.up(); await tester.pumpWidget(const SizedBox.shrink());
  });

  test('full-resolution source replacement is denoised and cropped before export', () async {
    final worker = PhotoEditWorker();
    addTearDown(worker.dispose);
    final full = noiseImage(80, 60);
    await worker.open(full);
    final cleanPixels = img.Image(width: 80, height: 60, numChannels: 4);
    for (final p in cleanPixels) { p.setRgba(128, 128, 128, 255); }
    final cleanFile = File('${temp.path}/worker.rgba')..writeAsBytesSync(cleanPixels.getBytes(order: img.ChannelOrder.rgba));
    await worker.installDenoised(cleanFile.path, 80, 60);
    final plain = await worker.render(const PhotoEditTransform(), preview: false);
    final processed = await worker.render(const PhotoEditTransform(
      denoiseStrength: 80,
      crop: CropRect(left: .25, right: .75),
    ), preview: false);
    final clean = img.decodePng(processed['bytes'] as Uint8List)!;
    final original = img.decodePng(plain['bytes'] as Uint8List)!;
    expect(clean.width, 40);
    expect(clean.height, 60);
    expect((clean.getPixel(10, 10).r - clean.getPixel(11, 10).r).abs(),
        lessThan((original.getPixel(10, 10).r - original.getPixel(11, 10).r).abs()));
  });

  test('model output is reused for strength changes and raw pixel export', () async {
    final controller = PhotoEditController();
    addTearDown(controller.dispose);
    await controller.load(noiseImage(80, 60));
    controller.setDenoiseEnabled(true);
    await controller.runModel();
    expect(controller.modelReady, isTrue);
    controller.setDenoiseStrength(40);
    final result = img.decodePng(await controller.renderFull())!;
    expect(result.width, 80);
    expect(result.height, 60);
    await controller.runModel();
    expect(modelCalls, 1);
    final region = await controller.compareRegion(1, 0, edge: 20);
    final left = img.decodePng(region['before'] as Uint8List)!;
    final right = img.decodePng(region['after'] as Uint8List)!;
    expect(left.width, right.width);
    expect(left.height, right.height);
    expect(left.width, 10);
    expect(region['centerX'], lessThan(1));
    expect(region['centerY'], greaterThan(0));
  });

  test('missing model fails rather than substituting a blur', () async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(modelChannel, (_) async => throw PlatformException(code: 'MODEL_MISSING'));
    final controller = PhotoEditController();
    addTearDown(controller.dispose);
    await controller.load(noiseImage(40, 30));
    controller.setDenoiseEnabled(true);
    await controller.runModel();
    expect(controller.modelReady, isFalse);
    expect(controller.renderError, contains('MODEL_MISSING'));
    await expectLater(controller.renderFull(), throwsStateError);
  });

  test('full RAW pixel source keeps dimensions and comparison effects can be reset', () async {
    final controller = PhotoEditController();
    addTearDown(controller.dispose);
    final pixels = img.decodeImage(noiseImage(80, 60))!.convert(numChannels: 4);
    await controller.load(Uint8List.fromList(pixels.getBytes(order: img.ChannelOrder.rgba)),
        pixelWidth: 80, pixelHeight: 60);
    controller.setDenoiseEnabled(true);
    await controller.runModel();
    expect(controller.modelReady, isTrue);
    await controller.prepareComparison((source) async {
      final frame = img.decodeImage(source)!;
      for (final p in frame) { p.setRgba(20, 20, 20, 255); }
      return Uint8List.fromList(img.encodePng(frame));
    });
    var region = await controller.compareRegion(.5, .5, edge: 20);
    expect(img.decodePng(region['before'] as Uint8List)!.getPixel(0, 0).r, 20);
    expect(img.decodePng(region['after'] as Uint8List)!.getPixel(0, 0).r, 20);
    await controller.clearComparison();
    region = await controller.compareRegion(.5, .5, edge: 20);
    expect(img.decodePng(region['after'] as Uint8List)!.getPixel(0, 0).r, 128);
    final full = img.decodePng(await controller.renderFull())!;
    expect([full.width, full.height], [80, 60]);
    expect(modelCalls, 1);
  });

  test('cancel discards late native model output', () async {
    final response = Completer<Map<String, Object>>();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(modelChannel, (call) async => call.method == 'runFull' ? response.future : null);
    final controller = PhotoEditController();
    addTearDown(controller.dispose);
    await controller.load(noiseImage(40, 30));
    controller.setDenoiseEnabled(true);
    final job = controller.runModel();
    await Future<void>.delayed(Duration.zero);
    await controller.cancelModel();
    final file = File('${temp.path}/late.rgba')..writeAsBytesSync(Uint8List(40 * 30 * 4));
    response.complete({'outputPath': file.path, 'width': 40, 'height': 30});
    await job;
    expect(controller.modelReady, isFalse);
    expect(controller.denoiseEnabled, isFalse);
    expect(file.existsSync(), isFalse);
  });
}
