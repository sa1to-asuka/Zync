import 'package:animations/animations.dart';
import 'package:flutter/material.dart';

import '../../core/settings/app_settings.dart';
import '../../core/settings/settings_scope.dart';
import '../../engine/ai/ai_provider_config.dart';
import '../../l10n/l10n.dart';
import '../design/design.dart';
import '../screens/settings_screen.dart';
import '../widgets/ai_api_key_guide.dart';

/// 首次启动 5 步欢迎引导：
/// ① 选择语言（点击即时切换全界面语言）
/// ② 选择暗房外观（跟随系统 / 浅色 / 深色，实时预览）
/// ③ 选择设备布局（跟随系统 / 手机 / 平板）
/// ④ 直连尼康相机工作流简介（Wi-Fi / USB / 暗房工坊）
/// ⑤ AI API Key 配置
class OnboardingFlow extends StatefulWidget {
  final VoidCallback? onCompleted;

  const OnboardingFlow({super.key, this.onCompleted});

  @override
  State<OnboardingFlow> createState() => _OnboardingFlowState();
}

class _OnboardingFlowState extends State<OnboardingFlow> {
  static const int _totalSteps = 5;
  int _step = 0;
  bool _reverse = false;

  @override
  void initState() {
    super.initState();
    AiSettingsStore.instance.ensureInitialized();
  }

  void _goToStep(int target) {
    if (target < 0 || target >= _totalSteps || target == _step) return;
    setState(() {
      _reverse = target < _step;
      _step = target;
    });
  }

  void _complete(AppSettings settings) {
    settings.setAiGuidePromptVersion(AppSettings.currentAiGuideVersion);
    settings.setOnboardingCompleted(true);
    settings.applyDeviceOrientation();
    if (widget.onCompleted != null) {
      widget.onCompleted!();
    }
  }

