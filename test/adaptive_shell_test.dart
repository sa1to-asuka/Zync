import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zync/core/settings/app_settings.dart';
import 'package:zync/l10n/l10n.dart';
import 'package:zync/ui/design/design.dart';
import 'package:zync/ui/root_scaffold.dart';
import 'package:zync/ui/screens/settings_screen.dart';

import 'helpers/pump_app.dart';

void main() {
  setUp(() {
    AppSettings.instance.resetForTest();
  });

  testWidgets('360dp 窄屏使用底部悬浮胶囊导航栏', (tester) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await pumpZyncApp(tester, const RootScaffold(), locale: const Locale('en'));

    expect(
      find.byKey(const ValueKey<String>('zync_floating_pill_nav')),
      findsOneWidget,
    );
    expect(find.byType(BottomNavigationBar), findsOneWidget);
    expect(find.byType(NavigationRail), findsNothing);
    expect(find.byTooltip('Connect'), findsOneWidget);
    expect(find.byTooltip('Camera Roll'), findsOneWidget);
    final dock = find.byKey(const ValueKey<String>('zync_floating_pill_nav'));
    final bounds = tester.getRect(dock);
    expect(bounds.center.dx, 180);
    expect(bounds.bottom, 800 - ZSpace.md);
    final page = tester.getRect(find.byType(IndexedStack));
    expect(page.height, 800);
    expect(page.overlaps(bounds), isTrue);
    final bar = tester.widget<BottomNavigationBar>(
      find.byType(BottomNavigationBar),
    );
    expect(bar.showSelectedLabels, isFalse);
    expect(bar.showUnselectedLabels, isFalse);
  });

  testWidgets('平板右侧纵排六个入口，窄分屏恢复手机底栏', (tester) async {
    await pumpZyncApp(
      tester,
      const RootScaffold(),
      locale: const Locale('ja'),
      surfaceSize: const Size(700, 800),
    );

    final right = find.byKey(const ValueKey('zync_right_rail'));
    final nav = find.byType(BottomNavigationBar);
    final rail = tester.widget<NavigationRail>(right);
    final bounds = tester.getRect(right);
    expect(bounds.right, 700);
    expect(bounds.width, 64);
    expect(rail.destinations.length, 6);
    final page = tester.getRect(find.byType(IndexedStack));
    expect(page.right, lessThanOrEqualTo(bounds.left));
    expect(page.top, 0);
    final firstLabel = (rail.destinations.first.label as Text).data!;
    expect(
      tester.getCenter(find.byTooltip('カメラロール').first).dy,
      greaterThan(tester.getCenter(find.byTooltip(firstLabel).first).dy),
    );
    await tester.tap(find.byTooltip('カメラロール').hitTestable().first);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(tester.widget<NavigationRail>(right).selectedIndex, 2);

    tester.view.physicalSize = const Size(390, 800);
    await tester.pump();
    expect(right, findsNothing);
    expect(tester.widget<BottomNavigationBar>(nav).currentIndex, 1);
    expect(tester.widget<BottomNavigationBar>(nav).items.length, 5);

    tester.view.viewInsets = const FakeViewPadding(bottom: 280);
    await tester.pump();
    expect(nav, findsNothing);
    tester.view.resetViewInsets();
    await tester.pump();
    expect(tester.widget<BottomNavigationBar>(nav).currentIndex, 1);
  });

  testWidgets('手机设置滚到底时最后一项可以滚到悬浮栏上方', (tester) async {
    await pumpZyncApp(
      tester,
      const RootScaffold(),
      locale: const Locale('en'),
      surfaceSize: const Size(390, 740),
    );
    tester.view.padding = const FakeViewPadding(bottom: 22);
    await tester.pump();
    await tester.tap(find.byTooltip('Settings').hitTestable());
    await tester.pumpAndSettle();
    final last = find.byKey(const ValueKey('settings_tile_about'));
    final scroll = find.descendant(
      of: find.byType(SettingsScreen),
      matching: find.byType(Scrollable),
    );
    await tester.drag(scroll.first, const Offset(0, -1600));
    await tester.pumpAndSettle();
    final dock = find.byKey(const ValueKey('zync_floating_pill_nav'));
    expect(tester.getRect(dock).bottom, 740 - 22 - ZSpace.md);
    expect(tester.getRect(last).bottom, lessThan(tester.getRect(dock).top));
    expect(last.hitTestable(), findsOneWidget);
  });

  testWidgets('手机进入相册多选时让出主导航，退出后恢复', (tester) async {
    await pumpZyncApp(
      tester,
      const RootScaffold(),
      locale: const Locale('en'),
      surfaceSize: const Size(390, 800),
    );
    await tester.tap(find.byTooltip('Camera Roll').hitTestable());
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    await tester.tap(find.widgetWithIcon(IconButton, Icons.checklist_rounded));
    await tester.pump();
    await tester.pump();
    final dock = find.byKey(const ValueKey('zync_floating_pill_nav'));
    expect(dock, findsNothing);
    await tester.tap(find.widgetWithIcon(IconButton, Icons.check_circle));
    await tester.pump();
    await tester.pump();
    expect(dock, findsOneWidget);
  });

  testWidgets('设置页在宽屏(>=840dp)采用左右双栏并支持切换三语', (tester) async {
    tester.view.physicalSize = const Size(1024, 768);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      AnimatedBuilder(
        animation: AppSettings.instance,
        builder: (context, _) {
          final locale = resolveZyncLocale(
            AppSettings.instance.language,
            const [Locale('zh', 'CN')],
          );
          L10n.syncWithLocale(locale);
          return MaterialApp(
            locale: locale,
            supportedLocales: AppLocalizations.supportedLocales,
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            theme: ZyncTheme.darkTheme,
            home: const SettingsScreen(),
          );
        },
      ),
    );
    await tester.pumpAndSettle();

    // 点击左侧语言设置项
    await tester.tap(
      find.byKey(const ValueKey<String>('settings_tile_language')),
    );
    await tester.pumpAndSettle();

    // 选择 English
    await tester.tap(find.byKey(const ValueKey<String>('settings_lang_en')));
    await tester.pumpAndSettle();
    expect(AppSettings.instance.language, AppLanguage.en);
    expect(find.text('Appearance & Display'), findsOneWidget);

    // 选择 日本語
    await tester.tap(find.byKey(const ValueKey<String>('settings_lang_ja')));
    await tester.pumpAndSettle();
    expect(AppSettings.instance.language, AppLanguage.ja);
    expect(find.text('外観と表示'), findsOneWidget);
  });
}
