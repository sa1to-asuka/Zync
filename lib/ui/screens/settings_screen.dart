import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/constants/open_source_credits.dart';
import '../../core/settings/app_settings.dart';
import '../../core/utils/app_log_file_store.dart';
import '../../core/utils/app_log_manager.dart';
import '../../engine/update/app_update_manager.dart';
import '../../l10n/background_transfer_l10n.dart';
import '../../l10n/l10n.dart';
import '../../protocol/camera_native_bridge.dart';
import '../design/design.dart';
import '../onboarding/onboarding_flow.dart';
import 'settings/ai_settings_section.dart';
import 'usb_diagnostics.dart';
import 'capture/storage_folder_sheet.dart';
import '../widgets/adaptive_layout.dart';

enum _SettingsSectionId {
  appearance,
  language,
  aiEngine,
  camera,
  liveView,
  gallery,
  wireless,
  battery,
  logs,
  about,
}

/// 系统偏好与设置页面：窄屏采用一级分组列表 + 二级详情页，大屏平板自动切换为左右 Master-Detail 分栏。
class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  _SettingsSectionId _selectedSection = _SettingsSectionId.appearance;

  void _showIpEditDialog(BuildContext context) {
    final l10n = context.l10n;
    final zt = context.zt;
    final controller = TextEditingController(
      text: AppSettings.instance.cameraIp,
    );
    showZDialog<void>(
      context: context,
      builder: (ctx) => ZDialog(
        title: l10n.settingsConfigIpTitle,
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(l10n.settingsConfigIpSub, style: zt.bodySmall),
            const SizedBox(height: ZSpace.md),
            TextField(
              controller: controller,
              style: zt.numeric,
              decoration: InputDecoration(
                labelText: l10n.settingsIpAddressField,
              ),
            ),
          ],
        ),
        actions: [
          ZButton(
            label: l10n.commonCancel,
            variant: ZButtonVariant.ghost,
            onTap: () => Navigator.pop(ctx),
          ),
          ZButton(
            label: l10n.commonSave,
            onTap: () {
              final newIp = controller.text.trim();
              if (newIp.isNotEmpty) {
                AppSettings.instance.setCameraIp(newIp);
              }
              Navigator.pop(ctx);
            },
          ),
        ],
      ),
    );
  }

  void _showPortEditDialog(BuildContext context) {
    final l10n = context.l10n;
    final zt = context.zt;
    final controller = TextEditingController(
      text: AppSettings.instance.cameraPort.toString(),
    );
    showZDialog<void>(
      context: context,
      builder: (ctx) => ZDialog(
        title: l10n.settingsConfigPortTitle,
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(l10n.settingsConfigPortSub, style: zt.bodySmall),
            const SizedBox(height: ZSpace.md),
            TextField(
              controller: controller,
              keyboardType: TextInputType.number,
              style: zt.numeric,
              decoration: InputDecoration(labelText: l10n.settingsPortField),
            ),
          ],
        ),
        actions: [
          ZButton(
            label: l10n.commonCancel,
            variant: ZButtonVariant.ghost,
            onTap: () => Navigator.pop(ctx),
          ),
          ZButton(
            label: l10n.commonSave,
            onTap: () {
              final port = int.tryParse(controller.text.trim());
              if (port != null && port > 0) {
                AppSettings.instance.setCameraPort(port);
              }
              Navigator.pop(ctx);
            },
          ),
        ],
      ),
    );
  }

  void _openSection(_SettingsSectionId section, bool isTwoPane) {
    if (isTwoPane) {
      setState(() => _selectedSection = section);
      return;
    }
    Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (ctx) => _SettingsDetailScaffold(
          title: _sectionTitle(ctx, section),
          children: _buildSectionDetailChildren(ctx, section),
        ),
      ),
    );
  }

  void _replayOnboarding(BuildContext context) {
    Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (ctx) =>
            OnboardingFlow(onCompleted: () => Navigator.of(ctx).pop()),
      ),
    );
  }

  String _sectionTitle(BuildContext context, _SettingsSectionId section) {
    final l10n = context.l10n;
    return switch (section) {
      _SettingsSectionId.appearance => l10n.settingsAppearanceTitle,
      _SettingsSectionId.language => l10n.settingsLanguageTitle,
      _SettingsSectionId.aiEngine => l10n.settingsAiEngineTitle,
      _SettingsSectionId.camera => l10n.settingsCameraTitle,
      _SettingsSectionId.liveView => l10n.settingsLiveViewTitle,
      _SettingsSectionId.gallery => l10n.galleryPrefs,
      _SettingsSectionId.wireless => l10n.settingsWirelessTitle,
      _SettingsSectionId.battery => l10n.settingsBatteryTitle,
      _SettingsSectionId.logs => l10n.settingsLogsTitle,
      _SettingsSectionId.about => l10n.settingsAboutTitle,
    };
  }

  List<Widget> _buildSectionDetailChildren(
    BuildContext context,
    _SettingsSectionId section,
  ) {
    return switch (section) {
      _SettingsSectionId.appearance => [const _AppearanceDetailContent()],
      _SettingsSectionId.language => [const _LanguageDetailContent()],
      _SettingsSectionId.aiEngine => [const AiSettingsDetailContent()],
      _SettingsSectionId.camera => [
        _CameraConnectionDetailContent(
          onEditIp: () => _showIpEditDialog(context),
          onEditPort: () => _showPortEditDialog(context),
        ),
      ],
      _SettingsSectionId.liveView => [const _LiveViewDetailContent()],
      _SettingsSectionId.gallery => [const _GalleryPrefs()],
      _SettingsSectionId.wireless => [const _WirelessDetailContent()],
      _SettingsSectionId.battery => [const _PowerProtectionDetailContent()],
      _SettingsSectionId.logs => [const _DiagnosticsDetailContent()],
      _SettingsSectionId.about => [
        _AboutDetailContent(
          onReplayOnboarding: () => _replayOnboarding(context),
        ),
      ],
    };
  }

  Widget _buildMasterList(
    BuildContext context,
    AppSettings settings, {
    required bool isTwoPane,
  }) {
    final l10n = context.l10n;
    final zc = context.zc;

    Color? activeIconColor(_SettingsSectionId id) =>
        isTwoPane && _selectedSection == id ? zc.accent : zc.textSecondary;

    return SingleChildScrollView(
      child: Column(
        children: [
          ZSection(
            title: l10n.settingsGroupPreferences,
            children: [
              ZTile(
                key: const ValueKey<String>('settings_tile_appearance'),
                leadingIcon: ZIcons.grade,
                selected:
                    isTwoPane &&
                    _selectedSection == _SettingsSectionId.appearance,
                leadingColor: activeIconColor(_SettingsSectionId.appearance),
                title: l10n.settingsAppearanceTitle,
                subtitle: l10n.settingsAppearanceSub,
                value: _themeLabel(context, settings.themeMode),
                isLink: true,
                onTap: () =>
                    _openSection(_SettingsSectionId.appearance, isTwoPane),
              ),
              ZTile(
                key: const ValueKey<String>('settings_tile_language'),
                leadingIcon: ZIcons.language,
                selected:
                    isTwoPane &&
                    _selectedSection == _SettingsSectionId.language,
                leadingColor: activeIconColor(_SettingsSectionId.language),
                title: l10n.settingsLanguageTitle,
                subtitle: l10n.settingsLanguageSub,
                value: _languageLabel(context, settings.language),
                isLink: true,
                onTap: () =>
                    _openSection(_SettingsSectionId.language, isTwoPane),
              ),
              ZTile(
                key: const ValueKey<String>('settings_tile_ai_engine'),
                leadingIcon: ZIcons.cpu,
                selected:
                    isTwoPane &&
                    _selectedSection == _SettingsSectionId.aiEngine,
                leadingColor: activeIconColor(_SettingsSectionId.aiEngine),
                title: l10n.settingsAiEngineTitle,
                subtitle: l10n.settingsAiEngineSub,
                isLink: true,
                onTap: () =>
                    _openSection(_SettingsSectionId.aiEngine, isTwoPane),
              ),
              ZTile(
                key: const ValueKey<String>('settings_tile_gallery'),
                leadingIcon: ZIcons.gallery,
                selected:
                    isTwoPane && _selectedSection == _SettingsSectionId.gallery,
                leadingColor: activeIconColor(_SettingsSectionId.gallery),
                title: l10n.galleryPrefs,
                subtitle: l10n.galleryPrefsSub,
                isLink: true,
                onTap: () =>
                    _openSection(_SettingsSectionId.gallery, isTwoPane),
              ),
            ],
          ),
          ZSection(
            title: l10n.settingsGroupCameraTransfer,
            children: [
              ZTile(
                key: const ValueKey<String>('settings_tile_camera'),
                leadingIcon: ZIcons.connect,
                selected:
                    isTwoPane && _selectedSection == _SettingsSectionId.camera,
                leadingColor: activeIconColor(_SettingsSectionId.camera),
                title: l10n.settingsCameraTitle,
                subtitle: l10n.settingsCameraSub,
                value: '${settings.cameraIp}:${settings.cameraPort}',
                isLink: true,
                onTap: () => _openSection(_SettingsSectionId.camera, isTwoPane),
              ),
              ZTile(
                key: const ValueKey<String>('settings_tile_live_view'),
                leadingIcon: ZIcons.video,
                selected:
                    isTwoPane &&
                    _selectedSection == _SettingsSectionId.liveView,
                leadingColor: activeIconColor(_SettingsSectionId.liveView),
                title: l10n.settingsLiveViewTitle,
                subtitle: l10n.settingsLiveViewSub,
                value: l10n.settingsLiveViewFpsValue(settings.liveViewFpsCap),
                isLink: true,
                onTap: () =>
                    _openSection(_SettingsSectionId.liveView, isTwoPane),
              ),
              ZTile(
                key: const ValueKey<String>('settings_tile_wireless'),
                leadingIcon: ZIcons.transfer,
                selected:
                    isTwoPane &&
                    _selectedSection == _SettingsSectionId.wireless,
                leadingColor: activeIconColor(_SettingsSectionId.wireless),
                title: l10n.settingsWirelessTitle,
                subtitle: l10n.settingsWirelessSub,
                value:
                    '${settings.autoKeepAlive ? l10n.settingsKeepAliveOnShort : l10n.settingsKeepAliveOffShort} · RAW ${settings.downloadRaw ? l10n.commonOn : l10n.commonOff}',
                isLink: true,
                onTap: () =>
                    _openSection(_SettingsSectionId.wireless, isTwoPane),
              ),
              ZTile(
                key: const ValueKey<String>('settings_tile_battery'),
                leadingIcon: ZIcons.battery,
                selected:
                    isTwoPane && _selectedSection == _SettingsSectionId.battery,
                leadingColor: activeIconColor(_SettingsSectionId.battery),
                title: l10n.settingsBatteryTitle,
                subtitle: l10n.settingsBatterySub,
                value: settings.powerProtectionEnabled
                    ? l10n.settingsThresholdValue(settings.powerThreshold)
                    : l10n.commonDisabled,
                isLink: true,
                showDivider: false,
                onTap: () =>
                    _openSection(_SettingsSectionId.battery, isTwoPane),
              ),
            ],
          ),
          ZSection(
            title: l10n.settingsGroupSystem,
            children: [
              ZTile(
                key: const ValueKey<String>('settings_tile_logs'),
                leadingIcon: ZIcons.logs,
                selected:
                    isTwoPane && _selectedSection == _SettingsSectionId.logs,
                leadingColor: activeIconColor(_SettingsSectionId.logs),
                title: l10n.settingsLogsTitle,
                subtitle: l10n.settingsLogsSub,
                value: l10n.settingsLogsCountValue(
                  AppLogManager.instance.logs.length,
                ),
                isLink: true,
                onTap: () => _openSection(_SettingsSectionId.logs, isTwoPane),
              ),
              ZTile(
                key: const ValueKey<String>('settings_tile_about'),
                leadingIcon: ZIcons.info,
                selected:
                    isTwoPane && _selectedSection == _SettingsSectionId.about,
                leadingColor: activeIconColor(_SettingsSectionId.about),
                title: l10n.settingsAboutTitle,
                subtitle: l10n.settingsAboutSub,
                value: 'v${AppUpdateManager.currentVersion}',
                isLink: true,
                showDivider: false,
                onTap: () => _openSection(_SettingsSectionId.about, isTwoPane),
              ),
            ],
          ),
          SizedBox(height: ZSpace.xxl + ZDockInsets.bottomOf(context)),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final zc = context.zc;
    final l10n = context.l10n;
    final isTwoPane = context.zb.isTwoPane;

    return AnimatedBuilder(
      animation: AppSettings.instance,
      builder: (context, _) {
        final settings = AppSettings.instance;
        return Scaffold(
          backgroundColor: zc.bg,
          appBar: AppBar(title: Text(l10n.settingsTitle)),
          body: isTwoPane
              ? Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SizedBox(
                      width: 336,
                      child: _buildMasterList(
                        context,
                        settings,
                        isTwoPane: true,
                      ),
                    ),
                    VerticalDivider(
                      width: 1,
                      thickness: 0.8,
                      color: zc.outline,
                    ),
                    Expanded(
                      child: AdaptiveContent(
                        child: ListView(
                          key: ValueKey<_SettingsSectionId>(_selectedSection),
                          children: [
                            ..._buildSectionDetailChildren(
                              context,
                              _selectedSection,
                            ),
                            const SizedBox(height: ZSpace.xxl),
                          ],
                        ),
                      ),
                    ),
                  ],
                )
              : AdaptiveContent(
                  child: _buildMasterList(context, settings, isTwoPane: false),
                ),
        );
      },
    );
  }
}

