import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';

import '../../core/settings/app_settings.dart';
import '../../core/utils/exif_helper.dart';
import '../../engine/capture/capture_controller.dart';
import '../engine/capture/camera_sequence_store.dart';
import '../protocol/camera_driver.dart';
import '../../engine/capture/interval_shooting_controller.dart';
import '../../engine/capture/exposure_settings_controller.dart';
import '../../engine/capture/movie_recording_controller.dart';
import '../../engine/capture/bracket_ports.dart';
import '../../engine/capture/camera_folder_controller.dart';
import '../../engine/capture/camera_hdr_controller.dart';
import '../../engine/capture/exposure_bracketing_controller.dart';
import '../../engine/capture/focus_stacking_controller.dart';
import '../../engine/liveview/live_view_analyzer.dart';
import '../../engine/liveview/live_view_analysis.dart';
import '../../engine/liveview/live_view_controller.dart';
import '../../engine/liveview/manual_focus_drive_controller.dart';
import '../../engine/transfer/download_manager.dart';
import '../../engine/transfer/download_queue_store.dart';
import '../../engine/transfer/keep_alive_arbiter.dart';
import '../../engine/transfer/shoot_and_transfer.dart';
import '../../engine/update/app_update_manager.dart';
import '../../l10n/l10n.dart';
import '../../protocol/camera_native_bridge.dart';
import '../../protocol/connection_recovery_controller.dart';
import '../../protocol/nikon_driver.dart';
import 'design/design.dart';
import 'screens/capture_screen.dart';
import 'screens/connect_screen.dart';
import 'screens/gallery_screen.dart';
import 'screens/picture_control_screen.dart';
import 'screens/settings_screen.dart';
import 'screens/transfer_center_screen.dart';
import 'screens/watermark_screen.dart';
import 'widgets/adaptive_layout.dart';

/// 单个导航页签定义（底部悬浮胶囊栏、平板 Rail 与大屏可展开侧栏共用）。
class _NavTab {
  final IconData icon;
  final IconData activeIcon;
  final String label;

  const _NavTab(this.icon, this.activeIcon, this.label);
}

/// Zync 主界面自适应导航壳：
/// 手机底部停靠，平板使用独立的右侧导航列。
class RootScaffold extends StatefulWidget {
  const RootScaffold({super.key});

  @override
  State<RootScaffold> createState() => _RootScaffoldState();
}

