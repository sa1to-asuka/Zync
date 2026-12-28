import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zync/core/settings/app_settings.dart';
import 'package:zync/ui/design/brand_splash.dart';
import 'package:zync/ui/design/design.dart';
import 'package:zync/ui/root_scaffold.dart';

import 'helpers/pump_app.dart';

void main() {
  setUp(AppSettings.instance.resetForTest);
  testWidgets(
    'The cold-start reveal mounts the shell once and leaves no route',
    (tester) async {
      const home = BrandSplash(child: Text('ready'));
      await pumpZyncApp(tester, home);
      expect(find.text('ready'), findsNothing);
      for (final t in [400, 900, 1300, 1200, 550]) {
        await tester.pump(Duration(milliseconds: t));
      }
      await tester.pump();
      expect(find.text('ready'), findsOneWidget);
      expect(Navigator.canPop(tester.element(find.text('ready'))), isFalse);
    },
  );
  testWidgets(
    'Reduced motion skips the intro and high contrast removes the lens',
    (tester) async {
      await pumpZyncApp(
        tester,
        const MediaQuery(
          data: MediaQueryData(disableAnimations: true, highContrast: true),
          child: BrandSplash(child: ZGlass(child: Text('ready'))),
        ),
      );
      await tester.pump();
      expect(find.text('ready'), findsOneWidget);
      expect(find.byType(BackdropFilter), findsNothing);
      expect(AppSettings.instance.claimSplashAnimation(DateTime.now()), isTrue);
    },
  );
  testWidgets('A same-day or disabled launch mounts the shell immediately', (
    tester,
  ) async {
    const splash = BrandSplash(child: Text('ready'));
    final settings = AppSettings.instance;
    expect(settings.claimSplashAnimation(DateTime.now()), isTrue);
    await pumpZyncApp(tester, splash);
    expect(find.text('ready'), findsOneWidget);

    await tester.pumpWidget(const SizedBox.shrink());
    settings.setSplashAnimationFrequency(SplashAnimationFrequency.off);
    await pumpZyncApp(tester, splash);
    expect(find.text('ready'), findsOneWidget);
  });
  testWidgets(
    'The reveal paints warm white or dark graphite for the app theme',
    (tester) async {
      AppSettings.instance.setSplashAnimationFrequency(
        SplashAnimationFrequency.everyLaunch,
      );
      for (final brightness in Brightness.values) {
        await pumpZyncApp(
          tester,
          const BrandSplash(child: Text('ready')),
          brightness: brightness,
        );
        await tester.pump();
        await tester.pump(const Duration(seconds: 3));
        final boundary = tester.renderObject<RenderRepaintBoundary>(
          find.descendant(
            of: find.byType(BrandSplash),
            matching: find.byType(RepaintBoundary),
          ),
        );
        final red = await tester.runAsync(() async {
          final image = await boundary.toImage();
          try {
            final bytes = await image.toByteData(
              format: ui.ImageByteFormat.rawRgba,
            );
            return bytes!.getUint8(0);
          } finally {
            image.dispose();
          }
        });
        expect(
          red,
          brightness == Brightness.light ? greaterThan(230) : lessThan(42),
        );
        await tester.pumpWidget(const SizedBox.shrink());
      }
    },
  );
  testWidgets(
    'One glass sampler, live solid fallback and aligned settings rows',
    (tester) async {
      await pumpZyncApp(
        tester,
        Scaffold(
          body: ZGlass(
            child: Column(
              children: [
                const ZTile(title: 'Plain', isLink: true),
                ZTile(
                  title: 'Toggle',
                  trailing: Switch(value: true, onChanged: (_) {}),
                ),
              ],
            ),
          ),
        ),
      );
      expect(find.byType(BackdropFilter), findsOneWidget);
      expect(
        tester.getSize(find.byType(ZTile).first).height,
        tester.getSize(find.byType(ZTile).last).height,
      );
      AppSettings.instance.setLiquidGlassEnabled(false);
      await tester.pump();
      expect(find.byType(BackdropFilter), findsNothing);
      await tester.pump(const Duration(seconds: 1));
    },
  );
  testWidgets('Recipe workspace fits a small phone and a short tablet window', (
    tester,
  ) async {
    await pumpZyncApp(
      tester,
      const RootScaffold(),
      surfaceSize: const Size(320, 568),
      locale: const Locale('en'),
    );
    final nav = tester.widget<BottomNavigationBar>(
      find.byType(BottomNavigationBar),
    );
    await tester.tap(find.byTooltip(nav.items[2].tooltip!).hitTestable());
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(tester.takeException(), isNull);
    expect(find.byType(ZWorkspaceInspector), findsOneWidget);

    tester.view.physicalSize = const Size(720, 390);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    final right = tester.widget<NavigationRail>(find.byType(NavigationRail));
    expect(right.selectedIndex, 3);
    expect(right.destinations.length, 6);
    expect(tester.takeException(), isNull);
  });

  for (final size in const [
    Size(360, 800),
    Size(390, 844),
    Size(700, 800),
    Size(1280, 800),
  ]) {
    for (final lang in ['zh', 'en', 'ja']) {
      testWidgets('Darkroom shell $size $lang in both themes', (tester) async {
        for (final theme in Brightness.values) {
          await pumpZyncApp(
            tester,
            const RootScaffold(),
            surfaceSize: size,
            locale: Locale(lang),
            brightness: theme,
          );
          await tester.pump(const Duration(milliseconds: 400));
          expect(tester.takeException(), isNull);
          expect(find.byType(ZLensDial), findsOneWidget);
          final label = size.width < 600
              ? tester
                    .widget<BottomNavigationBar>(
                      find.byType(BottomNavigationBar),
                    )
                    .items[1]
                    .tooltip!
              : (tester
                            .widget<NavigationRail>(find.byType(NavigationRail))
                            .destinations[2]
                            .label
                        as Text)
                    .data!;
          await tester.tap(find.byTooltip(label).hitTestable().first);
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 400));
          expect(
            tester.widget<IndexedStack>(find.byType(IndexedStack)).index,
            2,
          );
          expect(tester.takeException(), isNull);
          await tester.pumpWidget(const SizedBox.shrink());
        }
      });
    }
  }
}