const _themeModes = AppThemeMode.values;

String _themeLabel(BuildContext context, AppThemeMode mode) {
  final l10n = context.l10n;
  return switch (mode) {
    AppThemeMode.system => l10n.themeSystem,
    AppThemeMode.light => l10n.themeLight,
    AppThemeMode.dark => l10n.themeDark,
  };
}

String _themeDescription(BuildContext context, AppThemeMode mode) {
  final l10n = context.l10n;
  return switch (mode) {
    AppThemeMode.system => l10n.themeSystemSub,
    AppThemeMode.light => l10n.themeLightSub,
    AppThemeMode.dark => l10n.themeDarkSub,
  };
}

String _splashFrequencyLabel(
  AppLocalizations l10n,
  SplashAnimationFrequency frequency,
) => switch (frequency) {
  SplashAnimationFrequency.everyLaunch => l10n.settingsSplashEveryLaunch,
  SplashAnimationFrequency.daily => l10n.settingsSplashDaily,
  SplashAnimationFrequency.off => l10n.settingsSplashOff,
};

String _deviceLayoutLabel(AppLocalizations l10n, DeviceLayoutMode mode) =>
    switch (mode) {
      DeviceLayoutMode.system => l10n.deviceLayoutSystem,
      DeviceLayoutMode.phone => l10n.deviceLayoutPhone,
      DeviceLayoutMode.tablet => l10n.deviceLayoutTablet,
    };

