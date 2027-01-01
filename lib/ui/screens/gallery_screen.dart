import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' show lerpDouble;
import 'dart:ui' as ui show Image;

import 'package:flutter/foundation.dart'
    show compute, defaultTargetPlatform, listEquals;
import 'package:flutter/gestures.dart'
    show
        Drag,
        PointerPanZoomEndEvent,
        PointerPanZoomStartEvent,
        PointerPanZoomUpdateEvent,
        PointerScrollEvent,
        PointerSignalEvent,
        VelocityTracker;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show RenderImage;
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';
import 'package:video_player/video_player.dart';

import '../../core/constants/network_config.dart';
import '../../core/constants/ptp_opcodes.dart';
import '../../core/settings/app_settings.dart';
import '../../core/utils/app_log_manager.dart';
import '../../core/utils/capture_date.dart';
import '../../core/utils/exif_helper.dart';
import '../../core/utils/lru_image_cache.dart';
import '../../core/utils/raw_preview_extractor.dart';
import '../../core/utils/raw_range_preview.dart';
import '../../core/utils/video_capture_date.dart';
import '../../engine/transfer/camera_reads.dart';
import '../../engine/capture/camera_sequence_store.dart';
import '../../engine/capture/camera_sequence_detection.dart';
import 'gallery/sequence_workspace.dart';
import 'gallery/photo_detail_controller.dart';
import '../../engine/transfer/download_plan.dart';
import '../../engine/transfer/download_manager.dart';
import '../../engine/transfer/export_history_manager.dart';
import '../../engine/transfer/shoot_and_transfer.dart';
import '../../l10n/l10n.dart';
import '../../l10n/sequence_l10n.dart';
import '../../protocol/camera_driver.dart';
import '../../protocol/camera_native_bridge.dart';
import '../../protocol/nikon_driver.dart';
import '../../protocol/ptp_ip_client.dart';
import '../design/design.dart';
import '../widgets/adaptive_layout.dart';
import 'collage_screen.dart';
import 'photo_editor_screen.dart';
import 'transfer_center_screen.dart';
import 'video_editor_screen.dart';

part 'gallery/camera_media_group.dart';
part 'gallery/gallery_sequences.dart';
part 'gallery/exported_sequences.dart';
part 'gallery/exported_media_image.dart';
part 'gallery/full_screen_local_viewer.dart';
part 'gallery/full_screen_photo_viewer.dart';
part 'gallery/gallery_cards.dart';
part 'gallery/gallery_date_sections.dart';
part 'gallery/gallery_inspector.dart';
part 'gallery/gallery_modals.dart';
part 'gallery/gallery_reflow.dart';
part 'gallery/photo_fetch_helpers.dart';
part 'gallery/viewer_chrome.dart';
part 'gallery/zoomable_photo.dart';
part 'gallery/detail_view.dart';

class GalleryScreen extends StatefulWidget {
  final CameraDriver driver;
  final ValueChanged<bool>? onSelectionModeChanged;
  final DownloadManager downloadManager;
  final ShootAndTransferController shootAndTransferController;
  final Function(
    CameraFileItem item,
    Uint8List? imageBytes, {
    bool openFilter,
    String? rawPath,
  })?
  onOpenWatermark;

  const GalleryScreen({
    super.key,
    required this.driver,
    required this.downloadManager,
    required this.shootAndTransferController,
    this.onOpenWatermark,
    this.onSelectionModeChanged,
  });

  /// 本地拼图过滤：保留所有静态照片（JPG/PNG/NEF/NRW），仅剔除视频。
  static List<ExportedMediaItem> filterLocalCollageItems(
    Iterable<ExportedMediaItem> items,
  ) => items.where((e) => !e.isVideo).toList();

  @override
  State<GalleryScreen> createState() => GalleryScreenState();
}