  @override
  Widget build(BuildContext context) {
    final settings = SettingsScope.of(context);
    final zc = context.zc;

    final l10n = context.l10n;
    final isTwoPane = ZBreakpoint.ofWidth(MediaQuery.sizeOf(context).width)
        .isTwoPane;
    final motionDuration = ZMotion.of(context, ZMotion.medium);

    final stepOptions = switch (_step) {
      0 => _LanguageStep(settings: settings),
      1 => _AppearanceStep(settings: settings),
      2 => _DeviceLayoutStep(settings: settings),
      3 => const _WorkflowStep(),
      _ => const _AiApiKeyStep(),
    };
    final header = _StepHeaderPanel(step: _step);
    const scrollPhysics = ClampingScrollPhysics();
    final stepContent = PageTransitionSwitcher(
      duration: motionDuration,
      reverse: _reverse,
      layoutBuilder: (children) => Stack(
        fit: StackFit.expand,
        children: [
          for (var i = 0; i < children.length; i++)
            IgnorePointer(
              key: children[i].key,
              ignoring: i != children.length - 1,
              child: ExcludeSemantics(
                excluding: i != children.length - 1,
                child: children[i],
              ),
            ),
        ],
      ),
      transitionBuilder: (child, primaryAnimation, secondaryAnimation) {
        if (motionDuration == Duration.zero) return child;
        return SharedAxisTransition(
          animation: primaryAnimation,
          secondaryAnimation: secondaryAnimation,
          transitionType: SharedAxisTransitionType.horizontal,
          fillColor: ZSwatch.transparent,
          child: child,
        );
      },
      child: KeyedSubtree(
        key: ValueKey<int>(_step),
        child: isTwoPane
            ? Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Expanded(
                    flex: 5,
                    child: SingleChildScrollView(
                      primary: false,
                      physics: scrollPhysics,
                      child: header,
                    ),
                  ),
                  const SizedBox(width: ZSpace.xxl),
                  Expanded(
                    flex: 6,
                    child: SingleChildScrollView(
                      primary: false,
                      physics: scrollPhysics,
                      child: stepOptions,
                    ),
                  ),
                ],
              )
            : SingleChildScrollView(
                primary: false,
                physics: scrollPhysics,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    header,
                    const SizedBox(height: ZSpace.xl),
                    stepOptions,
                  ],
                ),
              ),
      ),
    );

    return Scaffold(
      backgroundColor: zc.bg,
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: BoxConstraints(maxWidth: isTwoPane ? 920 : 560),
            child: Padding(
              padding: EdgeInsets.symmetric(
                horizontal: isTwoPane ? ZSpace.xxl : ZSpace.xl,
                vertical: ZSpace.lg,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // 顶栏：品牌徽标 + 步骤计数 + 跳过按钮
                  Row(
                    children: [
                      Image.asset(
                        'assets/icons/zync_logo.png',
                        width: 40,
                        height: 40,
                      ),
                      const SizedBox(width: 8),
                      ZWordmark(width: 65, color: zc.textPrimary),
                      const SizedBox(width: 12),
                      ZTag(text: l10n.onboardingStepOf(_step + 1, _totalSteps)),
                      const Spacer(),
                      if (_step < _totalSteps - 1)
                        ZButton(
                          key: const ValueKey<String>('onboarding_skip_btn'),
                          label: l10n.onboardingSkip,
                          variant: ZButtonVariant.ghost,
                          size: ZButtonSize.sm,
                          onTap: () => _complete(settings),
                        ),
                    ],
                  ),
                  const SizedBox(height: ZSpace.lg),
                  Expanded(child: ClipRect(child: stepContent)),
                  const SizedBox(height: ZSpace.md),
                  // 底栏：步骤胶囊指示器 + 上一步 / 下一步
                  ZGlassDock(
                    padding: const EdgeInsets.all(6),
                    child: Row(
                      children: [
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            for (var i = 0; i < _totalSteps; i++)
                              AnimatedContainer(
                                duration: ZMotion.of(context, ZMotion.short),
                                curve: ZMotion.emphasized,
                                margin: const EdgeInsets.only(right: 6),
                                width: i == _step ? 24 : 8,
                                height: 8,
                                decoration: BoxDecoration(
                                  color: i == _step
                                      ? zc.accent
                                      : zc.surfaceHighest,
                                  borderRadius: ZRadius.brPill,
                                ),
                              ),
                          ],
                        ),
                        const Spacer(),
                        if (_step > 0) ...[
                          ZButton(
                            key: const ValueKey<String>('onboarding_back_btn'),
                            label: l10n.onboardingBack,
                            variant: ZButtonVariant.outlined,
                            onTap: () => _goToStep(_step - 1),
                          ),
                          const SizedBox(width: ZSpace.sm),
                        ],
                        ZButton(
                          key: const ValueKey<String>('onboarding_next_btn'),
                          variant: ZButtonVariant.glassProminent,
                          size: ZButtonSize.sm,
                          label: _step < _totalSteps - 1
                              ? l10n.onboardingNext
                              : l10n.onboardingStart,
                          icon: _step < _totalSteps - 1
                              ? null
                              : Icons.check_rounded,
                          trailingIcon: _step < _totalSteps - 1
                              ? Icons.arrow_forward_rounded
                              : null,
                          onTap: () {
                            if (_step < _totalSteps - 1) {
                              _goToStep(_step + 1);
                            } else {
                              _complete(settings);
                            }
                          },
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _StepHeaderPanel extends StatelessWidget {
  final int step;

  const _StepHeaderPanel({required this.step});

  @override
  Widget build(BuildContext context) {
    final zc = context.zc;
    final zt = context.zt;
    final l10n = context.l10n;

    final (IconData icon, String title, String subtitle) = switch (step) {
      0 => (
        Icons.translate_rounded,
        l10n.onboardingLangTitle,
        l10n.onboardingLangSubtitle,
      ),
      1 => (
        Icons.contrast_rounded,
        l10n.onboardingThemeTitle,
        l10n.onboardingThemeSubtitle,
      ),
      2 => (
        Icons.devices_rounded,
        l10n.deviceLayoutTitle,
        l10n.deviceLayoutOnboardingSub,
      ),
      3 => (
        Icons.settings_input_antenna_rounded,
        l10n.onboardingConnTitle,
        l10n.onboardingConnSubtitle,
      ),
      _ => (
        Icons.vpn_key_outlined,
        l10n.onboardingAiTitle,
        l10n.onboardingAiSubtitle,
      ),
    };

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 52,
          height: 52,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: zc.accentContainer,
            borderRadius: ZRadius.brLg,
            border: Border.all(color: zc.accent.withAlpha(90), width: 0.8),
          ),
          child: Icon(icon, size: 24, color: zc.accent),
        ),
        const SizedBox(height: ZSpace.lg),
        Text(title, style: zt.display),
        const SizedBox(height: ZSpace.sm),
        Text(subtitle, style: zt.bodySmall),
      ],
    );
  }
}

class _LanguageStep extends StatelessWidget {
  final AppSettings settings;

  const _LanguageStep({required this.settings});

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final options = <(AppLanguage, String, String, String)>[
      (AppLanguage.zh, '简体中文', l10n.langZhSub, 'ZH'),
      (AppLanguage.en, 'English', l10n.langEnSub, 'EN'),
      (AppLanguage.ja, '日本語', l10n.langJaSub, 'JA'),
      (AppLanguage.system, l10n.langSystem, l10n.langSystemDesc, 'AUTO'),
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final (lang, title, sub, badge) in options) ...[
          _OptionCard(
            key: ValueKey<String>('onboarding_lang_${lang.name}'),
            title: title,
            subtitle: sub,
            badgeText: badge,
            selected: settings.language == lang,
            onTap: () => settings.setLanguage(lang),
          ),
          const SizedBox(height: ZSpace.sm),
        ],
      ],
    );
  }
}