String _deviceLayoutDescription(AppLocalizations l10n, DeviceLayoutMode mode) =>
    switch (mode) {
      DeviceLayoutMode.system => l10n.deviceLayoutSystemSub,
      DeviceLayoutMode.phone => l10n.deviceLayoutPhoneSub,
      DeviceLayoutMode.tablet => l10n.deviceLayoutTabletSub,
    };

IconData _themeIcon(AppThemeMode mode) => switch (mode) {
  AppThemeMode.system => Icons.brightness_auto_outlined,
  AppThemeMode.light => Icons.light_mode_outlined,
  AppThemeMode.dark => Icons.dark_mode_outlined,
};

String _languageLabel(BuildContext context, AppLanguage lang) {
  final l10n = context.l10n;
  return switch (lang) {
    AppLanguage.system => l10n.langSystem,
    AppLanguage.en => l10n.langEn,
    AppLanguage.zh => l10n.langZh,
    AppLanguage.ja => l10n.langJa,
  };
}

String _languageSubtitle(BuildContext context, AppLanguage lang) {
  final l10n = context.l10n;
  return switch (lang) {
    AppLanguage.system => l10n.langSystemDesc,
    AppLanguage.en => l10n.langEnSub,
    AppLanguage.zh => l10n.langZhSub,
    AppLanguage.ja => l10n.langJaSub,
  };
}

/// 独立二级页：直接打开 AI 视觉引擎与 API Key 管理（供弹窗与欢迎引导一键直达）。
class AiSettingsPage extends StatelessWidget {
  static const String routeName = '/ai_settings';

  const AiSettingsPage({super.key});

  @override
  Widget build(BuildContext context) {
    return _SettingsDetailScaffold(
      title: context.l10n.settingsAiEngineTitle,
      children: const [AiSettingsDetailContent()],
    );
  }
}

class _SettingsDetailScaffold extends StatelessWidget {
  final String title;
  final List<Widget> children;

  const _SettingsDetailScaffold({required this.title, required this.children});

  @override
  Widget build(BuildContext context) {
    final zc = context.zc;
    return Scaffold(
      backgroundColor: zc.bg,
      appBar: AppBar(title: Text(title)),
      body: AdaptiveContent(
        child: ListView(
          children: [
            ...children,
            const SizedBox(height: ZSpace.xxl),
          ],
        ),
      ),
    );
  }
}

class _AppearanceDetailContent extends StatelessWidget {
  const _AppearanceDetailContent();

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: AppSettings.instance,
      builder: (context, _) {
        final zc = context.zc;
        final zt = context.zt;
        final l10n = context.l10n;
        final settings = AppSettings.instance;
        final current = settings.themeMode;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            ZSection(
              title: l10n.settingsAppearanceModeSection,
              children: [
                for (var i = 0; i < _themeModes.length; i++)
                  Builder(
                    builder: (context) {
                      final mode = _themeModes[i];
                      final selected = mode == current;
                      return ZTile(
                        leadingIcon: _themeIcon(mode),
                        leadingColor: selected ? zc.accent : zc.textSecondary,
                        title: _themeLabel(context, mode),
                        subtitle: _themeDescription(context, mode),
                        showDivider: i < _themeModes.length - 1,
                        trailing: Icon(
                          selected ? Icons.check_circle : Icons.circle_outlined,
                          color: selected ? zc.accent : zc.textTertiary,
                          size: 20,
                        ),
                        onTap: () => AppSettings.instance.setThemeMode(mode),
                      );
                    },
                  ),
              ],
            ),
            ZSection(
              title: l10n.settingsSplashAnimationTitle,
              children: [
                for (final frequency in SplashAnimationFrequency.values)
                  Builder(
                    builder: (context) {
                      final selected =
                          frequency == settings.splashAnimationFrequency;
                      return Semantics(
                        selected: selected,
                        child: ZTile(
                          title: _splashFrequencyLabel(l10n, frequency),
                          showDivider:
                              frequency != SplashAnimationFrequency.off,
                          trailing: Icon(
                            selected
                                ? Icons.check_circle
                                : Icons.circle_outlined,
                            color: selected ? zc.accent : zc.textTertiary,
                            size: 20,
                          ),
                          onTap: () =>
                              settings.setSplashAnimationFrequency(frequency),
                        ),
                      );
                    },
                  ),
              ],
            ),
            ZSection(
              title: l10n.deviceLayoutTitle,
              children: [
                for (final mode in DeviceLayoutMode.values)
                  Builder(
                    builder: (context) {
                      final selected = mode == settings.deviceLayoutMode;
                      return ZTile(
                        key: ValueKey<String>(
                          'settings_device_layout_${mode.name}',
                        ),
                        leadingIcon: switch (mode) {
                          DeviceLayoutMode.system => Icons.devices_outlined,
                          DeviceLayoutMode.phone => Icons.smartphone_outlined,
                          DeviceLayoutMode.tablet => Icons.tablet_mac_outlined,
                        },
                        leadingColor: selected ? zc.accent : zc.textSecondary,
                        title: _deviceLayoutLabel(l10n, mode),
                        subtitle: _deviceLayoutDescription(l10n, mode),
                        showDivider: mode != DeviceLayoutMode.tablet,
                        trailing: Icon(
                          selected ? Icons.check_circle : Icons.circle_outlined,
                          color: selected ? zc.accent : zc.textTertiary,
                          size: 20,
                        ),
                        onTap: () => settings.setDeviceLayoutMode(mode),
                      );
                    },
                  ),
              ],
            ),
            ZSection(
              title: l10n.settingsAppearanceGlassSection,
              children: [
                ZTile(
                  leadingIcon: ZIcons.glass,
                  title: l10n.settingsLiquidGlassTitle,
                  subtitle: l10n.settingsLiquidGlassSub,
                  showDivider: false,
                  trailing: Switch(
                    key: const ValueKey('settings_liquid_glass'),
                    value: AppSettings.instance.liquidGlassEnabled,
                    onChanged: AppSettings.instance.setLiquidGlassEnabled,
                  ),
                ),
                ZTile(
                  key: const ValueKey('settings_reduce_motion'),
                  leadingIcon: ZIcons.settings,
                  title: l10n.settingsReduceMotionTitle,
                  subtitle: l10n.settingsReduceMotionSub,
                  showDivider: false,
                  trailing: Switch(
                    value: AppSettings.instance.reduceMotion,
                    onChanged: AppSettings.instance.setReduceMotion,
                  ),
                ),
              ],
            ),
            const SizedBox(height: ZSpace.sm),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: ZSpace.lg),
              child: Text(l10n.settingsColorPreviewSection, style: zt.overline),
            ),
            const SizedBox(height: ZSpace.sm),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: ZSpace.lg),
              child: Row(
                children: [
                  Expanded(
                    child: _PalettePreview(
                      title: l10n.themeLight,
                      palette: ZyncPalette.light,
                    ),
                  ),
                  const SizedBox(width: ZSpace.md),
                  Expanded(
                    child: _PalettePreview(
                      title: l10n.themeDark,
                      palette: ZyncPalette.dark,
                    ),
                  ),
                ],
              ),
            ),
          ],
        );
      },
    );
  }
}