class GalleryScreenState extends State<GalleryScreen>
    with TickerProviderStateMixin {
  /// 合并后的相机媒体组列表
  List<CameraMediaGroup> _groups = [];
  final _sequenceStore = CameraSequenceStore.instance;
  final _expandedSequences = <String>{};
  final _checkedCadences = <String>{};
  final _cadencePreciseTimes = <String, String?>{};
  final _cadenceContinuous = <String>{};
  String? _cadenceMetadataOwner;
  Timer? _cadenceTimer;
  bool _checkingCadence = false;
  final _sequenceCovers = <CameraMediaGroup, _VisibleCameraSequence>{};
  final _sequenceFrameDays = <CameraMediaGroup, CalendarDay?>{};
  final _localSequenceCovers = <ExportedMediaItem, List<ExportedMediaItem>>{};
  final _localSequenceRaw = <ExportedMediaItem, ExportedMediaItem>{};
  final _localSequenceMetadata = <String, CameraExif?>{};
  final _expandedLocalSequences = <String>{};
  List<CameraSequence> _archivedSequences = const [];
  int _localSequenceScan = 0;
  final _cameraMetadata = Expando<CameraExif>();
  final _removedDuringLoad = <int>{};
  final _addedDuringLoad = <int, CameraFileItem>{};
  final _captureDateRepairAttempted = <String>{};
  final _transferTarget = GlobalKey();
  final _transferOrigin = GlobalKey();
  OverlayEntry? _transferFlight;

  /// 已选中的媒体组 baseName 集合
  final Set<String> _selectedBaseNames = {};
  bool _isLoading = false;
  bool _isSelectionMode = false;

  /// 本地「已导出」相册多选状态
  final Set<String> _selectedLocalFileNames = {};
  bool _isLocalSelectionMode = false;

  /// 系统返回拦截使用：当前相册是否处于多选模式。
  bool _reportedSelection = false;
  String? _inspectedCameraItem;
  String? _inspectedExport;

  bool get _showsInspector => context.zb.isTwoPane;

  bool get _usesLandscapeInspector =>
      _showsInspector &&
      MediaQuery.orientationOf(context) == Orientation.landscape;

  bool get hasActiveSelection => _isSelectionMode || _isLocalSelectionMode;

  /// 退出多选并清空勾选（相机相册与本地已导出相册一并处理）。
  void clearSelection() {
    if (!hasActiveSelection) return;
    setState(() {
      _isSelectionMode = false;
      _selectedBaseNames.clear();
      _isLocalSelectionMode = false;
      _selectedLocalFileNames.clear();
    });
  }

  /// 长按滑动多选状态
  final GlobalKey _cameraGridKey = GlobalKey();
  final GlobalKey _historyGridKey = GlobalKey();
  final _GalleryScrollController _historyScrollController =
      _GalleryScrollController();
  int? _dragStartIndex;
  bool _dragMoved = false;
  Set<int> _dragSnapshot = {};

  /// 当前选中的存储卡槽 ID (null 表示全部存储自动合并)
  int? _selectedStorageId;

  String get _cameraListCacheIdentity {
    final driver = widget.driver;
    if (driver is NikonDriver) {
      final serial = driver.deviceInfo.serialNumber.trim();
      if (serial.isNotEmpty) return '${driver.cameraModel}_$serial';
    }
    return '${driver.cameraModel}_${identityHashCode(driver)}';
  }

  /// 当前相机卡存储容量信息（GetStorageInfo 0x1005）
  CameraStorageInfo? _storageInfo;

  /// 相机卡 / 已导出各自独立记忆的缩放档位（持久化至 AppSettings）。
  late GalleryZoomTier _cameraZoomTier;
  late GalleryZoomTier _exportedZoomTier;

  GalleryZoomTier get _activeZoomTier =>
      _activeTab == 0 ? _cameraZoomTier : _exportedZoomTier;

  /// Pointer events update motion without rebuilding the screen or its slivers.
  final Map<int, Offset> _activePointers = {};
  final _pinchPaint = ValueNotifier(0);
  final _pinchWindow = ValueNotifier<(GalleryZoomTier?, int)>((null, 0));
  GalleryZoomTier? get _pinchTarget => _pinchWindow.value.$1;
  static const double _reflowWindowStep = 64.0;
  _GalleryZoomSession? _zoomSession;
  int? _pinchFrame;
  bool _isPinching = false;
  bool _pinchSettleActive = false;
  double _pinchStartDistance = 1.0;
  double _pinchStartZoom = 0.0;
  double _pinchZoom = 0.0;
  Offset _pinchStartFocal = Offset.zero;
  Offset _pinchFocal = Offset.zero;
  Offset _pinchStartMidpoint = Offset.zero;
  double _pinchProgress = 0.0;
  final _pinchRubberScale = ValueNotifier(1.0);
  double _settleStartProgress = 0.0;
  double _settleStartScale = 1.0;
  bool _settleCommit = false;
  late final AnimationController _pinchSettleController;

  bool get _zoomBusy => _isPinching || _pinchSettleActive;
  _GalleryScrollController get _activeScrollController =>
      _activeTab == 0 ? _scrollController : _historyScrollController;

  /// 相机相册首屏从左到右、从上到下波浪入场动画
  late final AnimationController _cameraEntranceController;
  bool _cameraEntranceActive = false;

  /// 当前激活的快捷筛选标签
  late _GalleryFilter _activeFilter;

  /// 顶部子视图切换: 0 = 相机照片, 1 = 历史导出 (手机相册)
  int _galleryTab = 0;
  int get _activeTab => _galleryTab;
  set _activeTab(int tab) {
    if (tab == _galleryTab) return;
    _clearGalleryZoom();
    _activePointers.clear();
    _activeScrollController.zoomOffset = null;
    _dragStartIndex = null;
    _galleryTab = tab;
    if (tab == 0) _scheduleCadenceScan();
    if (tab == 1) _scanExportedSequences();
  }

  /// 历史导出管理器
  final ExportHistoryManager _historyManager = ExportHistoryManager();
  int _exportPreviewGeneration = 0;

  Future<void> _refreshExportedPreviews() async {
    await _historyManager.refresh(silent: true);
    if (mounted) setState(() => _exportPreviewGeneration++);
  }

  /// 缩略图与原图 LRU 缓存（容量 500 / 12）
  final LruImageCache _thumbCache = LruImageCache(maxEntries: 500);
  final LruImageCache _fullCache = LruImageCache(maxEntries: 12);

  /// 同一文件的缩略图 Future 去重表
  final Map<String, Future<Uint8List>> _thumbFutures = {};

  /// 缩略图解码失败后的有限重试计数，避免坏图无限重建。
  final Map<String, int> _thumbRetryCounts = {};

  /// 缩略图重试延时（页面销毁时统一取消，避免测试/生命周期泄漏）。
  final Map<Timer, Completer<void>> _thumbRetryDelays = {};

  /// 相机会话代数：断线时自增，防止在途请求把旧 handle 的数据写回缓存。
  int _cacheEpoch = 0;

  /// 列表加载代数：新一轮加载或断线会作废上一轮仍在跑的分页请求。
  int _loadToken = 0;

  /// 当前是否已有一次完整的列表加载（含后台流式补全）在跑。
  bool _loadInProgress = false;
  int _loadEpoch = -1;

  /// 最近一次成功加载所属的相机会话代数，用于会话切换后强制刷新。
  int _lastLoadedEpoch = -1;

  /// 列表滚动控制器
  final _GalleryScrollController _scrollController = _GalleryScrollController();

  /// 后台预取让路开关
  bool _backgroundPrefetchHold = false;

  StreamSubscription<CameraConnectionState>? _connSub;
  StreamSubscription<int>? _objectRemovedSub;
  StreamSubscription<CameraFileItem>? _objectAddedSub;

  late int _appliedRevision;
  Timer? _layoutDelay;
  void _applyPreferences() {
    final prefs = AppSettings.instance;
    if (!mounted || _appliedRevision == prefs.galleryRevision) return;
    if (_zoomBusy || _activePointers.isNotEmpty || _dragStartIndex != null) {
      _layoutDelay?.cancel();
      _layoutDelay = Timer(const Duration(milliseconds: 80), _applyPreferences);
      return;
    }
    setState(() {
      _appliedRevision = prefs.galleryRevision;
      _activeFilter = _GalleryFilter.values.byName(prefs.activeFilter);
      _cameraZoomTier = GalleryZoomTier.fromIndex(prefs.cameraTier);
      _exportedZoomTier = GalleryZoomTier.fromIndex(prefs.localTier);
      _selectedBaseNames.clear();
      _selectedLocalFileNames.clear();
      _isSelectionMode = _isLocalSelectionMode = false;
    });
  }

  @override
  void initState() {
    super.initState();
    _sequenceStore.addListener(_onCameraSequencesChanged);
    _loadCameraSequences();
    _appliedRevision = AppSettings.instance.galleryRevision;
    AppSettings.instance.addListener(_applyPreferences);
    final savedFilter = AppSettings.instance.activeFilter;
    _activeFilter = _GalleryFilter.values.firstWhere(
      (f) => f.name == savedFilter,
      orElse: () => _GalleryFilter.all,
    );
    _cameraZoomTier = GalleryZoomTier.fromIndex(
      AppSettings.instance.cameraTier,
    );
    _exportedZoomTier = GalleryZoomTier.fromIndex(
      AppSettings.instance.localTier,
    );

    _pinchSettleController =
        AnimationController(
            vsync: this,
            duration: const Duration(milliseconds: 180),
          )
          ..addListener(_onPinchSettleTick)
          ..addStatusListener(_onPinchSettleStatus);

    _cameraEntranceController =
        AnimationController(
          vsync: this,
          duration: const Duration(milliseconds: 480),
        )..addStatusListener((status) {
          if (status == AnimationStatus.completed && mounted) {
            setState(() => _cameraEntranceActive = false);
          }
        });

    _scrollController.addListener(_dismissCameraEntranceOnScroll);

    _historyManager.refresh(silent: _historyManager.items.isNotEmpty);
    _historyManager.addListener(_onHistoryChanged);

    if (!widget.driver.isConnected) {
      _activeTab = 1;
    }

    final driver = widget.driver;
    if (driver is NikonDriver) {
      _objectRemovedSub = driver.onObjectRemoved.listen(
        _handleRemoteObjectRemoved,
      );
    }
    _objectAddedSub = widget.driver.onPhotoCaptured.listen(
      _handleRemoteObjectAdded,
    );

    _connSub = widget.driver.connectionStateStream.listen((state) {
      if (!mounted) return;
      AppLogManager.instance.add('[gallery] state=$state');
      if (state == CameraConnectionState.connected) {
        setState(() => _activeTab = 0);
        _loadCameraSequences();
        _loadCameraFiles();
      } else if (state == CameraConnectionState.disconnected) {
        _cacheEpoch++;
        _loadToken++;
        _loadInProgress = false;
        _lastLoadedEpoch = -1;
        _isLoading = false;
        _thumbCache.clear();
        _fullCache.clear();
        _thumbFutures.clear();
        _captureDateRepairAttempted.clear();
        setState(() {
          _groups = [];
          _storageInfo = null;
          _selectedBaseNames.clear();
          _activeTab = 1;
        });
      } else if (state == CameraConnectionState.error) {
        // 非预期掉线不一定走 disconnected（例如底层 socket 先报错）。
        // 这里必须同样作废在途加载，否则自动重连成功后会因“已有加载在跑”被跳过。
        _cacheEpoch++;
        _loadToken++;
        _loadInProgress = false;
        _lastLoadedEpoch = -1;
        _isLoading = false;
        _captureDateRepairAttempted.clear();
      }
    });

    if (widget.driver.isConnected) {
      _loadCameraFiles();
    }
  }

  void _onHistoryChanged() {
    _exportedSectionCache = null;
    if (_activeTab == 1) _scanExportedSequences();
    if (_activeFilter == _GalleryFilter.synced ||
        _activeFilter == _GalleryFilter.unsynced) {
      _cameraSectionCache = null;
    }
    if (mounted) setState(() {});
  }

  void _refresh([VoidCallback? fn]) {
    if (mounted) setState(fn ?? () {});
  }

  @override
  void dispose() {
    for (final entry in _thumbRetryDelays.entries) {
      entry.key.cancel();
      if (!entry.value.isCompleted) entry.value.complete();
    }
    _thumbRetryDelays.clear();
    _removeFlight();
    AppSettings.instance.removeListener(_applyPreferences);
    _layoutDelay?.cancel();
    _historyManager.removeListener(_onHistoryChanged);
    _sequenceStore.removeListener(_onCameraSequencesChanged);
    _cadenceTimer?.cancel();
    _scrollController.removeListener(_dismissCameraEntranceOnScroll);
    _cancelPinchFrame();
    _pinchSettleController.dispose();
    _pinchWindow.dispose();
    _pinchPaint.dispose();
    _pinchRubberScale.dispose();
    _cameraEntranceController.dispose();
    _historyScrollController.dispose();
    _objectRemovedSub?.cancel();
    _objectAddedSub?.cancel();
    _connSub?.cancel();
    _scrollController.dispose();
    super.dispose();
  }

  List<CameraFileItem> _flattenGroupItems() => _groups
      .expand(
        (g) => <CameraFileItem>[
          if (g.jpegItem != null) g.jpegItem!,
          if (g.rawItem != null) g.rawItem!,
          if (g.videoItem != null) g.videoItem!,
        ],
      )
      .toList();

  List<CameraFileItem> _mergeCurrentCameraItems(List<CameraFileItem> items) {
    final byHandle = <int, CameraFileItem>{
      for (final item in items) item.handle: item,
      ..._addedDuringLoad,
    };
    return byHandle.values.toList();
  }

  void _handleRemoteObjectRemoved(int removedHandle) {
    if (!mounted) return;
    _removedDuringLoad.add(removedHandle);
    _addedDuringLoad.remove(removedHandle);
    final currentItems = _flattenGroupItems();
    final removedItems = currentItems
        .where((e) => e.handle == removedHandle)
        .toList();
    if (removedItems.isEmpty) {
      unawaited(_removeCameraListCacheHandle(removedHandle));
      return;
    }

    for (final item in removedItems) {
      final key = cameraCacheKey(item.storageId, item.handle);
      _thumbCache.remove(key);
      _fullCache.remove(key);
      _thumbFutures.remove(key);
    }
    final remaining = currentItems
        .where((e) => e.handle != removedHandle)
        .toList();
    setState(() {
      _updateMediaGroups(remaining);
      final validBaseNames = _groups.map((g) => g.cardKey).toSet();
      _selectedBaseNames.removeWhere((name) => !validBaseNames.contains(name));
      if (_selectedBaseNames.isEmpty) _isSelectionMode = false;
    });
    unawaited(
      _writeCameraListCache(
        _cameraListCacheIdentity,
        _selectedStorageId,
        remaining,
      ),
    );
    unawaited(_refreshStorageInfo());
  }

  Future<void> _removeCameraListCacheHandle(int removedHandle) async {
    final cacheIdentity = _cameraListCacheIdentity;
    final storageId = _selectedStorageId;
    final cached = await _readCameraListCache(cacheIdentity, storageId);
    if (!mounted ||
        cacheIdentity != _cameraListCacheIdentity ||
        storageId != _selectedStorageId) {
      return;
    }
    final byHandle = <int, CameraFileItem>{
      for (final item in cached) item.handle: item,
      for (final item in _flattenGroupItems())
        if (storageId == null || item.storageId == storageId) item.handle: item,
    };
    byHandle.remove(removedHandle);
    final remaining = byHandle.values.toList();
    final cachedHandles = cached.map((item) => item.handle).toSet();
    if (remaining.length != cached.length ||
        remaining.any((item) => !cachedHandles.contains(item.handle))) {
      await _writeCameraListCache(cacheIdentity, storageId, remaining);
    }
  }

  void _handleRemoteObjectAdded(CameraFileItem item) {
    if (!mounted || !widget.driver.isConnected) return;
    if (_selectedStorageId != null && item.storageId != _selectedStorageId) {
      return;
    }
    final currentItems = _flattenGroupItems();
    final existingIndex = currentItems.indexWhere(
      (existing) =>
          existing.storageId == item.storageId &&
          existing.handle == item.handle,
    );
    if (existingIndex >= 0) return;

    final updatedItems = <CameraFileItem>[item, ...currentItems];
    if (_loadInProgress) _addedDuringLoad[item.handle] = item;
    _updateMediaGroups(updatedItems);
    setState(() {});
    unawaited(
      _writeCameraListCache(
        _cameraListCacheIdentity,
        _selectedStorageId,
        _flattenGroupItems(),
      ),
    );
    final token = _loadToken;
    unawaited(_prefetchThumbnails(<CameraFileItem>[item], token));
    unawaited(_repairCaptureDates(token, items: <CameraFileItem>[item]));
    unawaited(_refreshStorageInfo());
  }

  /// 供外部 (如 RootScaffold) 主动调用的刷新接口
  void reloadFiles() {
    if (mounted) _loadCameraFiles();
  }

  /// 标签页切换到相机相册时补漏刷新。
  ///
  /// 切换过连接（热点 ↔ STA、配对重连）后旧列表属于上一段会话，
  /// 即使 `_groups` 不为空也必须重新读卡。
  void reloadFilesIfEmpty() {
    if (!widget.driver.isConnected) return;
    if (_groups.isEmpty || _lastLoadedEpoch != _cacheEpoch) {
      _loadCameraFiles();
    }
  }

  /// 切换至手机已导出相册（已有数据立即展示，后台静默刷新避免闪烁）
  void switchToExportedTab() {
    if (!mounted) return;
    setState(() => _activeTab = 1);
    _historyManager.refresh(silent: true);
  }

  /// 切换至相机存储卡相册
  void switchToCameraTab() {
    if (mounted) {
      setState(() => _activeTab = 0);
      reloadFilesIfEmpty();
    }
  }

  /// 进入拼图选片多选模式（密集总览档位自动放回第二档以便勾选）
  void enterCollageSelectionMode() {
    if (mounted) {
      setState(() {
        if (widget.driver.isConnected && _groups.isNotEmpty) {
          _activeTab = 0;
          if (_cameraZoomTier.isDenseOverview) {
            _cameraZoomTier = GalleryZoomTier.dayCompact;
            AppSettings.instance.setCameraGalleryZoomTier(
              _cameraZoomTier.index,
            );
          }
          _isSelectionMode = true;
        } else {
          _activeTab = 1;
          if (_exportedZoomTier.isDenseOverview) {
            _exportedZoomTier = GalleryZoomTier.dayCompact;
            AppSettings.instance.setExportedGalleryZoomTier(
              _exportedZoomTier.index,
            );
          }
          _isLocalSelectionMode = true;
        }
      });
    }
  }

  /// 系统返回：优先退出长按多选模式（清空已选），返回 true 表示已消费本次返回。
  bool handleSystemBack() {
    if (_isSelectionMode) {
      setState(() {
        _isSelectionMode = false;
        _selectedBaseNames.clear();
      });
      return true;
    }
    if (_isLocalSelectionMode) {
      setState(() {
        _isLocalSelectionMode = false;
        _selectedLocalFileNames.clear();
      });
      return true;
    }
    return false;
  }

  /// 缩略图解析：内存 > 磁盘缓存(带完整 JPEG 校验) > 相机请求(原子写回磁盘)，同文件 in-flight 去重
  Future<Uint8List> _resolveThumb(CameraFileItem file) {
    final cacheKey = cameraCacheKey(file.storageId, file.handle);
    final cached = _thumbCache[cacheKey];
    if (cached != null && cached.isNotEmpty) {
      return Future.value(cached);
    }
    final inflight = _thumbFutures[cacheKey];
    if (inflight != null) return inflight;

    final future = () async {
      final epoch = _cacheEpoch;
      try {
        final disk = await _thumbCacheFile(
          file.storageId,
          file.handle,
          fileSize: file.size,
          fileName: file.fileName,
        );
        if (await disk.exists()) {
          final rawBytes = await disk.readAsBytes();
          if (epoch != _cacheEpoch) return Uint8List(0);
          final validDisk = NikonDriver.extractValidJpegSlice(rawBytes);
          if (validDisk != null && validDisk.isNotEmpty) {
            _thumbCache[cacheKey] = validDisk;
            return validDisk;
          } else {
            // 发现旧缓存或截断文件，立即清理重拉
            try {
              await disk.delete();
            } catch (_) {}
          }
        }
      } catch (_) {}

      Future<Uint8List> fetchFromCamera() async {
        Uint8List fetched;
        try {
          fetched = await CameraReads.of(widget.driver).run(
            'thumb:${file.storageId}:${file.handle}',
            () => widget.driver.getThumbnail(file.handle),
          );
        } catch (_) {
          return Uint8List(0);
        }
        if (epoch != _cacheEpoch) return Uint8List(0);
        final valid = NikonDriver.extractValidJpegSlice(fetched) ?? fetched;
        if (valid.isNotEmpty &&
            NikonDriver.extractValidJpegSlice(valid) != null) {
          return valid;
        }
        return Uint8List(0);
      }

      var validBytes = await fetchFromCamera();
      if (validBytes.isEmpty &&
          widget.driver.isConnected &&
          epoch == _cacheEpoch) {
        // 查看器的大图分块下载与缩略图共用串行 USB 会话，短暂等待后重试一次。
        await _cancelableDelay(const Duration(milliseconds: 250));
        if (!mounted || epoch != _cacheEpoch) return Uint8List(0);
        validBytes = await fetchFromCamera();
      }
      if (validBytes.isNotEmpty) {
        _thumbCache[cacheKey] = validBytes;
        try {
          final disk = await _thumbCacheFile(
            file.storageId,
            file.handle,
            fileSize: file.size,
            fileName: file.fileName,
          );
          final tmp = File('${disk.path}.tmp');
          await tmp.writeAsBytes(validBytes, flush: true);
          await tmp.rename(disk.path);
        } catch (_) {}
        return validBytes;
      }
      return Uint8List(0);
    }();

    _thumbFutures[cacheKey] = future;
    future.whenComplete(() {
      if (identical(_thumbFutures[cacheKey], future)) {
        _thumbFutures.remove(cacheKey);
      }
    });
    return future;
  }

  /// 可取消的等待：页面销毁时立即完成，避免 Timer 悬挂。
  Future<void> _cancelableDelay(Duration duration) {
    final completer = Completer<void>();
    late final Timer timer;
    timer = Timer(duration, () {
      _thumbRetryDelays.remove(timer);
      if (!completer.isCompleted) completer.complete();
    });
    _thumbRetryDelays[timer] = completer;
    return completer.future;
  }

  void _evictCorruptedThumb(CameraFileItem file, Uint8List bytes) {
    final key = cameraCacheKey(file.storageId, file.handle);
    if (!identical(_thumbCache[key], bytes)) return;
    final attempts = _thumbRetryCounts[key] ?? 0;
    if (attempts >= 2) return;
    _thumbRetryCounts[key] = attempts + 1;
    final epoch = _cacheEpoch;
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted || epoch != _cacheEpoch) return;
      final pending = _thumbFutures[key];
      if (pending != null) await pending;
      if (!mounted || epoch != _cacheEpoch) return;
      try {
        final disk = await _thumbCacheFile(
          file.storageId,
          file.handle,
          fileSize: file.size,
          fileName: file.fileName,
        );
        if (await disk.exists()) await disk.delete();
      } catch (_) {}
      if (!mounted || epoch != _cacheEpoch) return;
      if (widget.driver case final NikonDriver driver) {
        driver.invalidateThumbnail(file.handle);
      }
      setState(() => _thumbCache.remove(key));
    });
  }

  /// 后台低速预取缩略图：先磁盘后相机，让滚动到哪都秒显。
  ///
  /// 只预取最近的一段；整卡几千张全部预取会让相机持续读卡（存储卡指示灯长亮闪烁）
  /// 并拖慢进入相册的速度，更靠前的照片滚动到可见区域时再按需拉取。
  Future<void> _prefetchThumbnails(
    List<CameraFileItem> items,
    int token,
  ) async {
    bool active() =>
        mounted && token == _loadToken && widget.driver.isConnected;
    const maxPrefetch = 96;
    await _cancelableDelay(const Duration(milliseconds: 300));
    for (final item in items.take(maxPrefetch)) {
      if (!active()) return;
      while ((_backgroundPrefetchHold || (_activeTab == 0 && _zoomBusy)) &&
          active()) {
        await _cancelableDelay(const Duration(milliseconds: 150));
      }
      if (!active()) return;
      if (item.isFolder ||
          _thumbCache.containsKey(
            cameraCacheKey(item.storageId, item.handle),
          )) {
        continue;
      }
      try {
        await _resolveThumb(item);
      } catch (_) {}
      if (!mounted) return;
      await _cancelableDelay(const Duration(milliseconds: 40));
    }
  }

  void _updateMediaGroups(List<CameraFileItem> items) {
    final groupMap = <String, CameraMediaGroup>{};
    final orderList = <String>[];

    for (final item in items) {
      final dotIdx = item.fileName.lastIndexOf('.');
      final baseName = dotIdx != -1
          ? item.fileName.substring(0, dotIdx)
          : item.fileName;
      final ext = dotIdx != -1
          ? item.fileName.substring(dotIdx + 1).toUpperCase()
          : '';
      final isVid = item.isVideo || ext == 'MOV' || ext == 'MP4';

      final key = '${item.storageId}:$baseName:${isVid ? 1 : 0}';

      if (!groupMap.containsKey(key)) {
        groupMap[key] = CameraMediaGroup(baseName: baseName);
        orderList.add(key);
      }

      final g = groupMap[key]!;
      if (isVid) {
        g.videoItem = item;
      } else if (item.isRaw || ext == 'NEF' || ext == 'NRW') {
        g.rawItem = item;
      } else {
        g.jpegItem = item;
      }
    }

    final dates = {
      for (final group in groupMap.values)
        group: captureDateSortKey(group.captureDate) ?? '',
    };
    _groups = orderList.map((k) => groupMap[k]!).toList()
      ..sort((a, b) {
        final byTime = dates[b]!.compareTo(dates[a]!);
        if (byTime != 0) return byTime;
        final byHandle = b.primaryItem.handle.compareTo(a.primaryItem.handle);
        if (byHandle != 0) return byHandle;
        return b.baseName.compareTo(a.baseName);
      });
    _scheduleCadenceScan();
  }

  /// 串行读取当前卡槽（或全部卡槽汇总）的存储容量信息。
  Future<void> _loadStorageInfo(int token) async {
    final driver = widget.driver;
    if (!driver.isConnected) return;
    final ids = _selectedStorageId != null
        ? <int>[_selectedStorageId!]
        : (driver.availableStorageIds.isNotEmpty
              ? driver.availableStorageIds
              : await driver.listStorageIds());
    if (!mounted || token != _loadToken || !driver.isConnected) return;

    var totalMax = 0;
    var totalFree = 0;
    var totalImages = 0;
    var validCount = 0;
    CameraStorageInfo? single;

    for (final id in ids) {
      if (!mounted || token != _loadToken || !driver.isConnected) return;
      final info = await driver.getStorageInfo(id);
      if (info != null && info.hasValidCapacity) {
        single = info;
        totalMax += info.maxCapacityBytes;
        totalFree += info.freeSpaceBytes;
        if (info.freeSpaceInImages > 0) {
          totalImages += info.freeSpaceInImages;
        }
        validCount++;
      }
    }
    if (!mounted || token != _loadToken) return;
    final merged = validCount == 0
        ? null
        : (validCount == 1
              ? single
              : CameraStorageInfo(
                  storageId: _selectedStorageId ?? 0,
                  maxCapacityBytes: totalMax,
                  freeSpaceBytes: totalFree,
                  freeSpaceInImages: totalImages,
                ));
    setState(() => _storageInfo = merged);
  }

  /// 删除对象后静默刷新存储卡剩余空间。
  Future<void> _refreshStorageInfo() async {
    if (!mounted || !widget.driver.isConnected || _loadInProgress) return;
    await _loadStorageInfo(_loadToken);
  }

  /// 根据当前快捷筛选胶囊过滤媒体组
  List<CameraMediaGroup> get _filteredGroups {
    return _groups.where((g) {
      final isSynced = _historyManager.isExported(g.baseName);
      return switch (_activeFilter) {
        _GalleryFilter.all => true,
        _GalleryFilter.unsynced => !isSynced,
        _GalleryFilter.synced => isSynced,
        _GalleryFilter.jpg => g.isJpegOnly,
        _GalleryFilter.raw => g.isRawOnly,
        _GalleryFilter.jpgRaw => g.isRawAndJpeg,
        _GalleryFilter.mp4 => g.isVideo,
      };
    }).toList();
  }

  _GallerySectionCache<CameraMediaGroup>? _cameraSectionCache;
  _GallerySectionCache<ExportedMediaItem>? _exportedSectionCache;
  List<CameraMediaGroup>? _cachedCameraGroups;
  _GalleryFilter? _cachedCameraFilter;

  _GallerySectionCache<CameraMediaGroup> get _cameraGalleryData {
    if (_cameraSectionCache == null ||
        !identical(_cachedCameraGroups, _groups) ||
        _cachedCameraFilter != _activeFilter) {
      _cachedCameraGroups = _groups;
      _cachedCameraFilter = _activeFilter;
      _cameraSectionCache = _GallerySectionCache(
        _foldCameraSequences(_filteredGroups),
        (g) => _sequenceFrameDays.containsKey(g)
            ? _sequenceFrameDays[g]
            : parseCaptureDateDay(g.captureDate),
      );
    }
    return _cameraSectionCache!;
  }

  _GallerySectionCache<ExportedMediaItem> get _exportedGalleryData =>
      _exportedSectionCache ??= _GallerySectionCache(
        _foldExportedSequences(
          _historyManager.items.toList()..sort(ExportedMediaItem.newestFirst),
        ),
        (item) => CalendarDay.fromDateTime(item.galleryTime),
      );

  List<GalleryDateSection<CameraMediaGroup>> get _cameraSections =>
      _cameraGalleryData.sectionsFor(_cameraZoomTier);

  List<GalleryDateSection<ExportedMediaItem>> get _exportedSections =>
      _exportedGalleryData.sectionsFor(_exportedZoomTier);

  void _dismissCameraEntranceOnScroll() {
    if (_cameraEntranceActive &&
        _scrollController.hasClients &&
        _scrollController.offset > 12) {
      _cameraEntranceController.stop();
      setState(() => _cameraEntranceActive = false);
    }
  }

  void _triggerCameraEntranceAnimation() {
    if (!mounted) return;
    if (ZMotion.isDisabled(context)) return;
    _cameraEntranceActive = true;
    _cameraEntranceController.forward(from: 0.0);
  }

  void _setActiveZoomTier(GalleryZoomTier tier) {
    if (_activeTab == 0) {
      _cameraZoomTier = tier;
      AppSettings.instance.setCameraGalleryZoomTier(tier.index);
      if (tier.isDenseOverview) {
        _isSelectionMode = false;
        _selectedBaseNames.clear();
      }
    } else {
      _exportedZoomTier = tier;
      AppSettings.instance.setExportedGalleryZoomTier(tier.index);
      if (tier.isDenseOverview) {
        _isLocalSelectionMode = false;
        _selectedLocalFileNames.clear();
      }
    }
  }

  _GalleryZoomSession? _createZoomSession(
    Size size,
    Offset focal, {
    int? tappedIndex,
  }) {
    final controller = _activeScrollController;
    if (!controller.hasClients || size.isEmpty) return null;
    final isCamera = _activeTab == 0;
    final data = isCamera ? _cameraGalleryData : _exportedGalleryData;
    final layouts = <GalleryZoomTier, _GalleryReflowLayout>{};
    _GalleryReflowLayout layoutFor(GalleryZoomTier tier) => layouts.putIfAbsent(
      tier,
      () => _GalleryReflowLayout(
        tier,
        size.width,
        _gridPaddingFor(tier, isCamera: isCamera),
        data.sectionsFor(tier).map((s) => s.items.length).toList(),
      ),
    );

    final layout = layoutFor(_activeZoomTier);
    final scroll = layout.clampScroll(controller.offset, size.height);
    final anchor = tappedIndex ?? layout.closestItem(focal + Offset(0, scroll));
    final rect = anchor == null ? null : layout.itemRect(anchor);
    final fraction = rect == null || rect.height <= 0 || tappedIndex != null
        ? 0.5
        : ((focal.dy + scroll - rect.top) / rect.height).clamp(0.0, 1.0);
    final offset = rect == null || tappedIndex != null
        ? 0.0
        : rect.top + rect.height * fraction - scroll - focal.dy;
    return _GalleryZoomSession(
      source: data,
      size: size,
      layoutFor: layoutFor,
      baseScroll: scroll,
      startFocalY: focal.dy,
      anchor: anchor,
      anchorFractionY: fraction,
      anchorFocalOffsetY: offset,
    );
  }

  bool _isCurrentZoomSession(_GalleryZoomSession session) => identical(
    session.source,
    _activeTab == 0 ? _cameraGalleryData : _exportedGalleryData,
  );

  void _clearGalleryZoom() {
    _cancelPinchFrame();
    _pinchSettleController.stop();
    _isPinching = false;
    _pinchSettleActive = false;
    _zoomSession = null;
    _pinchWindow.value = (null, 0);
    _pinchProgress = 0.0;
    _pinchRubberScale.value = 1.0;
    _pinchPaint.value++;
  }

  void _handleGalleryPointerDown(PointerDownEvent event) {
    _activePointers[event.pointer] = event.localPosition;
    if (_activePointers.length == 2) _beginPinch();
  }

  void _handleGalleryPointerMove(PointerMoveEvent event) {
    if (!_activePointers.containsKey(event.pointer)) return;
    _activePointers[event.pointer] = event.localPosition;
    if (_isPinching) {
      if (_activePointers.keys.take(2).contains(event.pointer)) {
        _pinchFrame ??= SchedulerBinding.instance.scheduleFrameCallback((_) {
          _pinchFrame = null;
          _updatePinch();
        });
      }
    } else if (!_pinchSettleActive && _activePointers.length == 1) {
      _updateDragSelect(event.position);
    }
  }

  void _handleGalleryPointerUp(PointerEvent event) {
    final tracked = _activePointers.keys.take(2).contains(event.pointer);
    if (_isPinching && tracked && _pinchFrame != null) {
      _cancelPinchFrame();
      if (event is! PointerCancelEvent) _updatePinch();
    }
    if (_activePointers.remove(event.pointer) == null) return;
    if (_isPinching) {
      if (_activePointers.length < 2 ||
          (tracked && event is PointerCancelEvent)) {
        _endPinch(cancelled: event is PointerCancelEvent);
      } else if (tracked) {
        _rebasePinch();
      }
    } else {
      _endDragSelect();
    }
  }

  void _cancelPinchFrame() {
    final callback = _pinchFrame;
    if (callback == null) return;
    SchedulerBinding.instance.cancelFrameCallbackWithId(callback);
    _pinchFrame = null;
  }

  (double distance, Offset midpoint) _pinchPair() {
    final points = _activePointers.values.iterator..moveNext();
    final first = points.current;
    points.moveNext();
    final second = points.current;
    return (
      (first - second).distance.clamp(12.0, 2400.0),
      (first + second) / 2,
    );
  }

  void _rebasePinch() {
    final (distance, midpoint) = _pinchPair();
    _pinchStartDistance = distance;
    _pinchStartMidpoint = midpoint;
    _pinchStartFocal = _pinchFocal;
    _pinchStartZoom = _pinchZoom;
  }

  void _beginPinch() {
    final box = (_activeTab == 0 ? _cameraGridKey : _historyGridKey)
        .currentContext
        ?.findRenderObject();
    if (box is! RenderBox || !box.hasSize) return;
    final (_, midpoint) = _pinchPair();
    final previous = _zoomSession;
    final continuing =
        _pinchSettleActive &&
        previous != null &&
        previous.size == box.size &&
        _isCurrentZoomSession(previous);
    if (continuing) {
      _pinchSettleController.stop();
    } else {
      _clearGalleryZoom();
      if (_activeScrollController.hasClients &&
          _activeScrollController.position.hasContentDimensions) {
        final position = _activeScrollController.position;
        position.jumpTo(
          position.pixels.clamp(
            position.minScrollExtent,
            position.maxScrollExtent,
          ),
        );
      }
      _zoomSession = _createZoomSession(box.size, midpoint);
      if (_zoomSession == null) return;
      _pinchFocal = midpoint;
      _pinchZoom = _activeZoomTier.index.toDouble();
    }
    _rebasePinch();
    _dragStartIndex = null;
    _dragMoved = false;
    _dragSnapshot = {};
    if (_cameraEntranceActive) _cameraEntranceController.stop();
    setState(() {
      _cameraEntranceActive = false;
      _isPinching = true;
      _pinchSettleActive = false;
    });
  }

  // Equal distance ratios make the two directions reversible and carry excess
  // finger travel into the next tier instead of losing it at each boundary.
  static final double _pinchLogStep = -math.log(0.62);
  static const double _pinchCommitThreshold = 0.42;

  void _updatePinch() {
    final session = _zoomSession!;
    final box = (_activeTab == 0 ? _cameraGridKey : _historyGridKey)
        .currentContext
        ?.findRenderObject();
    if (box is! RenderBox ||
        !box.hasSize ||
        box.size != session.size ||
        !_isCurrentZoomSession(session)) {
      setState(_clearGalleryZoom);
      return;
    }
    final (distance, midpoint) = _pinchPair();
    _pinchZoom =
        _pinchStartZoom -
        math.log(distance / _pinchStartDistance) / _pinchLogStep;
    final delta = midpoint - _pinchStartMidpoint;
    _pinchFocal = _pinchStartFocal + delta;

    final current = _activeZoomTier;
    final highest = GalleryZoomTier.values.length - 1;
    final bounded = _pinchZoom.clamp(0.0, highest.toDouble());
    final previousTarget = _pinchTarget;
    // A tap from the year overview spans two tiers. Keep that same path if
    // a pinch picks up the animation before it lands.
    final tapPath =
        previousTarget != null &&
        (previousTarget.index - current.index).abs() > 1 &&
        bounded < current.index &&
        bounded > previousTarget.index;
    final crossed = tapPath
        ? current.index
        : (bounded >= current.index ? bounded.floor() : bounded.ceil());
    if (crossed != current.index) {
      _commitGalleryZoom(GalleryZoomTier.values[crossed]);
      HapticFeedback.selectionClick();
    }
    final base = _activeZoomTier.index;
    final difference = bounded - base;
    final target = tapPath
        ? previousTarget
        : difference.abs() < 0.005
        ? null
        : GalleryZoomTier.values[base + difference.sign.toInt()];
    _pinchProgress = target == null
        ? 0.0
        : difference.abs() / (target.index - base).abs();
    final overshoot = _pinchZoom - bounded;
    _pinchRubberScale.value = 1.0 - 0.09 * overshoot / (overshoot.abs() + 0.65);
    _updatePinchWindow(target);
    _pinchPaint.value++;
  }

  void _updatePinchWindow(GalleryZoomTier? target) {
    final session = _zoomSession!;
    final band = target == null
        ? 0
        : (session.scrollFor(target, _pinchFocal.dy) / _reflowWindowStep)
              .floor();
    _pinchWindow.value = (target, band);
  }

  void _commitGalleryZoom(GalleryZoomTier target) {
    final session = _zoomSession!;
    final offset = session.scrollFor(target, _pinchFocal.dy);
    _activeScrollController.zoomOffset = offset;
    session.baseScroll = offset;
    setState(() => _setActiveZoomTier(target));
  }

  void _endPinch({required bool cancelled}) {
    final target = _pinchTarget;
    final shouldCommit =
        !cancelled && target != null && _pinchProgress >= _pinchCommitThreshold;
    final hasMotion = target != null || _pinchRubberScale.value != 1.0;
    if (shouldCommit) HapticFeedback.selectionClick();
    if (ZMotion.isDisabled(context) || !hasMotion) {
      _finishGalleryZoom(shouldCommit);
      return;
    }
    final remaining = shouldCommit ? 1.0 - _pinchProgress : _pinchProgress;
    _startPinchSettle(
      commit: shouldCommit,
      duration: Duration(milliseconds: (105 + 90 * remaining).round()),
    );
  }

  void _startPinchSettle({required bool commit, required Duration duration}) {
    _settleCommit = commit;
    _settleStartProgress = _pinchProgress;
    _settleStartScale = _pinchRubberScale.value;
    final wasBusy = _zoomBusy;
    _isPinching = false;
    _pinchSettleActive = true;
    if (!wasBusy) setState(() {});
    _pinchSettleController.duration = duration;
    _pinchSettleController.forward(from: 0);
  }

  void _onPinchSettleTick() {
    if (!_pinchSettleActive) return;
    final t = Curves.easeOutCubic.transform(_pinchSettleController.value);
    _pinchProgress = lerpDouble(
      _settleStartProgress,
      _settleCommit ? 1 : 0,
      t,
    )!;
    _pinchRubberScale.value = lerpDouble(_settleStartScale, 1, t)!;
    final base = _activeZoomTier.index;
    final target = _pinchTarget?.index ?? base;
    final rubber = 1 - _pinchRubberScale.value;
    _pinchZoom =
        base +
        (target - base) * _pinchProgress +
        0.65 * rubber / (0.09 - rubber.abs());
    _pinchPaint.value++;
  }

  void _onPinchSettleStatus(AnimationStatus status) {
    if (status == AnimationStatus.completed && _pinchSettleActive) {
      _finishGalleryZoom(_settleCommit);
    }
  }

  void _finishGalleryZoom(bool commit) {
    final target = _pinchTarget;
    final session = _zoomSession;
    if (commit &&
        target != null &&
        session != null &&
        _isCurrentZoomSession(session)) {
      _commitGalleryZoom(target);
    }
    setState(_clearGalleryZoom);
  }

  /// Tap an overview tile to return to the compact day grid at that photo.
  void _zoomToDayCompactAt(
    int flatIndex,
    double viewportWidth,
    double viewportHeight,
  ) {
    if (_zoomBusy) return;
    final focal = Offset(viewportWidth / 2, viewportHeight * 0.25);
    _zoomSession = _createZoomSession(
      Size(viewportWidth, viewportHeight),
      focal,
      tappedIndex: flatIndex,
    );
    if (_zoomSession == null) return;
    HapticFeedback.selectionClick();
    _pinchFocal = focal;
    _pinchProgress = 0.0;
    _pinchZoom = _activeZoomTier.index.toDouble();
    _updatePinchWindow(GalleryZoomTier.dayCompact);
    if (ZMotion.isDisabled(context)) {
      _finishGalleryZoom(true);
    } else {
      _startPinchSettle(
        commit: true,
        duration: const Duration(milliseconds: 220),
      );
    }
  }

  /// 计算已选媒体组的总大小文本
  String _getSelectedTotalSize() {
    if (_selectedBaseNames.isEmpty) return '0 KB';
    int totalBytes = 0;
    for (final g in _groups) {
      if (_selectedBaseNames.contains(g.cardKey)) {
        totalBytes += g.totalBytes;
      }
    }
    if (totalBytes >= 1024 * 1024 * 1024) {
      return '${(totalBytes / (1024 * 1024 * 1024)).toStringAsFixed(1)} GB';
    }
    if (totalBytes >= 1024 * 1024) {
      return '${(totalBytes / (1024 * 1024)).toStringAsFixed(1)} MB';
    }
    return '${(totalBytes / 1024).toStringAsFixed(1)} KB';
  }

  /// 超快渐进式文件列表加载算法
  Future<void> _loadCameraFiles({
    bool forceRefresh = false,
    bool storageChanged = false,
  }) async {
    if (!widget.driver.isConnected) {
      AppLogManager.instance.add('[gallery] load skipped: not connected');
      return;
    }

    // connected 事件在 GetDeviceInfo 之前就已发出；STA 首次配对期间相机只开放
    // 配对操作，此时读卡会占用连接并把加载状态卡住，拖垮配对后的正常刷新。
    final driver = widget.driver;
    if (driver is NikonDriver) {
      await driver.sessionInfoReady.timeout(
        const Duration(seconds: 20),
        onTimeout: () {},
      );
      if (!mounted || !driver.isConnected) {
        AppLogManager.instance.add('[gallery] load aborted: disconnected');
        return;
      }
      // 只有明确知道是受限配对会话时才跳过；设备信息迟迟未就绪时宁可尝试读卡，
      // 也不能把相册永久卡在空白状态。
      if (driver.isRestrictedPairingSession) {
        AppLogManager.instance.add(
          '[gallery] load skipped: restricted pairing',
        );
        return;
      }
    }

    // 同一会话内重复的触发（initState / 连接事件 / 工作台回调）只跑一次，
    // 否则会对整张卡做多轮 GetObjectInfo，相机的存储卡灯会一直闪。
    // 手动刷新允许取代当前扫描任务，列表快照和缩略图缓存仍可复用。
    if (!forceRefresh &&
        !storageChanged &&
        _loadInProgress &&
        _loadEpoch == _cacheEpoch) {
      AppLogManager.instance.add('[gallery] load skipped: already running');
      return;
    }

    if (storageChanged) {
      _cacheEpoch++;
    }

    final token = ++_loadToken;
    _removedDuringLoad.clear();
    _addedDuringLoad.clear();
    _loadInProgress = true;
    _loadEpoch = _cacheEpoch;
    if (mounted) setState(() => _isLoading = true);
    AppLogManager.instance.add(
      '[gallery] load start epoch=$_cacheEpoch force=$forceRefresh '
      'storage=${_selectedStorageId ?? 'all'}',
    );

    var streaming = false;
    try {
      final handles = await driver.listObjectHandles(_selectedStorageId);
      if (!mounted || token != _loadToken) return;
      AppLogManager.instance.add('[gallery] handles=${handles.length}');
      await _loadStorageInfo(token);
      if (!mounted || token != _loadToken) return;
      final reversedHandles = handles.reversed.toList();

      if (reversedHandles.isEmpty) {
        final capturedItems = _addedDuringLoad.values
            .where((item) => !_removedDuringLoad.contains(item.handle))
            .toList();
        final capturedHandles = capturedItems
            .map((item) => item.handle)
            .toSet();
        for (final stale in _flattenGroupItems().where(
          (item) => !capturedHandles.contains(item.handle),
        )) {
          final key = cameraCacheKey(stale.storageId, stale.handle);
          _thumbFutures.remove(key);
          _thumbCache.remove(key);
          _fullCache.remove(key);
        }
        if (mounted && token == _loadToken) {
          setState(() {
            _updateMediaGroups(capturedItems);
            _selectedBaseNames.clear();
            _isSelectionMode = false;
          });
        }
        unawaited(
          _finishCameraList(
            capturedItems,
            token,
            backgroundItems: capturedItems,
          ),
        );
        return;
      }

      // 刷新只需重新枚举对象句柄。复用列表快照和当前会话内刚拍摄的条目，
      // 后续只为新句柄读取 ObjectInfo，避免每次刷新都重新读取整张卡。
      final persistedItems = await _readCameraListCache(
        _cameraListCacheIdentity,
        _selectedStorageId,
      );
      final currentItems =
          (_lastLoadedEpoch == _cacheEpoch
                  ? _flattenGroupItems()
                  : const <CameraFileItem>[])
              .where(
                (item) =>
                    _selectedStorageId == null ||
                    item.storageId == _selectedStorageId,
              )
              .toList();
      final cachedByHandle = <int, CameraFileItem>{
        for (final item in persistedItems) item.handle: item,
        for (final item in currentItems) item.handle: item,
      };
      if (!mounted || token != _loadToken) return;
      final knownItems = <CameraFileItem>[];
      final missingHandles = <int>[];
      final liveHandles = reversedHandles.toSet();
      for (final stale in cachedByHandle.values.where(
        (item) => !liveHandles.contains(item.handle),
      )) {
        final key = cameraCacheKey(stale.storageId, stale.handle);
        _thumbCache.remove(key);
        _fullCache.remove(key);
        _thumbFutures.remove(key);
      }
      for (final h in reversedHandles) {
        final c = cachedByHandle[h];
        if (c != null) {
          knownItems.add(c);
        } else {
          missingHandles.add(h);
        }
      }

      final firstItems = <CameraFileItem>[];
      final addedItems = <CameraFileItem>[];
      if (knownItems.isNotEmpty) {
        firstItems.addAll(knownItems);
      } else {
        for (final h in missingHandles.take(12)) {
          if (!mounted || token != _loadToken) return;
          try {
            final info = await widget.driver.getObjectInfo(h);
            if (info != null && !info.isFolder) {
              firstItems.add(info);
              addedItems.add(info);
            }
          } catch (_) {}
        }
      }

      if (!mounted || token != _loadToken) return;
      final visibleItems = _mergeCurrentCameraItems(firstItems)
        ..removeWhere((item) => _removedDuringLoad.contains(item.handle));
      final hadGroups = _groups.isNotEmpty;
      _updateMediaGroups(visibleItems);
      if (_groups.isNotEmpty) _lastLoadedEpoch = _cacheEpoch;
      final shouldAnimateEntrance =
          (!hadGroups || storageChanged) && _groups.isNotEmpty;
      AppLogManager.instance.add(
        '[gallery] groups=${_groups.length} (first=${visibleItems.length})',
      );

      if (mounted) {
        setState(() {
          _isLoading = false;
          final validBaseNames = _groups.map((g) => g.cardKey).toSet();
          _selectedBaseNames.removeWhere(
            (name) => !validBaseNames.contains(name),
          );
          if (_selectedBaseNames.isEmpty) _isSelectionMode = false;
        });
        if (shouldAnimateEntrance) {
          _triggerCameraEntranceAnimation();
        }
      }

      final remaining = knownItems.isNotEmpty
          ? missingHandles
          : missingHandles.skip(12).toList();
      if (remaining.isNotEmpty) {
        streaming = true;
        _streamLoadRemaining(remaining, visibleItems, addedItems, token);
      } else {
        unawaited(
          _finishCameraList(visibleItems, token, backgroundItems: addedItems),
        );
      }
    } catch (e) {
      if (mounted && token == _loadToken) {
        showZToast(
          context,
          context.l10n.galleryLoadFailedToast('$e'),
          tone: ZStatusTone.danger,
        );
      }
    } finally {
      if (mounted && token == _loadToken) {
        setState(() => _isLoading = false);
      }
      if (!streaming && token == _loadToken) {
        _loadInProgress = false;
      }
    }
  }

  Future<void> _finishCameraList(
    List<CameraFileItem> items,
    int token, {
    List<CameraFileItem>? backgroundItems,
  }) async {
    final latestItems = _mergeCurrentCameraItems(items)
      ..removeWhere((item) => _removedDuringLoad.contains(item.handle));
    final cacheWrite = _writeCameraListCache(
      _cameraListCacheIdentity,
      _selectedStorageId,
      latestItems,
    );
    if (!mounted || token != _loadToken || latestItems.isEmpty) {
      await cacheWrite;
      return;
    }
    final liveItemKeys = latestItems
        .map((item) => cameraCacheKey(item.storageId, item.handle))
        .toSet();
    final itemsForBackgroundWork = (backgroundItems ?? latestItems)
        .where(
          (item) => liveItemKeys.contains(
            cameraCacheKey(item.storageId, item.handle),
          ),
        )
        .toList();
    if (itemsForBackgroundWork.isNotEmpty) {
      unawaited(_prefetchThumbnails(itemsForBackgroundWork, token));
    }
    unawaited(
      _repairCaptureDates(
        token,
        items: itemsForBackgroundWork.isEmpty ? null : itemsForBackgroundWork,
      ),
    );
    await cacheWrite;
  }

  bool get _holdDateUpdates =>
      _backgroundPrefetchHold ||
      _zoomBusy ||
      _activePointers.isNotEmpty ||
      _dragStartIndex != null ||
      _scrollController.positions.any(
        (position) => position.isScrollingNotifier.value,
      );

  Future<void> _repairCaptureDates(
    int token, {
    List<CameraFileItem>? items,
  }) async {
    final driver = widget.driver;
    final storage = _selectedStorageId;
    bool active() =>
        mounted &&
        token == _loadToken &&
        storage == _selectedStorageId &&
        driver.isConnected;
    final itemHandles = items?.map((item) => item.handle).toSet();
    final pending = _groups.where((group) {
      if (group.captureDate.isNotEmpty) return false;
      final groupItems = <CameraFileItem?>[
        group.jpegItem,
        group.rawItem,
        group.videoItem,
      ].whereType<CameraFileItem>().toList();
      if (groupItems.every(
        (item) => _captureDateRepairAttempted.contains(
          cameraCacheKey(item.storageId, item.handle),
        ),
      )) {
        return false;
      }
      if (itemHandles == null) return true;
      return groupItems.any((item) => itemHandles.contains(item.handle));
    }).toList();
    if (pending.isEmpty) return;
    // Let visible thumbnails populate the memory cache first.
    await _cancelableDelay(const Duration(milliseconds: 220));
    var dirty = false;
    var saved = 0;
    for (var i = 0; i < pending.length && active(); i++) {
      while (active() && _holdDateUpdates) {
        await _cancelableDelay(const Duration(milliseconds: 150));
      }
      if (!active()) return;
      final group = pending[i];
      for (final item in <CameraFileItem?>[
        group.jpegItem,
        group.rawItem,
        group.videoItem,
      ].whereType<CameraFileItem>()) {
        _captureDateRepairAttempted.add(
          cameraCacheKey(item.storageId, item.handle),
        );
      }
      if (group.isVideo) {
        final video = group.videoItem;
        if (video != null &&
            !_removedDuringLoad.contains(video.handle) &&
            video.size > 0) {
          final videoDate = await _readCameraVideoCaptureDate(
            driver,
            video,
            active,
            background: true,
          );
          if (!active()) return;
          if (videoDate != null && video.restoreExifDate(videoDate)) {
            dirty = true;
          }
        }
      } else {
        for (final item in [
          group.jpegItem,
          group.rawItem,
        ].whereType<CameraFileItem>()) {
          if (!active() || group.captureDate.isNotEmpty) break;
          if (_removedDuringLoad.contains(item.handle)) continue;
          final key = cameraCacheKey(item.storageId, item.handle);
          final bytes = _fullCache[key] ?? _thumbCache[key];
          CameraExif? exif = bytes == null
              ? null
              : await CameraExif.fromBytes(bytes);
          if (exif == null || exif.date.isEmpty) {
            exif = await _readCameraExif(
              driver,
              item,
              active,
              background: true,
            );
          }
          if (!active()) return;
          if (exif != null) {
            _cameraMetadata[item] = exif;
            if (item.restoreExifDate(exif.date)) dirty = true;
          }
        }
      }
      final last = i == pending.length - 1;
      if (dirty && (last || i == 0 || i % 12 == 0)) {
        while (active() && _holdDateUpdates) {
          await _cancelableDelay(const Duration(milliseconds: 150));
        }
        if (!active()) return;
        _refresh(() => _updateMediaGroups(_flattenGroupItems()));
        dirty = false;
        saved++;
      }
      if (saved > 0 && (last || saved >= 5)) {
        await _writeCameraListCache(
          _cameraListCacheIdentity,
          storage,
          _flattenGroupItems(),
        );
        saved = 0;
      }
      if (!last && active()) {
        await _cancelableDelay(const Duration(milliseconds: 45));
      }
    }
  }

  /// 后台平滑分批流式追加加载，完成后持久化列表并预取缩略图
  void _streamLoadRemaining(
    List<int> handles,
    List<CameraFileItem> accumulator,
    List<CameraFileItem> addedItems,
    int token,
  ) async {
    try {
      const chunkSize = 12;
      for (var i = 0; i < handles.length; i += chunkSize) {
        if (!mounted || token != _loadToken || !widget.driver.isConnected) {
          break;
        }
        final chunk = handles.skip(i).take(chunkSize).toList();
        var hasNew = false;
        for (final h in chunk) {
          if (!mounted || token != _loadToken) return;
          try {
            final info = await widget.driver.getObjectInfo(h);
            if (info != null && !info.isFolder) {
              accumulator.add(info);
              addedItems.add(info);
              hasNew = true;
            }
          } catch (_) {}
        }
        if (!mounted || token != _loadToken) return;
        if (hasNew) {
          final merged = _mergeCurrentCameraItems(accumulator)
            ..removeWhere((item) => _removedDuringLoad.contains(item.handle));
          _updateMediaGroups(merged);
          if (_groups.isNotEmpty) _lastLoadedEpoch = _cacheEpoch;
          setState(() {});
        }
        await Future.delayed(const Duration(milliseconds: 30));
      }

      if (!mounted || token != _loadToken || !widget.driver.isConnected) return;
      final merged = _mergeCurrentCameraItems(accumulator)
        ..removeWhere((item) => _removedDuringLoad.contains(item.handle));
      await _finishCameraList(merged, token, backgroundItems: addedItems);
    } finally {
      if (token == _loadToken) _loadInProgress = false;
    }
  }

  void _toggleSelectGroup(String baseName) {
    HapticFeedback.selectionClick();
    setState(() {
      if (_selectedBaseNames.contains(baseName)) {
        _selectedBaseNames.remove(baseName);
        if (_selectedBaseNames.isEmpty) {
          _isSelectionMode = false;
        }
      } else {
        _selectedBaseNames.add(baseName);
        _isSelectionMode = true;
      }
    });
  }

  void _selectAll() {
    setState(() {
      if (_selectedBaseNames.length == _groups.length) {
        _selectedBaseNames.clear();
        _isSelectionMode = false;
      } else {
        _selectedBaseNames.addAll(_groups.map((g) => g.cardKey));
        _isSelectionMode = _groups.isNotEmpty;
      }
    });
  }

  void _selectAllLocal() {
    setState(() {
      final items = _historyManager.items;
      if (_selectedLocalFileNames.length == items.length) {
        _selectedLocalFileNames.clear();
        _isLocalSelectionMode = false;
      } else {
        _selectedLocalFileNames.addAll(items.map((i) => i.fileName));
        _isLocalSelectionMode = items.isNotEmpty;
      }
    });
  }

  void _toggleSelectCameraDay(List<CameraMediaGroup> dayItems) {
    HapticFeedback.selectionClick();
    final names = dayItems.map((g) => g.cardKey).toList();
    final allSelected = names.every(_selectedBaseNames.contains);
    setState(() {
      if (allSelected) {
        _selectedBaseNames.removeAll(names);
        if (_selectedBaseNames.isEmpty) _isSelectionMode = false;
      } else {
        _selectedBaseNames.addAll(names);
        _isSelectionMode = true;
      }
    });
  }

  void _toggleSelectLocalDay(List<ExportedMediaItem> dayItems) {
    HapticFeedback.selectionClick();
    final names = dayItems.map((e) => e.fileName).toList();
    final allSelected = names.every(_selectedLocalFileNames.contains);
    setState(() {
      if (allSelected) {
        _selectedLocalFileNames.removeAll(names);
        if (_selectedLocalFileNames.isEmpty) _isLocalSelectionMode = false;
      } else {
        _selectedLocalFileNames.addAll(names);
        _isLocalSelectionMode = true;
      }
    });
  }

  // ==========================================
  // 长按滑动多选（相机相册与历史导出共用）
  // ==========================================

  static const double _cameraCardAspect = 1.0;
  static const double _historyCardAspect = 1.0;

  int _gridCrossAxisCountFor(double availableWidth, [GalleryZoomTier? tier]) =>
      (tier ?? _activeZoomTier).columnsForWidth(availableWidth);

  List<String> _displayKeys() => _activeTab == 0
      ? _cameraGalleryData
            .flatItemsFor(_cameraZoomTier)
            .map((g) => g.cardKey)
            .toList()
      : _exportedGalleryData
            .flatItemsFor(_exportedZoomTier)
            .map((e) => e.fileName)
            .toList();

  List<int> _activeSectionCounts() => _activeTab == 0
      ? _cameraSections.map((s) => s.items.length).toList()
      : _exportedSections.map((s) => s.items.length).toList();

  Set<String> _currentSelection() =>
      _activeTab == 0 ? _selectedBaseNames : _selectedLocalFileNames;

  EdgeInsets _gridPaddingFor(GalleryZoomTier tier, {required bool isCamera}) {
    final horizontal = _usesLandscapeInspector
        ? ZSpace.lg
        : tier.horizontalPadding;
    return EdgeInsets.fromLTRB(
      horizontal,
      4,
      horizontal,
      (isCamera || _isLocalSelectionMode ? 72 : ZSpace.md) +
          math.max(
            MediaQuery.paddingOf(context).bottom,
            ZDockInsets.bottomOf(context),
          ),
    );
  }

  _GridGeometry? _activeGridGeometry() {
    if (_activeTab == 0 && _cameraGridKey.currentContext != null) {
      return _GridGeometry(
        key: _cameraGridKey,
        controller: _scrollController,
        padding: _gridPaddingFor(_cameraZoomTier, isCamera: true),
        aspect: _cameraCardAspect,
      );
    }
    if (_historyGridKey.currentContext != null) {
      return _GridGeometry(
        key: _historyGridKey,
        controller: _historyScrollController,
        padding: _gridPaddingFor(_exportedZoomTier, isCamera: false),
        aspect: _historyCardAspect,
      );
    }
    return null;
  }

  int? _gridIndexAt(Offset global, int itemCount) {
    final geo = _activeGridGeometry();
    if (geo == null) return null;
    final ctx = geo.key.currentContext;
    if (ctx == null) return null;
    final box = ctx.findRenderObject();
    if (box is! RenderBox || !box.hasSize) return null;

    final tier = _activeZoomTier;
    final crossAxisCount = _gridCrossAxisCountFor(box.size.width, tier);
    final local = box.globalToLocal(global);
    final scroll = geo.controller.hasClients ? geo.controller.offset : 0.0;
    final index = resolveSectionedGridIndex(
      localPosition: local,
      viewportWidth: box.size.width,
      scrollOffset: scroll,
      crossAxisCount: crossAxisCount,
      gridPadding: geo.padding,
      spacing: tier.spacing,
      childAspectRatio: geo.aspect,
      headerHeight: tier.headerHeight,
      sectionBottomGap: tier.sectionBottomGap,
      sectionCounts: _activeSectionCounts(),
    );
    return (index != null && index >= 0 && index < itemCount) ? index : null;
  }

  void _beginDragSelect(int index) {
    if (_activeZoomTier.isDenseOverview || _isPinching || _pinchSettleActive) {
      return;
    }
    final keys = _displayKeys();
    if (index < 0 || index >= keys.length) return;
    final enteringSelection = _currentSelection().isEmpty;
    setState(() {
      _dragSnapshot = <int>{
        for (var i = 0; i < keys.length; i++)
          if (_currentSelection().contains(keys[i])) i,
      };
      _dragStartIndex = index;
      _dragMoved = false;
      _currentSelection().add(keys[index]);
      if (_activeTab == 0) {
        _isSelectionMode = true;
      } else {
        _isLocalSelectionMode = true;
      }
    });
    if (enteringSelection) HapticFeedback.mediumImpact();
  }

  void _updateDragSelect(Offset global) {
    final start = _dragStartIndex;
    if (start == null) return;
    final keys = _displayKeys();
    final index = _gridIndexAt(global, keys.length);
    if (index == null) return;
    setState(() {
      _dragMoved = true;
      final toggled = applyDragRangeToggle(_dragSnapshot, start, index);
      _currentSelection()
        ..clear()
        ..addAll(toggled.map((i) => keys[i]));
    });
  }

  void _endDragSelect() {
    final start = _dragStartIndex;
    if (start == null) return;
    final keys = _displayKeys();
    setState(() {
      if (!_dragMoved && start < keys.length) {
        _currentSelection().add(keys[start]);
      }
      if (_currentSelection().isEmpty) {
        if (_activeTab == 0) {
          _isSelectionMode = false;
        } else {
          _isLocalSelectionMode = false;
        }
      }
      _dragStartIndex = null;
      _dragMoved = false;
      _dragSnapshot = {};
    });
  }

  Future<void> _openFullScreenPreview(
    List<CameraMediaGroup> groups,
    int index,
  ) async {
    if (index < 0 || index >= groups.length) return;
    final item = groups[index].primaryItem;
    final cachedThumb =
        _thumbCache[cameraCacheKey(item.storageId, item.handle)];
    if (cachedThumb != null && cachedThumb.isNotEmpty) {
      unawaited(precacheImage(MemoryImage(cachedThumb), context));
    }
    final token = _loadToken;
    var restoredDate = false;
    _backgroundPrefetchHold = true;
    try {
      await Navigator.push(
        context,
        MaterialPageRoute(
          builder: (context) => FullScreenPhotoViewer(
            groups: groups,
            initialIndex: index,
            thumbCache: _thumbCache,
            fullCache: _fullCache,
            driver: widget.driver,
            resolveThumb: _resolveThumb,
            cachedExif: (item) => _cameraMetadata[item],
            onExif: (item, exif) {
              if (!mounted || token != _loadToken) return;
              _cameraMetadata[item] = exif;
              if (item.restoreExifDate(exif.date)) restoredDate = true;
            },
            onExportSingle: _handleExportSingle,
            onOpenWatermark: widget.onOpenWatermark,
            onOpenProfessionalRaw: _handleOpenProfessionalRaw,
          ),
        ),
      );
    } finally {
      _backgroundPrefetchHold = false;
      if (mounted && restoredDate && token == _loadToken) {
        final items = _flattenGroupItems();
        _updateMediaGroups(items);
        if (!_loadInProgress)
          unawaited(
            _writeCameraListCache(
              _cameraListCacheIdentity,
              _selectedStorageId,
              items,
            ),
          );
      }
      // 退出后重建一次，让查看器期间失败/空结果的缩略图自动重试。
      if (mounted) setState(() {});
    }
  }

  /// RAW 调色：把相机 NEF 落到临时文件，再交给水印/调色工作室走原生全质量渲染。
  Future<void> _handleOpenProfessionalRaw(CameraMediaGroup group) async {
    final raw =
        group.rawItem ?? (group.primaryItem.isRaw ? group.primaryItem : null);
    if (raw == null) return;
    final l10n = context.l10n;

    final nefBytes = await fetchFullPhotoBytesWithDialog(
      context,
      widget.driver,
      _fullCache,
      raw,
      rawOriginal: true,
    );
    if (!mounted || nefBytes == null || nefBytes.isEmpty) return;

    final rawPath = await _writeRawTempFile(raw, nefBytes);
    if (rawPath == null) {
      if (mounted) {
        showZToast(context, l10n.galleryRawDecodeFailedToast, isError: true);
      }
      return;
    }

    var preview = await RawPreviewExtractor.extractEmbeddedJpeg(nefBytes);
    if (preview == null || preview.isEmpty) {
      final thumb = await CameraReads.of(widget.driver).run(
        'thumbnail:${raw.storageId}:${raw.captureDate}:'
        '${raw.fileName}:${raw.size}',
        () => widget.driver.getThumbnail(raw.handle),
      );
      preview = thumb.isNotEmpty ? thumb : null;
    }
    if (!mounted) return;
    if (preview == null || preview.isEmpty) {
      showZToast(context, l10n.galleryRawDecodeFailedToast, isError: true);
      return;
    }

    widget.onOpenWatermark?.call(
      raw,
      preview,
      openFilter: true,
      rawPath: rawPath,
    );
  }

  Future<String?> _writeRawTempFile(CameraFileItem raw, Uint8List bytes) async {
    try {
      final dir = await getTemporaryDirectory();
      final name = raw.fileName.isNotEmpty
          ? raw.fileName
          : 'raw_${raw.handle}.nef';
      final safe = name.replaceAll(RegExp(r'[^A-Za-z0-9._-]'), '_');
      final file = File(
        '${dir.path}/zync_raw_${raw.storageId}_${raw.size}_$safe',
      );
      if (await file.exists() && await file.length() == bytes.length) {
        return file.path;
      }
      await file.writeAsBytes(bytes, flush: true);
      _pruneRawTempFiles(dir);
      return file.path;
    } catch (_) {
      return null;
    }
  }

  void _pruneRawTempFiles(Directory dir) {
    try {
      final files =
          dir
              .listSync()
              .whereType<File>()
              .where((f) => f.path.contains('zync_raw_'))
              .toList()
            ..sort(
              (a, b) => b.statSync().modified.compareTo(a.statSync().modified),
            );
      for (final stale in files.skip(8)) {
        try {
          stale.deleteSync();
        } catch (_) {}
      }
    } catch (_) {}
  }

  void _openFullScreenLocalPreview(
    int initialIndex,
    List<ExportedMediaItem> items,
  ) {
    if (initialIndex < 0 || initialIndex >= items.length) return;
    openExportedMedia(items[initialIndex], items);
  }

  void openExportedMedia(
    ExportedMediaItem target,
    List<ExportedMediaItem> media,
  ) {
    if (target.isVideo) {
      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => FullScreenExportedVideoViewer(
            item: target,
            onDelete: _historyManager.deleteItem,
          ),
        ),
      );
      return;
    }

    final items = media.where((item) => !item.isVideo).toList();
    final initialIndex = items.indexOf(target);
    if (initialIndex < 0) return;

    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => FullScreenLocalImageViewer(
          items: items,
          initialIndex: initialIndex,
          onOpenWatermark: (item, bytes, {String? rawPath}) {
            final fakeCameraItem = CameraFileItem(
              handle: 0,
              storageId: 0,
              format: 0x3801,
              size: item.size,
              fileName: item.fileName,
              captureDate: item.dateFormatted,
            );
            widget.onOpenWatermark?.call(
              fakeCameraItem,
              bytes,
              openFilter: true,
              rawPath: rawPath,
            );
          },
          onDelete: (item) => _historyManager.deleteItem(item),
        ),
      ),
    );
  }

  Future<void> _handleExportSingle(CameraMediaGroup group) async {
    final plan = await _chooseDownloadPlan(<CameraMediaGroup>[group]);
    if (plan == null || plan.items.isEmpty) return;
    _showBlockingTransferDialog(plan.items);
  }

  Future<void> _handleExport() async {
    final selected = _groups
        .where((g) => _selectedBaseNames.contains(g.cardKey))
        .toList();
    if (selected.isEmpty) return;

    final plan = await _chooseDownloadPlan(selected);
    if (plan == null || plan.items.isEmpty || !mounted) return;

    final start = _transferCenter(_transferOrigin);
    setState(() {
      _selectedBaseNames.clear();
      _isSelectionMode = false;
    });
    final added = widget.downloadManager.enqueueAll(plan.items);
    if (added > 0 && start != null && !ZMotion.isDisabled(context)) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _flyToTransfer(start, added);
      });
    }
  }

  Future<void> _openTransferCenter() async {
    await Navigator.push(
      context,
      MaterialPageRoute<void>(
        builder: (_) => TransferCenterScreen(manager: widget.downloadManager),
      ),
    );
    if (mounted) setState(() {});
  }

  Offset? _transferCenter(GlobalKey key) {
    final box = key.currentContext?.findRenderObject();
    if (box is! RenderBox || !box.attached || !box.hasSize) return null;
    return box.localToGlobal(box.size.center(Offset.zero));
  }

  void _removeFlight() {
    _transferFlight?.remove();
    _transferFlight?.dispose();
    _transferFlight = null;
  }

  void _flyToTransfer(Offset from, int count) {
    final to = _transferCenter(_transferTarget);
    final overlay = Overlay.of(context);
    final box = overlay.context.findRenderObject();
    if (to == null || box is! RenderBox) return;
    final start = box.globalToLocal(from);
    final end = box.globalToLocal(to);
    final colors = context.zc;
    _removeFlight();
    late final OverlayEntry entry;
    entry = OverlayEntry(
      builder: (_) => TweenAnimationBuilder<double>(
        tween: Tween(begin: 0, end: 1),
        duration: const Duration(milliseconds: 520),
        curve: Curves.easeInOutCubic,
        onEnd: () {
          if (identical(_transferFlight, entry)) _removeFlight();
        },
        child: Material(
          color: colors.accent,
          elevation: 4,
          shape: const CircleBorder(),
          child: Center(
            child: FittedBox(
              child: Padding(
                padding: const EdgeInsets.all(6),
                child: Text(
                  '+$count',
                  style: TextStyle(
                    color: colors.onAccent,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ),
          ),
        ),
        builder: (_, t, child) {
          final point =
              Offset.lerp(start, end, t)! -
              Offset(48 * math.sin(math.pi * t), 0);
          final size = 42 - 26 * t;
          return Positioned(
            left: point.dx - size / 2,
            top: point.dy - size / 2,
            width: size,
            height: size,
            child: IgnorePointer(
              child: Opacity(opacity: (5 * (1 - t)).clamp(0, 1), child: child),
            ),
          );
        },
      ),
    );
    _transferFlight = entry;
    overlay.insert(entry);
  }

  // ==========================================
  // 拼图（Collage）入口
  // ==========================================

  List<CameraMediaGroup> _orderedSelectedGroups() {
    final byName = {for (final g in _groups) g.cardKey: g};
    return _selectedBaseNames
        .map((n) => byName[n])
        .whereType<CameraMediaGroup>()
        .toList();
  }

  List<ExportedMediaItem> _orderedSelectedLocalItems() {
    final byName = {for (final e in _historyManager.items) e.fileName: e};
    return _selectedLocalFileNames
        .map((n) => byName[n])
        .whereType<ExportedMediaItem>()
        .toList();
  }

  void _collageHint(String message) {
    showZToast(context, message, tone: ZStatusTone.warning);
  }

  /// 拼图相机分组目标文件：优先 JPEG 省流，纯 RAW 照片回退到 NEF/NRW。
  static CameraFileItem? _collageTargetItem(CameraMediaGroup g) =>
      g.jpegItem ?? g.rawItem;

  Future<void> _handleCollageFromCamera() async {
    final l10n = context.l10n;
    final selected = _orderedSelectedGroups();
    if (selected.length < 2) {
      _collageHint(l10n.galleryCollageNeed2To9);
      return;
    }
    if (selected.length > 9) {
      _collageHint(l10n.galleryCollageMax9);
      return;
    }

    final usable = selected
        .where((g) => _collageTargetItem(g) != null)
        .toList();
    if (usable.length < 2) {
      _collageHint(l10n.galleryCollageNeedJpeg);
      return;
    }
    final skipped = selected.length - usable.length;

    final localByName = {
      for (final e in _historyManager.items) e.fileName.toUpperCase(): e,
    };
    bool isLocal(CameraMediaGroup g) =>
        localByName.containsKey(_collageTargetItem(g)!.fileName.toUpperCase());
    final missing = usable.where((g) => !isLocal(g)).toList();

    if (missing.isEmpty) {
      final items = <ExportedMediaItem>[];
      for (final g in usable) {
        final item = localByName[_collageTargetItem(g)!.fileName.toUpperCase()];
        if (item != null) items.add(item);
      }
      if (items.length < 2) {
        _collageHint(l10n.galleryCollageInsufficientCancelled);
        return;
      }
      setState(() {
        _selectedBaseNames.clear();
        _isSelectionMode = false;
      });
      await _openCollage(items);
      return;
    }

    final reusable = usable.length - missing.length;
    final confirmed = await showZDialog<bool>(
      context: context,
      builder: (ctx) => ZDialog(
        icon: Icons.auto_awesome_mosaic_outlined,
        title: l10n.galleryCollageEnterTitle,
        message: l10n.galleryCollageDownloadPrompt(
          missing.length,
          reusable > 0 ? l10n.galleryCollageReusablePart(reusable) : '',
          skipped > 0 ? l10n.galleryCollageSkippedPart(skipped) : '',
        ),
        cancelLabel: l10n.commonCancel,
        confirmLabel: l10n.galleryConfirmDownload,
      ),
    );
    if (confirmed != true) return;

    final files = missing.map((g) => _collageTargetItem(g)!).toList();
    _showBlockingTransferDialog(
      files,
      onCompleted: (_) {
        _afterCameraDownloadForCollage(usable);
      },
    );
  }

  Future<void> _afterCameraDownloadForCollage(
    List<CameraMediaGroup> usable,
  ) async {
    final localByName = {
      for (final e in _historyManager.items) e.fileName.toUpperCase(): e,
    };
    final items = <ExportedMediaItem>[];
    for (final g in usable) {
      final target = _collageTargetItem(g);
      if (target == null) continue;
      final item = localByName[target.fileName.toUpperCase()];
      if (item != null) items.add(item);
    }
    if (!mounted) return;
    if (items.length < 2) {
      _collageHint(context.l10n.galleryCollageInsufficientCancelled);
      return;
    }
    setState(() {
      _selectedBaseNames.clear();
      _isSelectionMode = false;
    });
    await _openCollage(items);
  }

  Future<void> _handleCollageFromLocal() async {
    final l10n = context.l10n;
    final rawSelected = _orderedSelectedLocalItems();
    final selected = GalleryScreen.filterLocalCollageItems(rawSelected);
    if (selected.length < 2) {
      _collageHint(
        rawSelected.length >= 2 && selected.length < rawSelected.length
            ? l10n.galleryCollageVideosSkippedToast
            : l10n.galleryCollageNeed2To9,
      );
      return;
    }
    if (selected.length > 9) {
      _collageHint(l10n.galleryCollageMax9);
      return;
    }
    setState(() {
      _selectedLocalFileNames.clear();
      _isLocalSelectionMode = false;
    });
    await _openCollage(selected);
  }

  Future<void> _openCollage(List<ExportedMediaItem> items) async {
    final fallback = PhotoMetadata(
      cameraModel: widget.driver.cameraModel.isNotEmpty
          ? widget.driver.cameraModel
          : 'Nikon',
    );
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => CollageScreen(items: items, fallbackMetadata: fallback),
      ),
    );
    if (mounted) {
      _historyManager.refresh();
      setState(() {});
    }
  }

  /// 多选删除：先选择删除范围，再按“相机先、本地后”逐组删除。
  Future<void> _handleDeleteSelected() async {
    final selected = _groups
        .where((g) => _selectedBaseNames.contains(g.cardKey))
        .toList();
    if (selected.isEmpty) return;

    final scope = await showZSheet<_DeleteScope>(
      context: context,
      builder: (ctx) => _buildDeleteScopeSheet(ctx, selected.length),
    );
    if (scope == null || !mounted) return;

    if (AppSettings.instance.confirmDelete) {
      final confirmed = await showZDialog<bool>(
        context: context,
        builder: (ctx) =>
            _buildDeleteConfirmDialog(ctx, selected.length, scope),
      );
      if (confirmed != true || !mounted) return;
    }

    await _executeDelete(selected, scope);
  }

  Future<void> _executeDelete(
    List<CameraMediaGroup> selected,
    _DeleteScope scope,
  ) async {
    final removedFromCamera = <String>{};
    final handled = <String>{};
    var failed = 0;
    var localFailedAfterCameraDelete = 0;
    for (final group in selected) {
      final files = <CameraFileItem>[
        if (group.jpegItem != null) group.jpegItem!,
        if (group.rawItem != null) group.rawItem!,
        if (group.videoItem != null) group.videoItem!,
      ];

      var cameraDeleted = scope == _DeleteScope.localOnly;
      if (scope == _DeleteScope.localAndCamera) {
        cameraDeleted = true;
        for (final file in files) {
          final ok = await widget.driver.deleteObject(file.handle);
          if (!ok) {
            cameraDeleted = false;
            break;
          }
        }
      }

      var localDeleted = true;
      if (cameraDeleted) {
        for (final file in files) {
          final candidates = ExportHistoryManager().findExportedItemsByBaseName(
            file.fileName,
          );
          ExportedMediaItem? local;
          for (final candidate in candidates) {
            if (candidate.fileName.toUpperCase() ==
                file.fileName.toUpperCase()) {
              local = candidate;
              break;
            }
          }
          if (local == null) continue;
          if (!await ExportHistoryManager().deleteItem(local)) {
            localDeleted = false;
            break;
          }
        }
      } else {
        localDeleted = false;
      }

      if (scope == _DeleteScope.localAndCamera && cameraDeleted) {
        removedFromCamera.add(group.cardKey);
        if (_loadInProgress)
          _removedDuringLoad.addAll(files.map((file) => file.handle));
        for (final file in files) {
          final key = cameraCacheKey(file.storageId, file.handle);
          _thumbCache.remove(key);
          _fullCache.remove(key);
          _thumbFutures.remove(key);
        }
      }
      if (cameraDeleted && localDeleted) {
        handled.add(group.cardKey);
      } else {
        if (scope == _DeleteScope.localAndCamera && cameraDeleted) {
          handled.add(group.cardKey);
          localFailedAfterCameraDelete++;
        }
        failed++;
      }
    }

    if (!mounted) return;
    setState(() {
      if (removedFromCamera.isNotEmpty) {
        _groups = _groups
            .where((g) => !removedFromCamera.contains(g.cardKey))
            .toList();
      }
      _selectedBaseNames.removeAll(handled);
      _isSelectionMode = true;
    });
    if (removedFromCamera.isNotEmpty) {
      unawaited(
        _writeCameraListCache(
          _cameraListCacheIdentity,
          _selectedStorageId,
          _groups
              .expand(
                (g) => [
                  if (g.jpegItem != null) g.jpegItem!,
                  if (g.rawItem != null) g.rawItem!,
                  if (g.videoItem != null) g.videoItem!,
                ],
              )
              .toList(),
        ),
      );
      unawaited(_refreshStorageInfo());
    }

    final l10n = context.l10n;
    final message = failed == 0
        ? l10n.galleryDeletedGroupsToast(handled.length)
        : localFailedAfterCameraDelete > 0
        ? l10n.galleryDeletedGroupsPartialLocalFailToast(
            handled.length,
            failed,
            localFailedAfterCameraDelete,
          )
        : l10n.galleryDeletedGroupsFailToast(handled.length, failed);
    showZToast(context, message);
  }

  /// 本地多选删除：只删本地副本，不影响相机存储卡。
  Future<void> _handleLocalDeleteSelected() async {
    final selected = _orderedSelectedLocalItems();
    if (selected.isEmpty) return;

    if (AppSettings.instance.confirmDelete) {
      final confirmed = await showZDialog<bool>(
        context: context,
        builder: (ctx) => _buildDeleteConfirmDialog(
          ctx,
          selected.length,
          _DeleteScope.localOnly,
        ),
      );
      if (confirmed != true || !mounted) return;
    }

    var ok = 0;
    var failed = 0;
    for (final item in selected) {
      if (await _historyManager.deleteItem(item)) {
        ok++;
      } else {
        failed++;
      }
    }
    if (!mounted) return;
    setState(() {
      _selectedLocalFileNames.removeAll(selected.map((e) => e.fileName));
      if (_selectedLocalFileNames.isEmpty) _isLocalSelectionMode = false;
    });
    final l10n = context.l10n;
    showZToast(
      context,
      failed == 0
          ? l10n.galleryDeletedLocalToast(ok)
          : l10n.galleryDeletedLocalPartialToast(ok, failed),
    );
  }

  Future<void> _openVideoEditor(CameraMediaGroup group) async {
    final video = group.videoItem;
    if (video == null) return;
    final progress = ValueNotifier<double>(0);
    if (mounted) {
      showZDialog<void>(
        context: context,
        barrierDismissible: false,
        builder: (ctx) => ValueListenableBuilder<double>(
          valueListenable: progress,
          builder: (context, value, _) => ZDialog(
            title: context.l10n.galleryStreamingVideoToast,
            icon: Icons.movie_outlined,
            content: LinearProgressIndicator(value: value == 0 ? null : value),
          ),
        ),
      );
    }
    final file = await widget.downloadManager.downloadToTemp(
      video,
      onProgress: (p) => progress.value = p,
    );
    if (mounted) Navigator.of(context, rootNavigator: true).pop();
    progress.dispose();
    if (!mounted || file == null) {
      if (mounted) {
        showZToast(
          context,
          context.l10n.galleryVideoDownloadFailedToast,
          tone: ZStatusTone.danger,
        );
      }
      return;
    }
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) =>
            VideoEditorScreen(path: file.path, fileName: video.fileName),
      ),
    );
  }

  Widget _buildSegmentedTabCapsule() {
    final zc = context.zc;
    final l10n = context.l10n;
    final isConnected = widget.driver.isConnected;

    return Container(
      decoration: BoxDecoration(
        color: zc.surfaceHigh,
        borderRadius: ZRadius.brPill,
      ),
      padding: const EdgeInsets.all(3),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          // 1. 相机卡
          InkWell(
            onTap: () {
              if (_activeTab != 0) {
                if (!isConnected) {
                  showZDialog<void>(
                    context: context,
                    builder: (dialogContext) => ZDialog(
                      icon: Icons.link_off_rounded,
                      title: l10n.statusCameraDisconnected,
                      confirmLabel: l10n.commonClose,
                      onConfirm: () => Navigator.of(dialogContext).pop(),
                    ),
                  );
                  return;
                }
                setState(() => _activeTab = 0);
                reloadFilesIfEmpty();
              }
            },
            borderRadius: BorderRadius.circular(16),
            child: AnimatedContainer(
              duration: ZMotion.of(context, ZMotion.fast),
              curve: ZMotion.standard,
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(
                color: _activeTab == 0
                    ? zc.accentContainer
                    : ZSwatch.transparent,
                borderRadius: BorderRadius.circular(16),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (isConnected) ...[
                    Icon(Icons.circle, size: 6, color: zc.success),
                    const SizedBox(width: 4),
                  ],
                  Text(
                    _groups.isNotEmpty
                        ? '${l10n.galleryTabCameraCard} (${_groups.length})'
                        : l10n.galleryTabCameraCard,
                    style: TextStyle(
                      color: _activeTab == 0
                          ? zc.textPrimary
                          : zc.textSecondary,
                      fontSize: 12,
                      fontWeight: _activeTab == 0
                          ? FontWeight.bold
                          : FontWeight.w500,
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(width: 2),
          // 2. 手机已导出（已有数据立即展示，后台静默刷新避免闪烁）
          InkWell(
            onTap: () {
              if (_activeTab != 1) {
                setState(() => _activeTab = 1);
                _historyManager.refresh(silent: true);
              }
            },
            borderRadius: BorderRadius.circular(16),
            child: AnimatedContainer(
              duration: ZMotion.of(context, ZMotion.fast),
              curve: ZMotion.standard,
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(
                color: _activeTab == 1
                    ? zc.accentContainer
                    : ZSwatch.transparent,
                borderRadius: BorderRadius.circular(16),
              ),
              child: Text(
                _historyManager.count > 0
                    ? '${l10n.galleryTabExportedPhoneShort} (${_historyManager.count})'
                    : l10n.galleryTabExportedPhoneShort,
                style: TextStyle(
                  color: _activeTab == 1 ? zc.textPrimary : zc.textSecondary,
                  fontSize: 12,
                  fontWeight: _activeTab == 1
                      ? FontWeight.bold
                      : FontWeight.w500,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final selecting = _activeTab == 0
        ? _isSelectionMode
        : _isLocalSelectionMode;
    if (selecting != _reportedSelection) {
      _reportedSelection = selecting;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && selecting == _reportedSelection) {
          widget.onSelectionModeChanged?.call(selecting);
        }
      });
    }
    final zc = context.zc;
    final l10n = context.l10n;
    final isConnected = widget.driver.isConnected;
    final cameraSections = _cameraSections;
    final displayGroups = _cameraGalleryData.flatItemsFor(_cameraZoomTier);

    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.navGallery),
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(48),
          child: Align(
            alignment: AlignmentDirectional.centerStart,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(
                ZSpace.lg,
                0,
                ZSpace.lg,
                ZSpace.sm,
              ),
              child: _buildSegmentedTabCapsule(),
            ),
          ),
        ),
        actions: [
          _buildTransferEntry(),
          if (isConnected && _activeTab == 0) ...[
            if (!widget.driver.isSingleSlotCamera &&
                widget.driver.availableStorageIds.length > 1)
              PopupMenuButton<int?>(
                icon: const Icon(Icons.sd_card),
                tooltip: l10n.gallerySlotSelectTitle,
                onSelected: (val) {
                  setState(() => _selectedStorageId = val);
                  _loadCameraFiles(storageChanged: true);
                },
                itemBuilder: (context) => [
                  PopupMenuItem(
                    value: null,
                    child: Text(l10n.gallerySlotAllMerged),
                  ),
                  PopupMenuItem(
                    value: 0x00010001,
                    child: Text(l10n.gallerySlot1),
                  ),
                  PopupMenuItem(
                    value: 0x00020001,
                    child: Text(l10n.gallerySlot2),
                  ),
                ],
              ),
            IconButton(
              icon: Icon(
                _isSelectionMode ? Icons.check_circle : Icons.checklist_rounded,
                color: _isSelectionMode ? zc.accent : zc.textSecondary,
              ),
              tooltip: l10n.galleryActionSelectAll,
              onPressed: () {
                setState(() {
                  if (!_isSelectionMode && _cameraZoomTier.isDenseOverview) {
                    _cameraZoomTier = GalleryZoomTier.dayCompact;
                    AppSettings.instance.setCameraGalleryZoomTier(
                      _cameraZoomTier.index,
                    );
                  }
                  _isSelectionMode = !_isSelectionMode;
                  if (!_isSelectionMode) _selectedBaseNames.clear();
                });
              },
            ),
            IconButton(
              icon: const Icon(Icons.refresh),
              tooltip: l10n.galleryRefreshCardTooltip,
              onPressed: () => _loadCameraFiles(forceRefresh: true),
            ),
          ] else ...[
            IconButton(
              icon: Icon(
                _isLocalSelectionMode
                    ? Icons.check_circle
                    : Icons.checklist_rounded,
                color: _isLocalSelectionMode ? zc.accent : zc.textSecondary,
              ),
              tooltip: l10n.galleryActionSelectAll,
              onPressed: () {
                setState(() {
                  if (!_isLocalSelectionMode &&
                      _exportedZoomTier.isDenseOverview) {
                    _exportedZoomTier = GalleryZoomTier.dayCompact;
                    AppSettings.instance.setExportedGalleryZoomTier(
                      _exportedZoomTier.index,
                    );
                  }
                  _isLocalSelectionMode = !_isLocalSelectionMode;
                  if (!_isLocalSelectionMode) _selectedLocalFileNames.clear();
                });
              },
            ),
            IconButton(
              icon: const Icon(Icons.refresh),
              tooltip: l10n.galleryRefreshExportedTooltip,
              onPressed: _refreshExportedPreviews,
            ),
          ],
        ],
      ),
      body: LayoutBuilder(
        builder: (context, constraints) => Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(
              child: Stack(
                children: [
                  Column(
                    children: [
                      if (isConnected && _activeTab == 0) _buildCameraInfoBar(),
                      if (isConnected && _activeTab == 0) _buildFilterBar(),
                      if (isConnected &&
                          _activeTab == 0 &&
                          widget.shootAndTransferController.isEnabled)
                        Container(
                          margin: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 4,
                          ),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 5,
                          ),
                          decoration: BoxDecoration(
                            color: zc.accentMuted,
                            borderRadius: BorderRadius.circular(ZRadius.sm),
                            border: Border.all(
                              color: zc.accent.withAlpha(64),
                              width: 0.8,
                            ),
                          ),
                          child: Row(
                            children: [
                              Icon(Icons.sync_alt, color: zc.accent, size: 14),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  l10n.galleryShootAndTransferBanner,
                                  style: TextStyle(
                                    color: zc.textPrimary,
                                    fontSize: 10.5,
                                  ),
                                ),
                              ),
                              Switch(
                                value: true,
                                onChanged: (val) {
                                  setState(() {
                                    widget.shootAndTransferController
                                        .setEnabled(val);
                                  });
                                },
                              ),
                            ],
                          ),
                        ),
                      Expanded(
                        child: (!isConnected || _activeTab == 1)
                            ? _buildHistoryExportView()
                            : _isLoading
                            ? Center(
                                child: Column(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    CircularProgressIndicator(
                                      valueColor: AlwaysStoppedAnimation(
                                        zc.accent,
                                      ),
                                    ),
                                    const SizedBox(height: 12),
                                    Text(
                                      l10n.galleryEnumeratingStorage,
                                      style: TextStyle(
                                        color: zc.textSecondary,
                                        fontSize: 12,
                                      ),
                                    ),
                                  ],
                                ),
                              )
                            : displayGroups.isEmpty
                            ? ZEmptyState(
                                icon: Icons.photo_library_outlined,
                                title: _groups.isEmpty
                                    ? l10n.galleryEmptyCameraPhotos
                                    : l10n.galleryEmptyFilterPhotos(
                                        _filterLabel(context, _activeFilter),
                                      ),
                                glass: true,
                              )
                            : _buildPinchableCameraGallery(
                                cameraSections,
                                displayGroups,
                              ),
                      ),
                    ],
                  ),

                  // 5. 底部悬浮操作岛 Floating Action Dock
                  if (isConnected && _activeTab == 0)
                    Positioned(
                      left: 0,
                      right: 0,
                      bottom: math.max(
                        MediaQuery.paddingOf(context).bottom,
                        ZDockInsets.bottomOf(context),
                      ),
                      child: _buildFloatingActionDock(),
                    ),

                  // 6. 本地「已导出」多选操作岛 (删除 + 拼图)
                  if (_activeTab == 1 && _isLocalSelectionMode)
                    Positioned(
                      left: 0,
                      right: 0,
                      bottom: MediaQuery.paddingOf(context).bottom,
                      child: _buildLocalActionDock(),
                    ),
                ],
              ),
            ),
            if (_showsInspector && !selecting) ...[
              VerticalDivider(width: 1, color: zc.outlineVariant),
              SizedBox(
                key: const ValueKey('gallery_media_inspector'),
                width: _usesLandscapeInspector
                    ? (constraints.maxWidth * .40).clamp(320.0, 620.0)
                    : (constraints.maxWidth * .35).clamp(296.0, 440.0),
                child: ColoredBox(
                  color: zc.bg,
                  child: _buildMediaInspector(displayGroups),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