class _AppearanceStep extends StatelessWidget {
  final AppSettings settings;

  const _AppearanceStep({required this.settings});

  @override
  Widget build(BuildContext context) {
    final zc = context.zc;
    final zt = context.zt;
    final l10n = context.l10n;

    final modes = <(AppThemeMode, IconData, String, String)>[
      (
        AppThemeMode.system,
        Icons.brightness_auto_rounded,
        l10n.themeSystem,
        l10n.themeSystemSub,
      ),
      (
        AppThemeMode.dark,
        Icons.dark_mode_outlined,
        l10n.themeDark,
        l10n.themeDarkSub,
      ),
      (
        AppThemeMode.light,
        Icons.light_mode_outlined,
        l10n.themeLight,
        l10n.themeLightSub,
      ),
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // 实时暗房预览卡片
        ZCard(
          elevated: true,
          padding: const EdgeInsets.all(ZSpace.lg),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(Icons.camera_outlined, size: 18, color: zc.accent),
                  const SizedBox(width: ZSpace.sm),
                  Expanded(
                    child: Text(
                      l10n.onboardingThemePreviewTitle,
                      style: zt.label,
                    ),
                  ),
                  const ZTag(text: 'NEF 16-BIT'),
                ],
              ),
              const SizedBox(height: ZSpace.md),
              Container(
                height: 64,
                padding: const EdgeInsets.symmetric(horizontal: ZSpace.md),
                decoration: BoxDecoration(
                  color: zc.canvas,
                  borderRadius: ZRadius.brMd,
                  border: Border.all(color: zc.outline, width: 0.8),
                ),
                child: Row(
                  children: [
                    Icon(Icons.landscape_outlined, size: 28, color: zc.accent),
                    const SizedBox(width: ZSpace.md),
                    Expanded(
                      child: Text(
                        l10n.onboardingThemePreviewSub,
                        style: zt.numericSmall.copyWith(color: zc.textPrimary),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: ZSpace.md),
        for (final (mode, icon, title, sub) in modes) ...[
          _OptionCard(
            key: ValueKey<String>('onboarding_theme_${mode.name}'),
            icon: icon,
            title: title,
            subtitle: sub,
            selected: settings.themeMode == mode,
            onTap: () => settings.setThemeMode(mode),
          ),
          const SizedBox(height: ZSpace.sm),
        ],
      ],
    );
  }
}

class _DeviceLayoutStep extends StatelessWidget {
  final AppSettings settings;

  const _DeviceLayoutStep({required this.settings});

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final options = <(DeviceLayoutMode, IconData, String, String)>[
      (
        DeviceLayoutMode.system,
        Icons.devices_rounded,
        l10n.deviceLayoutSystem,
        l10n.deviceLayoutSystemSub,
      ),
      (
        DeviceLayoutMode.phone,
        Icons.phone_iphone_rounded,
        l10n.deviceLayoutPhone,
        l10n.deviceLayoutPhoneSub,
      ),
      (
        DeviceLayoutMode.tablet,
        Icons.tablet_mac_rounded,
        l10n.deviceLayoutTablet,
        l10n.deviceLayoutTabletSub,
      ),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final (mode, icon, title, subtitle) in options) ...[
          _OptionCard(
            key: ValueKey<String>('onboarding_device_layout_${mode.name}'),
            title: title,
            subtitle: subtitle,
            icon: icon,
            selected: settings.deviceLayoutMode == mode,
            onTap: () =>
                settings.setDeviceLayoutMode(mode, applyOrientation: false),
          ),
          const SizedBox(height: ZSpace.sm),
        ],
      ],
    );
  }
}

class _WorkflowStep extends StatelessWidget {
  const _WorkflowStep();