class _LanguageDetailContent extends StatelessWidget {
  const _LanguageDetailContent();

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: AppSettings.instance,
      builder: (context, _) {
        final zc = context.zc;
        final l10n = context.l10n;
        final current = AppSettings.instance.language;
        const langs = AppLanguage.values;

        return ZSection(
          title: l10n.settingsLanguageTitle,
          children: [
            for (var i = 0; i < langs.length; i++)
              Builder(
                builder: (context) {
                  final lang = langs[i];
                  final selected = lang == current;
                  return ZTile(
                    key: ValueKey<String>('settings_lang_${lang.name}'),
                    leadingIcon: Icons.language_rounded,
                    leadingColor: selected ? zc.accent : zc.textSecondary,
                    title: _languageLabel(context, lang),
                    subtitle: _languageSubtitle(context, lang),
                    showDivider: i < langs.length - 1,
                    trailing: Icon(
                      selected ? Icons.check_circle : Icons.circle_outlined,
                      color: selected ? zc.accent : zc.textTertiary,
                      size: 20,
                    ),
                    onTap: () => AppSettings.instance.setLanguage(lang),
                  );
                },
              ),
          ],
        );
      },
    );
  }
}

class _PalettePreview extends StatelessWidget {
  final String title;
  final ZyncPalette palette;

  const _PalettePreview({required this.title, required this.palette});

  @override
  Widget build(BuildContext context) {
    final zt = context.zt;
    final l10n = context.l10n;
    return Container(
      padding: const EdgeInsets.all(ZSpace.md),
      decoration: BoxDecoration(
        color: palette.surface,
        borderRadius: ZRadius.brLg,
        border: Border.all(color: palette.outline),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: zt.title.copyWith(color: palette.textPrimary)),
          const SizedBox(height: ZSpace.sm),
          Row(
            children: [
              _Swatch(color: palette.bg, outlineColor: palette.outline),
              const SizedBox(width: ZSpace.xs + 2),
              _Swatch(color: palette.surface, outlineColor: palette.outline),
              const SizedBox(width: ZSpace.xs + 2),
              _Swatch(color: palette.accent, outlineColor: palette.outline),
            ],
          ),
          const SizedBox(height: ZSpace.sm),
          Text(
            l10n.settingsColorPreviewTileTitle,
            style: zt.caption.copyWith(color: palette.textSecondary),
          ),
        ],
      ),
    );
  }
}

class _Swatch extends StatelessWidget {
  final Color color;
  final Color outlineColor;

  const _Swatch({required this.color, required this.outlineColor});

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Container(
        height: 22,
        decoration: BoxDecoration(
          color: color,
          borderRadius: ZRadius.brXs,
          border: Border.all(color: outlineColor),
        ),
      ),
    );
  }
}

class _CameraConnectionDetailContent extends StatelessWidget {
  final VoidCallback onEditIp;
  final VoidCallback onEditPort;

  const _CameraConnectionDetailContent({
    required this.onEditIp,
    required this.onEditPort,
  });

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: AppSettings.instance,
      builder: (context, _) {
        final l10n = context.l10n;
        final settings = AppSettings.instance;
        return Column(
          children: [
            ZSection(
              title: l10n.settingsPtpNetworkSection,
              children: [
                ZTile(
                  title: l10n.settingsDefaultCameraIp,
                  value: settings.cameraIp,
                  isLink: true,
                  onTap: onEditIp,
                ),
                ZTile(
                  title: l10n.settingsPtpPortTile,
                  value: '${settings.cameraPort}',
                  isLink: true,
                  onTap: onEditPort,
                ),
                ZTile(
                  title: l10n.settingsRestoreDefaultIpTile,
                  value: '192.168.0.1:15740',
                  isLink: true,
                  showDivider: false,
                  onTap: () {
                    settings.setCameraIp('192.168.0.1');
                    settings.setCameraPort(15740);
                    showZToast(
                      context,
                      l10n.settingsRestoredDefaultIpToast,
                      tone: ZStatusTone.success,
                    );
                  },
                ),
              ],
            ),
            ZSection(
              title: l10n.settingsAndroidNetworkSection,
              children: [
                ZTile(
                  title: l10n.settingsAutoBindTitle,
                  subtitle: l10n.settingsAutoBindSub,
                  showDivider: false,
                  trailing: Switch(
                    value: settings.autoBindNetwork,
                    onChanged: settings.setAutoBindNetwork,
                  ),
                ),
              ],
            ),
          ],
        );
      },
    );
  }
}