class _RootScaffoldState extends State<RootScaffold>
    with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  static const int _connectTabIndex = 0;
  static const int _captureTabIndex = 1;
  static const int _galleryTabIndex = 2;
  static const int _pictureControlTabIndex = 3;
  static const int _watermarkTabIndex = 4;
  static const int _settingsTabIndex = 5;

  /// 底栏位置 → screens 索引。拍摄台只在平板 Rail 里出现。
  static const List<int> _bottomToScreen = <int>[
    _connectTabIndex,
    _galleryTabIndex,
    _pictureControlTabIndex,
    _watermarkTabIndex,
    _settingsTabIndex,
  ];

  int _currentIndex = 0;
  bool _gallerySelecting = false;
  String? _liveViewSignature;

  late final NikonDriver _driver;
  late final DownloadManager _downloadManager;
  late final ConnectionRecoveryController _recoveryController;
  late final ShootAndTransferController _shootAndTransferController;
  late final LiveViewAnalyzer _liveViewAnalyzer;
  late final LiveViewController _liveViewController;
  late final ManualFocusDriveController _manualFocusController;
  late final CaptureController _captureController;
  late final ExposureSettingsController _exposureController;
  late final IntervalShootingController _intervalController;
  late final MovieRecordingController _movieController;
  late final ExposureBracketingController _bracketController;
  late final FocusStackingController _focusStackController;
  late final CameraHdrController _hdrController;
  late final CameraFolderController _cameraFolderController;
  late final AnimationController _tabFadeController;
  late final Animation<double> _tabFadeAnimation;
  late final Animation<double> _tabScaleAnimation;

  final GlobalKey<CaptureScreenState> _captureKey =
      GlobalKey<CaptureScreenState>();
  final GlobalKey<GalleryScreenState> _galleryKey =
      GlobalKey<GalleryScreenState>();
  final GlobalKey<PictureControlScreenState> _pictureControlKey =
      GlobalKey<PictureControlScreenState>();
  final GlobalKey<WatermarkScreenState> _watermarkKey =
      GlobalKey<WatermarkScreenState>();
  final GlobalKey<ConnectScreenState> _connectKey =
      GlobalKey<ConnectScreenState>();
  DateTime? _lastExitHintAt;
  StreamSubscription<String>? _launchActionSubscription;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _driver = NikonDriver();
    _downloadManager = DownloadManager(driver: _driver);
    _recoveryController = ConnectionRecoveryController(
      reconnect: () => _driver.reconnect(),
      restoreSession: _restoreSessionAfterReconnect,
      probe: () {
        if (_driver.lastConnectionWasUsb) {
          return Future<bool>.value(true);
        }
        final host = _driver.lastWifiHost ?? AppSettings.instance.cameraIp;
        return probeCameraPort(host, _driver.lastWifiPort);
      },
    );
    _driver.onUnexpectedDisconnect = _handleUnexpectedDisconnect;
    unawaited(_attachDownloadQueueStore());
    _shootAndTransferController = ShootAndTransferController(
      driver: _driver,
      downloadManager: _downloadManager,
    );
    _liveViewAnalyzer = LiveViewAnalyzer(settings: _analysisSettingsFromApp());
    _liveViewController = LiveViewController(
      driver: _driver,
      analysis: _liveViewAnalyzer,
      frameInterval: AppSettings.instance.liveViewFrameInterval,
    );
    _manualFocusController = ManualFocusDriveController(
      driver: _driver,
      liveView: _liveViewController,
    );
    _captureController = CaptureController(
      driver: _driver,
      liveView: _liveViewController,
      // 必须经过 ShootAndTransferController：它负责「边拍边传开关」与 RAW 过滤。
      onCaptured: _shootAndTransferController.handleCaptured,
    );
    _exposureController = ExposureSettingsController(
      driver: _driver,
      liveView: _liveViewController,
    );
    _intervalController = IntervalShootingController(
      capture: () => _captureController.capture(),
    );
    _movieController = MovieRecordingController(driver: _driver);
    _bracketController = ExposureBracketingController(
      port: ExposureSettingsBracketPort(
        driver: _driver,
        exposure: _exposureController,
        captureController: _captureController,
      ),
    );
    _focusStackController = FocusStackingController(
      port: DriverFocusStackPort(
        driver: _driver,
        captureController: _captureController,
      ),
    );
    _hdrController = CameraHdrController(
      driver: _driver,
      capture: () => _captureController.capture(),
    );
    _cameraFolderController = CameraFolderController(driver: _driver);
    _watchCaptureSequence(_intervalController, CameraSequenceKind.interval,
        () => _intervalController.isActive, () => _intervalController.capturedFiles);
    _watchCaptureSequence(_bracketController, CameraSequenceKind.exposure,
        () => _bracketController.isActive, () => _bracketController.capturedFiles);
    _watchCaptureSequence(_focusStackController, CameraSequenceKind.focus,
        () => _focusStackController.isActive, () => _focusStackController.capturedFiles);
    AppSettings.instance.addListener(_syncLiveViewSettings);
    if (Platform.isAndroid) {
      _launchActionSubscription = CameraNativeBridge.launchActions.listen(
        _handleLaunchAction,
        onError: (Object _, StackTrace __) {},
      );
    }

    _tabFadeController = AnimationController(
      vsync: this,
      duration: ZMotion.medium,
      value: 1.0,
    );
    _tabFadeAnimation = CurvedAnimation(
      parent: _tabFadeController,
      curve: ZMotion.emphasized,
    );
    _tabScaleAnimation = Tween<double>(begin: 0.985, end: 1.0).animate(
      CurvedAnimation(parent: _tabFadeController, curve: ZMotion.emphasized),
    );

    // 应用启动静默检测是否有远程新版本与外部文件导入
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        AppUpdateManager.checkOnStartup(context);
        _checkIncomingExternalFiles();
        _consumeLaunchAction();
      }
    });
  }

  /// 队列持久化：把上次没传完的任务接回来，冷启动后自动续传。
  Future<void> _attachDownloadQueueStore() async {
    try {
      final base = await getApplicationSupportDirectory();
      await _downloadManager.attachStore(DownloadQueueStore(directory: base));
    } catch (e) {
      // 持久化不可用不应影响正常传输，退化为纯内存队列。
      debugPrint('download queue persistence unavailable: $e');
    }
  }

  void _watchCaptureSequence(
    Listenable controller,
    CameraSequenceKind kind,
    bool Function() isActive,
    List<CameraFileItem> Function() captured,
  ) {
    String? camera;
    controller.addListener(() {
      if (isActive()) {
        camera ??= cameraSequenceIdentity(_driver);
        return;
      }
      final owner = camera;
      camera = null;
      if (owner != null && owner == cameraSequenceIdentity(_driver)) {
        unawaited(CameraSequenceStore.instance
            .record(owner, kind, captured())
            .catchError((Object error) => debugPrint('Capture sequence: $error')));
      }
    });
  }

  void _handleUnexpectedDisconnect() {
    _downloadManager.pauseForReconnect();
    // 关掉自动重连时只挂起队列，把恢复时机交回用户（手动连接同样会续传）。
    if (!AppSettings.instance.autoReconnectEnabled) return;
    _recoveryController.notifyUnexpectedDisconnect();
  }

  /// 重连成功后把会话现场拉回来：重启取景 + 恢复续传队列。
  Future<void> _restoreSessionAfterReconnect() async {
    // 断线时取景一定已经停了。只有在拍摄页、且设置为自动开始时才自动重启，
    // 否则用户在相册页被重连拽回取景会很突兀。
    if (_currentIndex == _captureTabIndex &&
        AppSettings.instance.liveViewAutoStart) {
      try {
        await _liveViewController.start();
      } catch (_) {}
    }
    if (AppSettings.instance.resumeTransfersAfterReconnect) {
      await _downloadManager.resumeAfterReconnect();
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      KeepAliveArbiter.instance.onForeground();
      AppUpdateManager.resumeBackgroundDownload();
      if (_driver.isConnected &&
          AppSettings.instance.resumeTransfersAfterReconnect) {
        unawaited(_downloadManager.resumeAfterReconnect());
      }
      _checkIncomingExternalFiles();
      _consumeLaunchAction();
      if (_currentIndex == _captureTabIndex) {
        _captureKey.currentState?.onTabVisible();
      }
    } else {
      if (state == AppLifecycleState.paused) {
        _downloadManager.persistQueueForBackground();
      }
      // 退到后台时相机热点可能被系统断开，先主动退出取景。
      _captureKey.currentState?.onTabHidden();
    }
  }

  Future<void> _checkIncomingExternalFiles() async {
    final paths = await CameraNativeBridge.consumeIncomingFiles();
    if (!mounted || paths.isEmpty) return;
    _onTabSelected(_pictureControlTabIndex);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _pictureControlKey.currentState?.importExternalFiles(paths);
    });
  }

  Future<void> _consumeLaunchAction() async {
    final action = await CameraNativeBridge.consumeLaunchAction();
    _handleLaunchAction(action);
  }

  void _handleLaunchAction(String? action) {
    if (!mounted || action != 'exported') return;
    final navigator = Navigator.of(context);
    if (navigator.canPop()) navigator.popUntil((route) => route.isFirst);
    _onTabSelected(_galleryTabIndex);
    final gallery = _galleryKey.currentState;
    if (gallery != null) {
      gallery.switchToExportedTab();
    } else {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _galleryKey.currentState?.switchToExportedTab();
      });
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    final launchActionSubscription = _launchActionSubscription;
    _launchActionSubscription = null;
    if (launchActionSubscription != null) {
      unawaited(launchActionSubscription.cancel().catchError((Object _) {}));
    }
    _tabFadeController.dispose();
    AppSettings.instance.removeListener(_syncLiveViewSettings);
    _intervalController.dispose();
    _movieController.dispose();
    _bracketController.dispose();
    _focusStackController.dispose();
    _manualFocusController.dispose();
    _liveViewController.dispose();
    _liveViewAnalyzer.dispose();
    _captureController.dispose();
    _exposureController.dispose();
    _shootAndTransferController.dispose();
    _downloadManager.dispose();
    _recoveryController.cancel();
    _recoveryController.dispose();
    _driver.onUnexpectedDisconnect = null;
    _driver.dispose();
    super.dispose();
  }

  LiveViewAnalysisSettings _analysisSettingsFromApp() {
    final s = AppSettings.instance;
    return LiveViewAnalysisSettings(
      focusPeaking: s.liveViewFocusPeaking,
      peakThreshold: s.liveViewPeakingThreshold,
      peakColor: s.liveViewPeakingColor,
      zebra: s.liveViewZebra,
      zebraThreshold: s.liveViewZebraThreshold,
      histogram: s.liveViewHistogram,
    );
  }

  /// 设置页改了取景相关开关后，同步给分析器与取景循环。
  ///
  /// 只在**取景相关**设置真的变了才重建：AppSettings 是全局的，
  /// 水印滑条每动一下都会通知，无差别 setState 会把整个导航壳一起拖慢。
  void _syncLiveViewSettings() {
    if (!mounted) return;
    final settings = AppSettings.instance;
    final signature = _liveViewSettingsSignature(settings);
    if (signature == _liveViewSignature) return;
    _liveViewSignature = signature;
    _liveViewAnalyzer.updateSettings(_analysisSettingsFromApp());
    _liveViewController.updateFrameInterval(settings.liveViewFrameInterval);
    setState(() {});
  }

  String _liveViewSettingsSignature(AppSettings s) => [
    s.liveViewFpsCap,
    s.liveViewAutoStart,
    s.liveViewShowFps,
    s.liveViewKeepScreenOn,
    s.liveViewGridMode,
    s.liveViewGuideLines,
    s.liveViewFocusPeaking,
    s.liveViewPeakingColor,
    s.liveViewPeakingThreshold,
    s.liveViewZebra,
    s.liveViewZebraThreshold,
    s.liveViewHistogram,
    s.liveViewAfDrive,
    s.liveViewMfStep,
  ].join('|');

  List<_NavTab> _buildNavTabs(BuildContext context) {
    final l10n = context.l10n;
    return [
      _NavTab(ZIcons.connect, ZIcons.connect, l10n.navConnect),
      _NavTab(ZIcons.capture, ZIcons.capture, l10n.navCapture),
      _NavTab(ZIcons.gallery, ZIcons.gallery, l10n.navGallery),
      _NavTab(
        ZIcons.pictureControl,
        ZIcons.pictureControl,
        l10n.navPictureControl,
      ),
      _NavTab(ZIcons.watermark, ZIcons.watermark, l10n.navWatermark),
      _NavTab(ZIcons.settings, ZIcons.settings, l10n.navSettings),
    ];
  }

  /// 切换页签的共用逻辑（底部导航与右侧导航栏一致）。
  void _onTabSelected(int index) {
    if (index == _currentIndex) return;

    // 离开拍摄台时立即退出取景，否则相机会一直保持在取景模式。
    final Future<void>? leaveCaptureFuture = _currentIndex == _captureTabIndex
        ? _captureKey.currentState?.onTabHidden()
        : null;

    if (index == _galleryTabIndex && _driver.isConnected) {
      if (leaveCaptureFuture != null) {
        unawaited(
          leaveCaptureFuture.whenComplete(() {
            if (mounted &&
                _currentIndex == _galleryTabIndex &&
                _driver.isConnected) {
              _galleryKey.currentState?.reloadFilesIfEmpty();
            }
          }),
        );
      } else {
        _galleryKey.currentState?.reloadFilesIfEmpty();
      }
    } else if (index == _pictureControlTabIndex && _driver.isConnected) {
      _pictureControlKey.currentState?.refreshCameraSlots();
    } else if (index == _captureTabIndex) {
      _captureKey.currentState?.onTabVisible();
    }

    final duration = ZMotion.of(context, ZMotion.medium);
    setState(() => _currentIndex = index);
    if (duration == Duration.zero) {
      _tabFadeController.value = 1.0;
    } else {
      _tabFadeController.duration = duration;
      _tabFadeController.forward(from: 0.0);
    }
  }

  /// 系统返回（返回键 / 返回手势）的统一入口：手机底部导航与平板右侧导航栏行为一致。
  bool _handleSystemBack() {
    final consumedByTab = switch (_currentIndex) {
      _connectTabIndex => _connectKey.currentState?.handleSystemBack() ?? false,
      _captureTabIndex => _captureKey.currentState?.handleSystemBack() ?? false,
      _galleryTabIndex => _galleryKey.currentState?.handleSystemBack() ?? false,
      _ => false,
    };
    if (consumedByTab) return true;

    if (_currentIndex != 0) {
      _onTabSelected(0);
      return true;
    }

    final now = DateTime.now();
    final confirmed =
        _lastExitHintAt != null &&
        now.difference(_lastExitHintAt!) < const Duration(seconds: 2);
    _lastExitHintAt = now;
    if (confirmed) return false;

    showZToast(
      context,
      context.l10n.exitConfirmHint,
      duration: const Duration(seconds: 2),
    );
    return true;
  }

  Widget _withSystemBackGuard(Widget child) {
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, result) {
        if (didPop) return;
        if (!_handleSystemBack()) SystemNavigator.pop();
      },
      child: child,
    );
  }

  @override
  Widget build(BuildContext context) {
    final zc = context.zc;
    final tabs = _buildNavTabs(context);

    final screens = [
      ConnectScreen(
        key: _connectKey,
        driver: _driver,
        downloadManager: _downloadManager,
        shootAndTransferController: _shootAndTransferController,
        onDisconnect: _recoveryController.cancel,
        onConnected: () {
          _recoveryController.acknowledge();
          // 用户可能关掉了自动重连、改为手动连接：队列同样要续上。
          unawaited(_downloadManager.resumeAfterReconnect());
          _galleryKey.currentState?.reloadFiles();
          _pictureControlKey.currentState?.refreshCameraSlots();
          if (mounted) setState(() {});
        },
        onNavigateToGallery:
            ({bool exportedTab = false, bool enterCollagePick = false}) {
              if (exportedTab) {
                _galleryKey.currentState?.switchToExportedTab();
              } else if (enterCollagePick) {
                _galleryKey.currentState?.enterCollageSelectionMode();
              } else {
                _galleryKey.currentState?.reloadFilesIfEmpty();
              }
              _onTabSelected(2);
            },
        onOpenWatermark:
            ({
              Uint8List? initialBytes,
              PhotoMetadata? meta,
              bool openFilter = false,
            }) {
              _onTabSelected(4);
              if (initialBytes != null && initialBytes.isNotEmpty) {
                WidgetsBinding.instance.addPostFrameCallback((_) {
                  _watermarkKey.currentState?.loadImageBytes(
                    initialBytes,
                    metadata: meta,
                  );
                  if (openFilter) _watermarkKey.currentState?.showFilterTab();
                });
              }
            },
        onOpenRecentMedia: (item, items) =>
            _galleryKey.currentState?.openExportedMedia(item, items),
        onOpenTransferCenter: () {
          Navigator.push(
            context,
            MaterialPageRoute(
              builder: (_) => TransferCenterScreen(
                manager: _downloadManager,
                recovery: _recoveryController,
              ),
            ),
          );
        },
        onOpenCapture: () => _onTabSelected(_captureTabIndex),
        // 只负责跳转；导入动作由色彩优化页自己的「导入」按钮发起。
        onImportColor: () => _onTabSelected(_pictureControlTabIndex),
      ),
      CaptureScreen(
        key: _captureKey,
        driver: _driver,
        liveViewController: _liveViewController,
        captureController: _captureController,
        exposureController: _exposureController,
        manualFocusController: _manualFocusController,
        intervalController: _intervalController,
        movieController: _movieController,
        bracketController: _bracketController,
        focusStackController: _focusStackController,
        hdrController: _hdrController,
        cameraFolder: _cameraFolderController,
        downloadManager: _downloadManager,
        onNavigateToConnect: () => _onTabSelected(_connectTabIndex),
      ),
      GalleryScreen(
        key: _galleryKey,
        onSelectionModeChanged: (selecting) {
          if (mounted && _gallerySelecting != selecting) {
            setState(() => _gallerySelecting = selecting);
          }
        },
        driver: _driver,
        downloadManager: _downloadManager,
        shootAndTransferController: _shootAndTransferController,
        onOpenWatermark:
            (
              file,
              cachedBytes, {
              bool openFilter = false,
              String? rawPath,
            }) async {
              if (cachedBytes == null || cachedBytes.isEmpty) return;
              _onTabSelected(4);
              if (openFilter) {
                WidgetsBinding.instance.addPostFrameCallback((_) {
                  _watermarkKey.currentState?.showFilterTab();
                });
              }

              void inject(Uint8List b) {
                final fallbackMeta = PhotoMetadata(
                  cameraModel: _driver.cameraModel.isNotEmpty
                      ? _driver.cameraModel
                      : 'Z 30',
                  capturedDate: file.captureDate.isNotEmpty
                      ? file.captureDateDisplay
                      : '',
                );
                if (_watermarkKey.currentState != null) {
                  _watermarkKey.currentState!.loadImageBytes(
                    b,
                    metadata: fallbackMeta,
                    rawPath: rawPath,
                  );
                } else {
                  WidgetsBinding.instance.addPostFrameCallback((_) {
                    _watermarkKey.currentState?.loadImageBytes(
                      b,
                      metadata: fallbackMeta,
                      rawPath: rawPath,
                    );
                  });
                }
              }

              inject(cachedBytes);
            },
      ),
      PictureControlScreen(key: _pictureControlKey, driver: _driver),
      WatermarkScreen(key: _watermarkKey),
      const SettingsScreen(),
    ];

    final body = FadeTransition(
      opacity: _tabFadeAnimation,
      child: ScaleTransition(
        scale: _tabScaleAnimation,
        child: IndexedStack(
          index: _currentIndex,
          children: [
            for (var i = 0; i < screens.length; i++)
              TickerMode(enabled: i == _currentIndex, child: screens[i]),
          ],
        ),
      ),
    );

    final wide = isAdaptiveWide(context);
    final media = MediaQuery.of(context);
    final bottomIndex = _bottomToScreen.indexOf(_currentIndex);
    final showBottomDock =
        !wide &&
        bottomIndex >= 0 &&
        media.viewInsets.bottom == 0 &&
        !(_currentIndex == _galleryTabIndex && _gallerySelecting);
    return _withSystemBackGuard(
      Scaffold(
        backgroundColor: zc.bg,
        resizeToAvoidBottomInset: false,
        body: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(
              child: Stack(
                fit: StackFit.expand,
                children: [
                  MediaQuery.removePadding(
                    context: context,
                    removeRight: wide,
                    child: ZDockInsets(
                      bottom: showBottomDock ? 76 + media.padding.bottom : 0,
                      child: body,
                    ),
                  ),
                  if (showBottomDock)
                    Positioned(
                      left: media.padding.left + ZSpace.md,
                      right: media.padding.right + ZSpace.md,
                      bottom: media.padding.bottom + ZSpace.md,
                      child: Align(
                        alignment: Alignment.center,
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 278),
                          child: MediaQuery.removePadding(
                            context: context,
                            removeBottom: true,
                            child: _FloatingBottomDock(
                              currentIndex: bottomIndex,
                              manager: _downloadManager,
                              tabs: [
                                for (final index in _bottomToScreen)
                                  tabs[index],
                              ],
                              onTap: (index) =>
                                  _onTabSelected(_bottomToScreen[index]),
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
            if (wide) ...[
              const VerticalDivider(width: 1),
              ColoredBox(
                color: zc.surface,
                child: SafeArea(
                  left: false,
                  child: NavigationRail(
                    key: const ValueKey('zync_right_rail'),
                    minWidth: 64,
                    backgroundColor: zc.surface,
                    useIndicator: true,
                    indicatorShape: const StadiumBorder(),
                    labelType: NavigationRailLabelType.none,
                    groupAlignment: -1,
                    scrollable: true,
                    selectedIndex: _currentIndex,
                    onDestinationSelected: (index) {
                      if (index != _currentIndex)
                        HapticFeedback.selectionClick();
                      _onTabSelected(index);
                    },
                    destinations: [
                      for (final tab in tabs)
                        NavigationRailDestination(
                          icon: Tooltip(
                            message: tab.label,
                            excludeFromSemantics: true,
                            child: _NavigationIcon(
                              tab: tab,
                              manager: _downloadManager,
                            ),
                          ),
                          label: Text(tab.label),
                        ),
                    ],
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _NavigationIcon extends StatelessWidget {
  const _NavigationIcon({
    required this.tab,
    required this.manager,
    this.selected = false,
    this.color,
  });

  final _NavTab tab;
  final DownloadManager manager;
  final bool selected;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final icon = Icon(
      selected ? tab.activeIcon : tab.icon,
      size: selected ? 22 : 20,
      color: color,
    );
    if (tab.icon != ZIcons.gallery) return icon;
    return ListenableBuilder(
      listenable: manager,
      child: icon,
      builder: (context, child) => Badge.count(
        count: manager.pendingCount,
        isLabelVisible: manager.pendingCount > 0,
        child: child,
      ),
    );
  }
}

class _FloatingBottomDock extends StatelessWidget {
  final int currentIndex;
  final List<_NavTab> tabs;
  final DownloadManager manager;
  final ValueChanged<int> onTap;

  const _FloatingBottomDock({
    required this.currentIndex,
    required this.tabs,
    required this.manager,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final zc = context.zc;
    final duration = ZMotion.of(context, ZMotion.medium);
    final count = tabs.length;
    final alignX = count > 1 ? -1.0 + (2.0 * currentIndex / (count - 1)) : 0.0;

    return ZGlass.floating(
      key: const ValueKey('zync_floating_pill_nav'),
      child: Stack(
        alignment: Alignment.center,
        children: [
          // 滑动胶囊高光指示器
          Positioned.fill(
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 5),
              child: AnimatedAlign(
                duration: duration,
                curve: ZMotion.springCurve,
                alignment: Alignment(alignX, 0),
                child: FractionallySizedBox(
                  widthFactor: 1.0 / count,
                  heightFactor: 1.0,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 2),
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        color: zc.accentContainer.withAlpha(155),
                        border: Border.all(color: zc.glassBorderTop),
                        borderRadius: ZRadius.brPill,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
          BottomNavigationBar(
            currentIndex: currentIndex,
            onTap: (index) {
              if (index != currentIndex) HapticFeedback.selectionClick();
              onTap(index);
            },
            showSelectedLabels: false,
            showUnselectedLabels: false,
            backgroundColor: ZSwatch.transparent,
            elevation: 0,
            type: BottomNavigationBarType.fixed,
            selectedItemColor: zc.accent,
            unselectedItemColor: zc.textSecondary,
            items: [
              for (final tab in tabs)
                BottomNavigationBarItem(
                  icon: _NavigationIcon(
                    tab: tab,
                    manager: manager,
                    color: zc.textSecondary,
                  ),
                  activeIcon: _NavigationIcon(
                    tab: tab,
                    manager: manager,
                    selected: true,
                    color: zc.accent,
                  ),
                  tooltip: tab.label,
                  label: switch (tab.icon) {
                    ZIcons.pictureControl => context.l10n.navColorShort,
                    ZIcons.watermark => context.l10n.navStudioShort,
                    _ => tab.label,
                  },
                ),
            ],
          ),
        ],
      ),
    );
  }
}
