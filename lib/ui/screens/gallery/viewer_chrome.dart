part of '../gallery_screen.dart';

bool _hasWidePhotoChrome(BuildContext context) =>
    ZBreakpoint.of(context).isTwoPane;

mixin _PhotoViewerPresentation<T extends StatefulWidget> on State<T> {
  static const _systemBars = MethodChannel('com.zync.app/photo_viewer');
  bool? _controlsVisible;
  bool _immersive = false;
  bool _locksPortrait = false;

  bool get controlsVisible => _controlsVisible ?? _hasWidePhotoChrome(context);

  void toggleControls() {
    setState(() => _controlsVisible = !controlsVisible);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final settings = AppSettings.instance;
    final mobile =
        defaultTargetPlatform == TargetPlatform.android ||
        defaultTargetPlatform == TargetPlatform.iOS;
    final locksPortrait =
        mobile &&
        settings.deviceLayoutMode == DeviceLayoutMode.system &&
        ZBreakpoint.isPhoneDisplay(context);
    if (_locksPortrait == locksPortrait) return;
    _locksPortrait = locksPortrait;
    unawaited(
      settings.applyDeviceOrientation(keepPhoneViewerPortrait: locksPortrait),
    );
  }

  @override
  void dispose() {
    if (_immersive) _setImmersive(false);
    if (_locksPortrait) {
      unawaited(AppSettings.instance.applyDeviceOrientation());
    }
    super.dispose();
  }

  void _setImmersive(bool enabled) {
    _immersive = enabled;
    unawaited(_systemBars.invokeMethod<void>('setImmersive', enabled));
  }

  Widget photoCanvas(List<Widget> children) {
    final wide = _hasWidePhotoChrome(context);
    final palette = context.zc;
    final cleanPhoneCanvas = !wide && !controlsVisible;
    final darkCanvas = cleanPhoneCanvas || palette.isDark;
    final immersive =
        !wide && !controlsVisible && (ModalRoute.isCurrentOf(context) ?? true);
    if (Platform.isAndroid && _immersive != immersive) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _immersive != immersive) _setImmersive(immersive);
      });
    }
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: darkCanvas
          ? SystemUiOverlayStyle.light
          : SystemUiOverlayStyle.dark,
      child: Scaffold(
        backgroundColor: cleanPhoneCanvas ? ZSwatch.pureBlack : palette.surface,
        body: Stack(fit: StackFit.expand, children: children),
      ),
    );
  }
}

class _ViewerAction {
  const _ViewerAction(
    this.icon,
    this.label,
    this.onTap, {
    this.danger = false,
    this.selected,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final bool danger;
  final bool? selected;
}

class _ViewerChrome extends StatelessWidget {
  const _ViewerChrome({
    required this.visible,
    required this.name,
    required this.pageLabel,
    required this.actions,
    this.date,
    this.format,
    this.onInfo,
    this.onDelete,
  });

  final bool visible;
  final String name;
  final String pageLabel;
  final DateTime? date;
  final String? format;
  final List<_ViewerAction> actions;
  final VoidCallback? onInfo;
  final VoidCallback? onDelete;

  @override
  Widget build(BuildContext context) {
    final wide = _hasWidePhotoChrome(context);
    final palette = context.zc;
    final l10n = context.l10n;
    final materials = MaterialLocalizations.of(context);
    final timestamp = date;
    final dateLabel = timestamp == null
        ? name
        : materials.formatFullDate(timestamp);
    final timeLabel = timestamp == null
        ? null
        : materials.formatTimeOfDay(
            TimeOfDay.fromDateTime(timestamp),
            alwaysUse24HourFormat: MediaQuery.alwaysUse24HourFormatOf(context),
          );
    final infoAction = onInfo == null
        ? null
        : _ViewerAction(ZIcons.info, l10n.galleryExifDetailSheetTitle, onInfo!);
    final deleteAction = onDelete == null
        ? null
        : _ViewerAction(
            ZIcons.delete,
            l10n.commonDelete,
            onDelete!,
            danger: true,
          );

    Widget button(_ViewerAction action) => IconButton(
      tooltip: action.label,
      onPressed: action.onTap,
      isSelected: action.selected,
      color: action.danger
          ? palette.danger
          : action.selected == true
          ? palette.accent
          : palette.textPrimary,
      icon: Icon(action.icon, size: 22),
    );

    final header = Row(
      children: [
        button(
          _ViewerAction(
            ZIcons.back,
            materials.backButtonTooltip,
            () => Navigator.pop(context),
          ),
        ),
        const SizedBox(width: 4),
        Expanded(
          child: wide
              ? Text(
                  [pageLabel, if (format != null) format!].join('   ·   '),
                  style: palette.typography.label,
                  textAlign: TextAlign.center,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                )
              : Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      dateLabel,
                      style: palette.typography.body.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    if (timeLabel != null)
                      Text(timeLabel, style: palette.typography.caption),
                  ],
                ),
        ),
        if (wide && infoAction != null) button(infoAction),
        if (wide && deleteAction != null) button(deleteAction),
      ],
    );
    final dockActions = [
      ...actions,
      if (!wide && infoAction != null) infoAction,
      if (!wide && deleteAction != null) deleteAction,
    ];
    final dock = ZGlass.floating(
      key: ValueKey(wide ? 'adaptiveGalleryToolbar' : 'viewerBottomDock'),
      child: SingleChildScrollView(
        primary: false,
        scrollDirection: wide ? Axis.vertical : Axis.horizontal,
        child: Flex(
          direction: wide ? Axis.vertical : Axis.horizontal,
          mainAxisSize: MainAxisSize.min,
          children: dockActions.map(button).toList(),
        ),
      ),
    );

    const chromeInsets = EdgeInsets.fromLTRB(12, 8, 12, 12);
    return Stack(
      fit: StackFit.expand,
      children: [
        SafeArea(
          minimum: chromeInsets,
          child: LayoutBuilder(
            builder: (context, constraints) => Stack(
              children: [
                if (wide)
                  Align(
                    alignment: Alignment.topCenter,
                    child: ZReveal(
                      visible: visible,
                      offset: const Offset(0, -0.15),
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 360),
                        child: ZGlassBar(child: header),
                      ),
                    ),
                  ),
                if (dockActions.isNotEmpty)
                  Align(
                    alignment: wide
                        ? Alignment.centerRight
                        : Alignment.bottomCenter,
                    child: ZReveal(
                      visible: visible,
                      offset: wide
                          ? const Offset(0.15, 0)
                          : const Offset(0, 0.15),
                      child: ConstrainedBox(
                        constraints: BoxConstraints(
                          maxWidth: constraints.maxWidth,
                          maxHeight: wide
                              ? constraints.maxHeight * .7
                              : double.infinity,
                        ),
                        child: dock,
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
        if (!wide)
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            child: ZReveal(
              visible: visible,
              offset: Offset.zero,
              child: ColoredBox(
                key: const ValueKey('viewerDateBar'),
                color: palette.surface.withAlpha(232),
                child: SafeArea(
                  bottom: false,
                  minimum: chromeInsets.copyWith(bottom: 0),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    child: header,
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}

Future<bool?> _confirmViewerDelete(BuildContext context, String name) {
  final l10n = context.l10n;
  return showZDialog<bool>(
    context: context,
    builder: (_) => ZDialog(
      title: l10n.galleryDeleteSingleTitle,
      message: l10n.galleryDeleteSingleBody(name),
      cancelLabel: l10n.commonCancel,
      confirmLabel: l10n.commonDelete,
      isDanger: true,
    ),
  );
}