class _WirelessDetailContent extends StatelessWidget {
  const _WirelessDetailContent();

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: AppSettings.instance,
      builder: (context, _) {
        final l10n = context.l10n;
        final settings = AppSettings.instance;
        return Column(
          children: [
            ZSection(
              title: l10n.settingsKeepAliveSection,
              children: [
                ZTile(
                  title: l10n.settingsKeepAliveToggleTitle,
                  trailing: Switch(
                    value: settings.autoKeepAlive,
                    onChanged: settings.setAutoKeepAlive,
                  ),
                ),
                ZTile(
                  title: l10n.settingsHeartbeatTitle,
                  value: l10n.settingsHeartbeatValue(settings.heartbeatSeconds),
                  isLink: true,
                  onTap: settings.autoKeepAlive
                      ? () {
                          _choose(
                            context,
                            l10n.settingsHeartbeatTitle,
                            settings.heartbeatSeconds,
                            {
                              for (final seconds
                                  in AppSettings.heartbeatSecondsOptions)
                                seconds: l10n.settingsHeartbeatValue(seconds),
                            },
                            settings.setHeartbeatSeconds,
                          );
                        }
                      : null,
                  showDivider: false,
                ),
              ],
            ),
            ZSection(
              title: l10n.settingsRecoverySection,
              children: [
                ZTile(
                  title: l10n.settingsAutoReconnectTitle,
                  subtitle: l10n.settingsAutoReconnectSub,
                  trailing: Switch(
                    value: settings.autoReconnectEnabled,
                    onChanged: settings.setAutoReconnectEnabled,
                  ),
                ),
              ],
            ),
            ZSection(
              title: l10n.manualSync,
              children: [
                _choose(context, l10n.syncFormat, settings.fixedFormat, {
                  for (final f in SyncFormat.values) f: f.label(l10n),
                }, (v) => settings.fixedFormat = settings.lastFormat = v),
                _toggle(
                  l10n.askFormat,
                  settings.askFormat,
                  (v) => settings.askFormat = v,
                ),
                _toggle(
                  l10n.rememberFormat,
                  settings.rememberFormat,
                  (v) => settings.rememberFormat = v,
                ),
                _toggle(
                  l10n.skipDownloaded,
                  settings.skipDownloaded,
                  (v) => settings.skipDownloaded = v,
                ),
              ],
            ),
            ZSection(
              title: l10n.queuePrefs,
              children: [
                _toggle(
                  l10n.notifyDownloads,
                  settings.notifyDownloads,
                  (v) => settings.notifyDownloads = v,
                ),
                _toggle(
                  l10n.autoRetry,
                  settings.autoRetry,
                  (v) => settings.autoRetry = v,
                ),
                if (settings.autoRetry)
                  _choose(context, l10n.maxRetries, settings.maxRetries, {
                    for (int i = 1; i <= 6; i++) i: '$i',
                  }, (v) => settings.maxRetries = v),
                ZTile(
                  title: l10n.settingsResumeTransferTitle,
                  subtitle: l10n.settingsResumeTransferSub,
                  showDivider: false,
                  trailing: Switch(
                    value: settings.resumeTransfersAfterReconnect,
                    onChanged: settings.setResumeTransfersAfterReconnect,
                  ),
                ),
              ],
            ),
            ZSection(
              title: l10n.settingsShootTransferSection,
              children: [
                ZTile(
                  title: l10n.settingsShootAndTransferTitle,
                  subtitle: l10n.settingsShootAndTransferSub,
                  trailing: Switch(
                    value: settings.shootAndTransferEnabled,
                    onChanged: settings.setShootAndTransferEnabled,
                  ),
                ),
                ZTile(
                  title: l10n.settingsDownloadRawTitle,
                  subtitle: l10n.settingsDownloadRawSub,
                  trailing: Switch(
                    value: settings.downloadRaw,
                    onChanged: settings.setDownloadRaw,
                  ),
                ),
                ZTile(
                  title: l10n.storageFolderTitle,
                  subtitle: l10n.storageFolderPath(settings.exportFolder),
                  leadingIcon: Icons.folder_outlined,
                  isLink: true,
                  showDivider: false,
                  onTap: () => showStorageFolderSheet(context),
                ),
              ],
            ),
            if (Platform.isAndroid)
              ZSection(
                title: context.backgroundTransfer.androidPermissions,
                children: const [
                  _AndroidBackgroundTile('battery'),
                  _AndroidBackgroundTile('data'),
                  _AndroidBackgroundTile('notifications'),
                  _AndroidBackgroundTile('app'),
                ],
              ),
            _resetTile(context, l10n.resetTransfers, settings.resetTransfers),
          ],
        );
      },
    );
  }
}

class _PowerProtectionDetailContent extends StatelessWidget {
  const _PowerProtectionDetailContent();

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: AppSettings.instance,
      builder: (context, _) {
        final l10n = context.l10n;
        final settings = AppSettings.instance;
        return ZSection(
          title: l10n.settingsPowerProtectionSection,
          children: [
            ZTile(
              title: l10n.settingsPowerProtectionToggle,
              trailing: Switch(
                value: settings.powerProtectionEnabled,
                onChanged: settings.setPowerProtectionEnabled,
              ),
            ),
            ZTile(
              title: l10n.settingsPowerThresholdTile,
              value: '${settings.powerThreshold}%',
              isLink: true,
              onTap: () {
                const options = AppSettings.powerThresholdOptions;
                final index = options.indexOf(settings.powerThreshold);
                settings.setPowerThreshold(
                  options[(index + 1) % options.length],
                );
              },
            ),
            ZTile(
              title: l10n.settingsHysteresisTitle,
              value: l10n.settingsHysteresisValue,
            ),
            ZTile(
              title: l10n.settingsActiveTransferRuleTitle,
              value: l10n.settingsActiveTransferRuleValue,
              showDivider: false,
            ),
          ],
        );
      },
    );
  }
}