  @override
  Widget build(BuildContext context) {
    final zc = context.zc;
    final zt = context.zt;
    final l10n = context.l10n;

    final cards = <(IconData, String, String, String)>[
      (
        Icons.wifi_tethering_rounded,
        l10n.onboardingConnWifiTitle,
        l10n.onboardingConnWifiDesc,
        'PTP/IP',
      ),
      (
        Icons.usb_rounded,
        l10n.onboardingConnUsbTitle,
        l10n.onboardingConnUsbDesc,
        'USB OTG',
      ),
      (
        Icons.tune_rounded,
        l10n.onboardingConnStudioTitle,
        l10n.onboardingConnStudioDesc,
        'STUDIO',
      ),
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final (icon, title, desc, tag) in cards) ...[
          ZCard(
            padding: const EdgeInsets.all(ZSpace.lg),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 40,
                  height: 40,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: zc.surfaceHigh,
                    borderRadius: ZRadius.brMd,
                    border: Border.all(color: zc.outline, width: 0.8),
                  ),
                  child: Icon(icon, size: 20, color: zc.accent),
                ),
                const SizedBox(width: ZSpace.md),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(child: Text(title, style: zt.label)),
                          ZTag(text: tag),
                        ],
                      ),
                      const SizedBox(height: ZSpace.xs),
                      Text(desc, style: zt.bodySmall),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: ZSpace.sm),
        ],
      ],
    );
  }
}

class _AiApiKeyStep extends StatelessWidget {
  const _AiApiKeyStep();

  @override
  Widget build(BuildContext context) {
    final zc = context.zc;
    final l10n = context.l10n;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const AiApiKeyGuideContent(showHeader: false),
        const SizedBox(height: ZSpace.md),
        ListenableBuilder(
          listenable: AiSettingsStore.instance,
          builder: (ctx, _) {
            final configured = AiSettingsStore.instance.hasConfiguredApiKey;
            if (configured) {
              return Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: ZSpace.md,
                  vertical: ZSpace.sm,
                ),
                decoration: BoxDecoration(
                  color: zc.accentContainer,
                  borderRadius: ZRadius.brMd,
                  border: Border.all(color: zc.accent),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(
                      Icons.check_circle_rounded,
                      size: 18,
                      color: zc.accent,
                    ),
                    const SizedBox(width: ZSpace.xs),
                    Text(
                      l10n.aiGuideConfiguredBadge,
                      style: ctx.zt.label.copyWith(color: zc.accent),
                    ),
                  ],
                ),
              );
            }
            return ZButton(
              key: const ValueKey<String>('onboarding_config_ai_btn'),
              label: l10n.aiGuideConfigureNowBtn,
              icon: Icons.vpn_key_outlined,
              variant: ZButtonVariant.tonal,
              isBlock: true,
              onTap: () => Navigator.of(ctx).push(
                MaterialPageRoute<void>(
                  settings: const RouteSettings(name: AiSettingsPage.routeName),
                  builder: (_) => const AiSettingsPage(),
                ),
              ),
            );
          },
        ),
      ],
    );
  }
}

class _OptionCard extends StatelessWidget {
  final IconData? icon;
  final String title;
  final String subtitle;
  final String? badgeText;
  final bool selected;
  final VoidCallback onTap;

  const _OptionCard({
    super.key,
    this.icon,
    required this.title,
    required this.subtitle,
    this.badgeText,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final zc = context.zc;
    final zt = context.zt;

    return ZCard(
      selected: selected,
      onTap: onTap,
      padding: const EdgeInsets.symmetric(
        horizontal: ZSpace.lg,
        vertical: ZSpace.md,
      ),
      child: Row(
        children: [
          if (icon != null) ...[
            Icon(
              icon,
              size: 22,
              color: selected ? zc.accent : zc.textSecondary,
            ),
            const SizedBox(width: ZSpace.md),
          ] else if (badgeText != null) ...[
            Container(
              width: 42,
              height: 32,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: selected ? zc.accent : zc.surfaceHigh,
                borderRadius: ZRadius.brSm,
              ),
              child: Text(
                badgeText!,
                style: zt.caption.copyWith(
                  color: selected ? zc.onAccent : zc.textSecondary,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            const SizedBox(width: ZSpace.md),
          ],
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: zt.body.copyWith(
                    fontWeight: FontWeight.w600,
                    color: zc.textPrimary,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  subtitle,
                  style: zt.caption.copyWith(color: zc.textSecondary),
                ),
              ],
            ),
          ),
          const SizedBox(width: ZSpace.sm),
          Icon(
            selected
                ? Icons.check_circle_rounded
                : Icons.radio_button_unchecked_rounded,
            size: 20,
            color: selected ? zc.accent : zc.textTertiary,
          ),
        ],
      ),
    );
  }
}