class _LiveViewDetailContent extends StatelessWidget {
  const _LiveViewDetailContent();

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: AppSettings.instance,
      builder: (context, _) {
        final l10n = context.l10n;
        final zc = context.zc;
        final settings = AppSettings.instance;

        final peakingLabel = switch (settings.liveViewPeakingThreshold) {
          340 => l10n.settingsLiveViewPeakingHigh,
          460 => l10n.settingsLiveViewPeakingLow,
          _ => l10n.settingsLiveViewPeakingMedium,
        };
        final gridLabel = switch (settings.liveViewGridMode) {
          0 => l10n.captureGridOff,
          1 => l10n.captureGridThirds,
          _ => l10n.captureGridNine,
        };

        return Column(
          children: <Widget>[
            ZSection(
              title: l10n.settingsLiveViewCaptureSection,
              children: <Widget>[
                ZTile(
                  title: l10n.settingsLiveViewFpsTitle,
                  subtitle: l10n.settingsLiveViewFpsSub,
                  value: l10n.settingsLiveViewFpsValue(settings.liveViewFpsCap),
                  isLink: true,
                  onTap: () {
                    const options = AppSettings.liveViewFpsOptions;
                    final index = options.indexOf(settings.liveViewFpsCap);
                    settings.updateLiveView(
                      fpsCap: options[(index + 1) % options.length],
                    );
                  },
                ),
                ZTile(
                  title: l10n.settingsLiveViewAutoStartTitle,
                  subtitle: l10n.settingsLiveViewAutoStartSub,
                  trailing: Switch(
                    value: settings.liveViewAutoStart,
                    onChanged: (v) => settings.updateLiveView(autoStart: v),
                  ),
                ),
                ZTile(
                  title: l10n.settingsLiveViewShowFpsTitle,
                  trailing: Switch(
                    value: settings.liveViewShowFps,
                    onChanged: (v) => settings.updateLiveView(showFps: v),
                  ),
                ),
                ZTile(
                  title: l10n.settingsLiveViewKeepAwakeTitle,
                  subtitle: l10n.settingsLiveViewKeepAwakeSub,
                  trailing: Switch(
                    value: settings.liveViewKeepScreenOn,
                    onChanged: (v) => settings.updateLiveView(keepScreenOn: v),
                  ),
                ),
              ],
            ),
            ZSection(
              title: l10n.settingsLiveViewOverlaySection,
              children: <Widget>[
                ZTile(
                  title: l10n.settingsLiveViewGridTitle,
                  value: gridLabel,
                  isLink: true,
                  onTap: () => settings.updateLiveView(
                    gridMode: (settings.liveViewGridMode + 1) % 3,
                  ),
                ),
                ZTile(
                  title: l10n.captureGuideLines,
                  trailing: Switch(
                    value: settings.liveViewGuideLines,
                    onChanged: (v) => settings.updateLiveView(guideLines: v),
                  ),
                ),
                ZTile(
                  title: l10n.settingsLiveViewPeakingTitle,
                  subtitle: l10n.settingsLiveViewPeakingSub,
                  trailing: Switch(
                    value: settings.liveViewFocusPeaking,
                    onChanged: (v) => settings.updateLiveView(focusPeaking: v),
                  ),
                ),
                ZTile(
                  title: l10n.settingsLiveViewPeakingSensitivityTitle,
                  value: peakingLabel,
                  isLink: true,
                  onTap: () {
                    final current = settings.liveViewPeakingThreshold;
                    final next = current == 340
                        ? 400
                        : current == 400
                        ? 460
                        : 340;
                    settings.updateLiveView(peakingThreshold: next);
                  },
                ),
                ZTile(
                  title: l10n.settingsLiveViewPeakingColorTitle,
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      for (final color
                          in AppSettings.liveViewPeakingColorOptions)
                        Padding(
                          padding: const EdgeInsets.only(left: ZSpace.xs),
                          child: GestureDetector(
                            onTap: () =>
                                settings.updateLiveView(peakingColor: color),
                            child: Container(
                              width: 22,
                              height: 22,
                              decoration: BoxDecoration(
                                color: Color(color),
                                shape: BoxShape.circle,
                                border: Border.all(
                                  color: settings.liveViewPeakingColor == color
                                      ? zc.textPrimary
                                      : zc.outline,
                                  width: settings.liveViewPeakingColor == color
                                      ? 2
                                      : 1,
                                ),
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
                ZTile(
                  title: l10n.settingsLiveViewZebraTitle,
                  subtitle: l10n.settingsLiveViewZebraSub,
                  trailing: Switch(
                    value: settings.liveViewZebra,
                    onChanged: (v) => settings.updateLiveView(zebra: v),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: ZSpace.md),
                  child: ZSlider(
                    label: l10n.settingsLiveViewZebraThresholdTitle,
                    value: settings.liveViewZebraThreshold.toDouble(),
                    min: 200,
                    max: 250,
                    defaultValue: AppSettings.defaultLiveViewZebraThreshold
                        .toDouble(),
                    divisions: 50,
                    valueText: l10n.settingsLiveViewZebraThresholdValue(
                      settings.liveViewZebraThreshold,
                    ),
                    onChanged: (v) =>
                        settings.updateLiveView(zebraThreshold: v.round()),
                  ),
                ),
                ZTile(
                  title: l10n.settingsLiveViewHistogramTitle,
                  subtitle: l10n.settingsLiveViewHistogramSub,
                  showDivider: false,
                  trailing: Switch(
                    value: settings.liveViewHistogram,
                    onChanged: (v) => settings.updateLiveView(histogram: v),
                  ),
                ),
              ],
            ),
            ZSection(
              title: l10n.settingsLiveViewFocusSection,
              children: <Widget>[
                ZTile(
                  title: l10n.settingsLiveViewAfDriveTitle,
                  subtitle: l10n.settingsLiveViewAfDriveSub,
                  trailing: Switch(
                    value: settings.liveViewAfDrive,
                    onChanged: (v) => settings.updateLiveView(afDrive: v),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: ZSpace.md),
                  child: ZSlider(
                    label: l10n.settingsLiveViewMfStepTitle,
                    value: settings.liveViewMfStep.toDouble(),
                    min: 8,
                    max: 256,
                    defaultValue: AppSettings.defaultLiveViewMfStep.toDouble(),
                    divisions: 31,
                    valueText: l10n.settingsLiveViewMfStepValue(
                      settings.liveViewMfStep,
                    ),
                    onChanged: (v) =>
                        settings.updateLiveView(mfStep: v.round()),
                  ),
                ),
              ],
            ),
            ZSection(
              title: l10n.settingsLiveViewIntervalSection,
              children: <Widget>[
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: ZSpace.md),
                  child: ZSlider(
                    label: l10n.settingsLiveViewIntervalSecondsTitle,
                    value: settings.intervalDefaultSeconds.toDouble(),
                    min: 2,
                    max: 120,
                    defaultValue: AppSettings.defaultIntervalSeconds.toDouble(),
                    divisions: 118,
                    valueText: l10n.captureIntervalSeconds(
                      settings.intervalDefaultSeconds,
                    ),
                    onChanged: (v) =>
                        settings.updateLiveView(intervalSeconds: v.round()),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: ZSpace.md),
                  child: ZSlider(
                    label: l10n.settingsLiveViewIntervalCountTitle,
                    value: settings.intervalDefaultCount.toDouble(),
                    min: 1,
                    max: 200,
                    defaultValue: AppSettings.defaultIntervalCount.toDouble(),
                    divisions: 199,
                    valueText: l10n.captureIntervalCount(
                      settings.intervalDefaultCount,
                    ),
                    onChanged: (v) =>
                        settings.updateLiveView(intervalCount: v.round()),
                  ),
                ),
              ],
            ),
            const SizedBox(height: ZSpace.xxl),
          ],
        );
      },
    );
  }
}

class _DiagnosticsDetailContent extends StatelessWidget {
  const _DiagnosticsDetailContent();

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Column(
      children: [
        ZSection(
          title: EngineL10n.usbDiagTitle(L10n.current.localeName),
          children: [
            ZTile(
              title: EngineL10n.usbDiagTitle(L10n.current.localeName),
              subtitle: EngineL10n.usbDiagSubtitle(L10n.current.localeName),
              leadingIcon: Icons.usb,
              isLink: true,
              showDivider: false,
              onTap: () => showUsbDiagnosticsDialog(context),
            ),
          ],
        ),
        AnimatedBuilder(
          animation: AppSettings.instance,
          builder: (context, _) {
            return ZSection(
              title: l10n.settingsLogsSection,
              children: [
                ZTile(
                  title: l10n.settingsExportLogsTitle,
                  value: l10n.settingsExportLogsDescription,
                  isLink: true,
                  onTap: () => _exportLogs(context),
                ),
                ZTile(
                  title: l10n.settingsViewLogsTile,
                  value: l10n.settingsLogsCountValue(
                    AppLogManager.instance.logs.length,
                  ),
                  isLink: true,
                  onTap: () => _showLogsViewerSheet(context),
                ),
                ZTile(
                  title: l10n.settingsClearLogsTile,
                  value: l10n.commonClear,
                  isLink: true,
                  showDivider: false,
                  onTap: () {
                    AppLogManager.instance.clear();
                    showZToast(context, l10n.settingsClearedLogsToast);
                  },
                ),
              ],
            );
          },
        ),
      ],
    );
  }
}

class _AboutDetailContent extends StatelessWidget {
  final VoidCallback? onReplayOnboarding;

  const _AboutDetailContent({this.onReplayOnboarding});

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Column(
      children: [
        ZSection(
          title: l10n.settingsVersionSection,
          children: [
            ZTile(
              title: l10n.settingsAppVersionTile,
              value:
                  'v${AppUpdateManager.currentVersion} (Build ${AppUpdateManager.currentVersionCode})',
            ),
            ZTile(
              title: l10n.settingsCheckUpdateTile,
              value: l10n.settingsCheckUpdateValue,
              isLink: true,
              onTap: () => AppUpdateManager.checkManually(context),
            ),
            AnimatedBuilder(
              animation: AppSettings.instance,
              builder: (context, _) => ZTile(
                title: context.backgroundTransfer.automaticUpdates,
                subtitle:
                    context.backgroundTransfer.automaticUpdatesDescription,
                trailing: Switch(
                  value: AppSettings.instance.backgroundAppUpdates,
                  onChanged: AppUpdateManager.backgroundPreferenceChanged,
                ),
              ),
            ),
            if (Platform.isAndroid) const _AndroidBackgroundTile('install'),
            ZTile(
              key: const ValueKey<String>('settings_tile_onboarding'),
              title: l10n.settingsReplayOnboardingTitle,
              subtitle: l10n.settingsReplayOnboardingSub,
              isLink: true,
              showDivider: false,
              onTap: onReplayOnboarding,
            ),
          ],
        ),
        ZSection(
          title: l10n.settingsTechSection,
          children: [
            ZTile(
              title: l10n.settingsDriverArchTile,
              value: 'Wi-Fi PTP/IP + USB PTP (Dart/Kotlin)',
            ),
            ZTile(
              title: l10n.settingsUiSystemTile,
              value: l10n.settingsUiSystemValue,
              showDivider: false,
            ),
          ],
        ),
        ZSection(
          title: l10n.settingsProjectSection,
          children: [
            ZTile(
              title: l10n.settingsRepoUrlTile,
              value: 'github.com/sa1to-asuka/Zync',
              isLink: true,
              onTap: () => CameraNativeBridge.openUrlInBrowser(
                'https://github.com/sa1to-asuka/Zync',
              ),
            ),
            ZTile(
              title: l10n.settingsOpenSourceCreditsTile,
              subtitle: l10n.settingsOpenSourceCreditsSub,
              value: l10n.settingsCreditsCountValue(openSourceCredits.length),
              isLink: true,
              showDivider: false,
              onTap: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => const _OpenSourceCreditsDetail(),
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class _AndroidBackgroundTile extends StatelessWidget {
  const _AndroidBackgroundTile(this.setting);

  final String setting;

  @override
  Widget build(BuildContext context) {
    final (title, subtitle) = context.backgroundTransfer.permission(setting);
    final icon = switch (setting) {
      'battery' => Icons.battery_saver_outlined,
      'data' => Icons.data_usage_rounded,
      'notifications' => Icons.notifications_outlined,
      'install' => Icons.install_mobile_outlined,
      _ => Icons.settings_outlined,
    };
    return ZTile(
      title: title,
      subtitle: subtitle,
      leadingIcon: icon,
      isLink: true,
      onTap: () async {
        final opened =
            await CameraNativeBridge.openBackgroundPermissionSettings(setting);
        if (!opened && context.mounted) {
          showZToast(context, context.backgroundTransfer.openAppSettings);
        }
      },
    );
  }
}

class _OpenSourceCreditsDetail extends StatelessWidget {
  const _OpenSourceCreditsDetail();

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return _SettingsDetailScaffold(
      title: l10n.settingsOpenSourceCreditsTile,
      children: [
        ZSection(
          children: [
            ZTile(
              title: l10n.settingsLicenseDisclaimerTitle,
              subtitle: l10n.settingsLicenseDisclaimerBody,
              showDivider: false,
            ),
          ],
        ),
        ZSection(
          title: l10n.settingsCreditsCoreGroup,
          children: [
            for (var i = 0; i < openSourceProjectCredits.length; i++)
              _OpenSourceCreditTile(
                credit: openSourceProjectCredits[i],
                showDivider: i < openSourceProjectCredits.length - 1,
              ),
          ],
        ),
        ZSection(
          title: l10n.settingsCreditsRuntimeGroup,
          children: [
            for (var i = 0; i < openSourceRuntimeCredits.length; i++)
              _OpenSourceCreditTile(
                credit: openSourceRuntimeCredits[i],
                showDivider: i < openSourceRuntimeCredits.length - 1,
              ),
          ],
        ),
        ZSection(
          title: l10n.settingsCreditsDesignGroup,
          children: [
            for (var i = 0; i < designReferenceCredits.length; i++)
              _OpenSourceCreditTile(
                credit: designReferenceCredits[i],
                showDivider: i < designReferenceCredits.length - 1,
              ),
          ],
        ),
        ZSection(
          title: 'Zync',
          children: [
            ZTile(
              title: l10n.settingsAppLicenseTile,
              value: 'MIT License',
              showDivider: false,
            ),
          ],
        ),
      ],
    );
  }
}

class _OpenSourceCreditTile extends StatelessWidget {
  final OpenSourceCredit credit;
  final bool showDivider;

  const _OpenSourceCreditTile({
    required this.credit,
    required this.showDivider,
  });

  @override
  Widget build(BuildContext context) {
    final zc = context.zc;
    final zt = context.zt;
    final l10n = context.l10n;

    return InkWell(
      onTap: () async {
        final opened = await CameraNativeBridge.openUrlInBrowser(credit.url);
        if (!opened && context.mounted) {
          showZToast(
            context,
            l10n.settingsCannotOpenUrlToast,
            tone: ZStatusTone.danger,
          );
        }
      },
      child: Container(
        padding: const EdgeInsets.symmetric(
          horizontal: ZSpace.lg,
          vertical: ZSpace.md,
        ),
        decoration: BoxDecoration(
          border: showDivider
              ? Border(bottom: BorderSide(color: zc.outline, width: 0.6))
              : null,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            LayoutBuilder(
              builder: (context, constraints) => Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(child: Text(credit.name, style: zt.title)),
                  const SizedBox(width: ZSpace.sm),
                  ConstrainedBox(
                    constraints: BoxConstraints(
                      maxWidth: constraints.maxWidth * .55,
                    ),
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.topRight,
                      child: ZTag(
                        text: credit.trLicense(context),
                        color: zc.accent,
                        compact: true,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: ZSpace.xs),
            Text(credit.trDescription(context), style: zt.bodySmall),
            const SizedBox(height: ZSpace.xs),
            Text(credit.url, style: zt.caption.copyWith(color: zc.accent)),
          ],
        ),
      ),
    );
  }
}

/// 把磁盘日志打包成文本并交给系统分享。
Future<void> _exportLogs(BuildContext context) async {
  final l10n = context.l10n;
  final file = await AppLogFileStore.instance.exportBundle(
    appVersion:
        '${AppUpdateManager.currentVersion}+${AppUpdateManager.currentVersionCode}',
    deviceSummary: Platform.operatingSystemVersion,
  );
  if (!context.mounted) return;
  if (file == null) {
    showZToast(context, l10n.settingsExportLogsEmpty);
    return;
  }
  final ok = await CameraNativeBridge.shareFile(file.path, title: 'Zync Logs');
  if (!context.mounted) return;
  showZToast(
    context,
    ok ? l10n.settingsExportLogsSuccess : l10n.settingsExportLogsFailed,
    isError: !ok,
  );
}

void _showLogsViewerSheet(BuildContext context) {
  final l10n = context.l10n;
  showZSheet<void>(
    context: context,
    title: l10n.settingsLogsViewerTitle,
    builder: (ctx) {
      return StatefulBuilder(
        builder: (sheetCtx, setSheetState) {
          final zc = sheetCtx.zc;
          final zt = sheetCtx.zt;
          final logs = AppLogManager.instance.logs;
          return SizedBox(
            height: MediaQuery.sizeOf(sheetCtx).height * 0.65,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: ZSpace.lg),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      ZIconButton(
                        icon: Icons.copy_rounded,
                        tooltip: l10n.settingsCopyAllLogsTooltip,
                        onTap: () {
                          Clipboard.setData(
                            ClipboardData(text: logs.join('\n')),
                          );
                          showZToast(
                            sheetCtx,
                            l10n.settingsCopiedLogsToast,
                            tone: ZStatusTone.success,
                          );
                        },
                      ),
                      const SizedBox(width: ZSpace.sm),
                      ZIconButton(
                        icon: Icons.delete_outline_rounded,
                        tooltip: l10n.settingsClearLogsTooltip,
                        color: zc.danger,
                        onTap: () {
                          AppLogManager.instance.clear();
                          setSheetState(() {});
                        },
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: ZSpace.sm),
                Expanded(
                  child: Container(
                    margin: const EdgeInsets.fromLTRB(
                      ZSpace.lg,
                      0,
                      ZSpace.lg,
                      ZSpace.lg,
                    ),
                    padding: const EdgeInsets.all(ZSpace.md),
                    decoration: BoxDecoration(
                      color: zc.bg,
                      borderRadius: ZRadius.brMd,
                      border: Border.all(color: zc.outline, width: 0.8),
                    ),
                    child: logs.isEmpty
                        ? Center(
                            child: Text(
                              l10n.settingsLogsEmpty,
                              style: zt.bodySmall,
                            ),
                          )
                        : ListView.builder(
                            itemCount: logs.length,
                            itemBuilder: (c, i) {
                              final line = logs[i];
                              final color =
                                  line.contains('失败') || line.contains('异常')
                                  ? zc.danger
                                  : (line.contains('成功')
                                        ? zc.success
                                        : zc.textSecondary);
                              return Padding(
                                padding: const EdgeInsets.symmetric(
                                  vertical: 2,
                                ),
                                child: Text(
                                  line,
                                  style: zt.numericSmall.copyWith(
                                    color: color,
                                    height: 1.35,
                                  ),
                                ),
                              );
                            },
                          ),
                  ),
                ),
              ],
            ),
          );
        },
      );
    },
  );
}

Widget _toggle(
  String title,
  bool value,
  ValueChanged<bool> set, {
  bool layout = false,
  String? subtitle,
}) => ZTile(
  title: title,
  subtitle: subtitle,
  trailing: Switch(
    value: value,
    onChanged: (v) =>
        AppSettings.instance.updatePreferences(() => set(v), layout: layout),
  ),
);

Widget _choose<T>(
  BuildContext context,
  String title,
  T value,
  Map<T, String> choices,
  ValueChanged<T> set, {
  bool layout = false,
  bool grid = false,
  String? subtitle,
}) => ZTile(
  title: title,
  value: choices[value],
  subtitle: subtitle,
  isLink: true,
  onTap: () async {
    final selection = await showModalBottomSheet<T>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: context.zc.surfaceElevated,
      builder: (ctx) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          children: [
            ListTile(title: Text(title, style: ctx.zt.titleMedium)),
            for (final entry in choices.entries)
              ListTile(
                leading: grid
                    ? Icon(
                        [
                          Icons.grid_view,
                          Icons.grid_on,
                          Icons.apps,
                          Icons.grain,
                        ][entry.key as int],
                      )
                    : null,
                title: Text(entry.value),
                trailing: entry.key == value
                    ? Icon(Icons.check, color: ctx.zc.accent)
                    : null,
                onTap: () => Navigator.pop(ctx, entry.key),
              ),
          ],
        ),
      ),
    );
    if (selection != null)
      AppSettings.instance.updatePreferences(
        () => set(selection),
        layout: layout,
      );
  },
);

Widget _resetTile(BuildContext context, String title, VoidCallback reset) =>
    TextButton.icon(
      icon: const Icon(Icons.restore),
      label: Text(title),
      onPressed: () async {
        final ok = await showZDialog<bool>(
          context: context,
          builder: (ctx) => ZDialog(
            title: title,
            icon: Icons.restore_rounded,
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: Text(ctx.l10n.commonCancel),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(ctx, true),
                child: Text(ctx.l10n.commonReset),
              ),
            ],
          ),
        );
        if (ok == true) reset();
      },
    );

class _GalleryPrefs extends StatelessWidget {
  const _GalleryPrefs();
  @override
  Widget build(BuildContext context) {
    final settings = AppSettings.instance;
    final l10n = context.l10n;
    final tiers = {
      0: l10n.dayLarge,
      1: l10n.dayCompact,
      2: l10n.monthGrid,
      3: l10n.yearGrid,
    };
    return AnimatedBuilder(
      animation: settings,
      builder: (context, _) => Column(
        children: [
          ZSection(
            title: l10n.layoutPrefs,
            children: [
              _choose(
                context,
                l10n.cameraLayout,
                settings.fixedCameraTier,
                tiers,
                (v) => settings.fixedCameraTier =
                    settings.cameraGalleryZoomTier = v,
                layout: true,
                grid: true,
              ),
              _choose(
                context,
                l10n.localLayout,
                settings.fixedLocalTier,
                tiers,
                (v) => settings.fixedLocalTier =
                    settings.exportedGalleryZoomTier = v,
                layout: true,
                grid: true,
              ),
              _toggle(
                l10n.rememberLayout,
                settings.rememberLayout,
                (v) => settings.rememberLayout = v,
                layout: true,
              ),
              _choose(
                context,
                l10n.defaultFilter,
                settings.fixedFilter,
                {
                  'all': l10n.galleryFilterAll,
                  'unsynced': l10n.galleryFilterUnsynced,
                  'synced': l10n.galleryFilterSynced,
                  'jpg': 'JPG',
                  'raw': 'RAW',
                  'jpgRaw': 'JPG+RAW',
                  'mp4': 'MP4',
                },
                (v) => settings.galleryFilter = settings.fixedFilter = v,
                layout: true,
              ),
              _toggle(
                l10n.rememberFilter,
                settings.rememberFilter,
                (v) => settings.rememberFilter = v,
                layout: true,
              ),
            ],
          ),
          ZSection(
            title: l10n.viewerPrefs,
            children: [
              _choose<double>(
                context,
                l10n.doubleZoom,
                settings.doubleTapScale,
                {
                  2: '2×',
                  2.2: '2.2×',
                  3: '3×',
                  4: '4×',
                  0: l10n.originalPixels,
                },
                (v) => settings.doubleTapScale = v,
              ),
              _choose<double>(context, l10n.maxZoom, settings.maxPhotoScale, {
                5: '5×',
                8: '8×',
                10: '10×',
                15: '15×',
              }, (v) => settings.maxPhotoScale = v),
              _toggle(
                l10n.autoDetail,
                settings.autoDetail,
                (v) => settings.autoDetail = v,
              ),
              _toggle(
                l10n.preloadNeighbors,
                settings.preloadNeighbors,
                (v) => settings.preloadNeighbors = v,
              ),
            ],
          ),
          ZSection(
            title: l10n.rawPreviewPrefs,
            children: [
              _toggle(
                l10n.fastRaw,
                settings.fastRaw,
                (v) => settings.fastRaw = v,
              ),
            ],
          ),
          ZSection(
            title: l10n.settingsDeleteConfirmSection,
            children: [
              ZTile(
                title: l10n.settingsConfirmDeleteTitle,
                subtitle: l10n.settingsConfirmDeleteSub,
                showDivider: false,
                trailing: Switch(
                  value: settings.confirmDelete,
                  onChanged: settings.setConfirmDelete,
                ),
              ),
            ],
          ),
          _resetTile(context, l10n.resetGallery, settings.resetGallery),
        ],
      ),
    );
  }
}
