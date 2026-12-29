part of '../gallery_screen.dart';

/// Keeps the always-mounted viewer layer fast to decode. True pixel detail is
/// supplied by visible-region tiles only after the user zooms in, so decoding
/// a 45–100 MP original into Flutter's image cache is never necessary here.
int _viewerPreviewCacheWidth(BuildContext context) {
  final physicalWidth =
      MediaQuery.sizeOf(context).width * MediaQuery.devicePixelRatioOf(context);
  return (physicalWidth * 1.5).round().clamp(1024, 3072);
}

/// 全屏专业暗房大图预览器。
/// 支持双指手势缩放、双击 2.2x 缩放、单指下拉关闭、原图渐进升级、
/// 左右顺滑切图、单行 EXIF 速览 + 详细参数抽屉、以及快传 / 水印调色 / RAW 暗房一键直达。
class FullScreenPhotoViewer extends StatefulWidget {
  final List<CameraMediaGroup> groups;
  final int initialIndex;
  final LruImageCache thumbCache;
  final LruImageCache fullCache;
  final CameraDriver driver;
  final CameraExif? Function(CameraFileItem)? cachedExif;
  final void Function(CameraFileItem, CameraExif)? onExif;

  /// 复用相册页的缩略图解析链（内存 > 磁盘 > 相机，同文件去重），
  /// 避免查看器在 build 里重复发起 USB 请求。
  final Future<Uint8List> Function(CameraFileItem file) resolveThumb;
  final Function(CameraMediaGroup group)? onExportSingle;
  final Function(
    CameraFileItem item,
    Uint8List? imageBytes, {
    bool openFilter,
    String? rawPath,
  })?
  onOpenWatermark;
  final Function(CameraMediaGroup group)? onOpenProfessionalRaw;

  const FullScreenPhotoViewer({
    super.key,
    required this.groups,
    required this.initialIndex,
    required this.thumbCache,
    required this.fullCache,
    required this.driver,
    this.cachedExif,
    this.onExif,
    required this.resolveThumb,
    this.onExportSingle,
    this.onOpenWatermark,
    this.onOpenProfessionalRaw,
  });

  @override
  State<FullScreenPhotoViewer> createState() => _FullScreenPhotoViewerState();
}

class _FullScreenPhotoViewerState extends State<FullScreenPhotoViewer>
    with _PhotoViewerPresentation<FullScreenPhotoViewer> {
  late final PageController _pageController;
  late int _currentIndex;
  final Set<String> _fullTried = <String>{};
  final Set<String> _fullInFlight = <String>{};
  final Map<String, Timer> _stableLoadTimers = <String, Timer>{};
  Timer? _neighborTimer;
  int _navigationEpoch = 0;
  final Map<String, PhotoMetadata> _parsedMetas = {};
  final _metaRevision = ValueNotifier<int>(0);
  Timer? _metaTimer;
  final _metadataReads = <String>{};
  final _gpsMetadataReads = <String>{};

  @override
  void initState() {
    super.initState();
    _currentIndex = widget.initialIndex;
    _pageController = PageController(initialPage: widget.initialIndex);
    _preloadMetaForCurrent();
    _scheduleStableLoadForCurrent();
    _scheduleNeighborPreload();
  }

  @override
  void dispose() {
    for (final timer in _stableLoadTimers.values) {
      timer.cancel();
    }
    _stableLoadTimers.clear();
    _neighborTimer?.cancel();
    _metaTimer?.cancel();
    _metaRevision.dispose();
    _pageController.dispose();
    super.dispose();
  }

  String get _currentCacheKey {
    final group =
        widget.groups[_currentIndex.clamp(0, widget.groups.length - 1)];
    final item = group.primaryItem;
    return cameraCacheKey(item.storageId, item.handle);
  }

  void _onPageChanged(int index) {
    _navigationEpoch++;
    _neighborTimer?.cancel();
    for (final timer in _stableLoadTimers.values) {
      timer.cancel();
    }
    _stableLoadTimers.clear();
    _currentIndex = index;
    _preloadMetaForCurrent();
    _scheduleStableLoadForCurrent();
    _scheduleNeighborPreload();
  }

  void _scheduleStableLoadForCurrent() {
    if (widget.groups.isEmpty) return;
    final item = widget.groups[_currentIndex].primaryItem;
    _scheduleFullLoad(item, isCurrent: true);
  }

  void _preloadMetaForCurrent() {
    _metaTimer?.cancel();
    if (widget.groups.isEmpty) return;
    final group = widget.groups[_currentIndex];
    final key = _currentCacheKey;
    final item = group.primaryItem;
    final saved =
        widget.cachedExif?.call(item) ??
        (group.rawItem == null
            ? null
            : widget.cachedExif?.call(group.rawItem!));
    if (saved != null) _parsedMetas[key] ??= saved.metadata;
    final cached = widget.fullCache[key] ?? widget.thumbCache[key];
    if (!group.isVideo &&
        cached != null &&
        cached.isNotEmpty &&
        !_completeMeta(key)) {
      unawaited(_parsePreviewMeta(item, key, cached));
    }
    _metaTimer = Timer(
      const Duration(milliseconds: 250),
      () => _loadMissingMeta(group, key),
    );
  }

  bool _completeMeta(String key) {
    final meta = _parsedMetas[key];
    return meta != null &&
        meta.capturedDate.isNotEmpty &&
        meta.cameraModel.isNotEmpty &&
        meta.lensModel.isNotEmpty &&
        meta.iso.isNotEmpty &&
        meta.aperture.isNotEmpty &&
        meta.shutterSpeed.isNotEmpty &&
        meta.focalLength.isNotEmpty;
  }

  Future<void> _parsePreviewMeta(
    CameraFileItem item,
    String key,
    Uint8List bytes,
  ) async {
    final exif = await CameraExif.fromBytes(bytes);
    if (!mounted) return;
    if (exif != null) {
      widget.onExif?.call(item, exif);
      _mergeMeta(key, exif.metadata);
      _gpsMetadataReads.add(key);
    }
    if (!_completeMeta(key)) {
      _mergeMeta(
        key,
        await ExifHelper.parseBytes(bytes, useSessionGpsFallback: false),
      );
    }
  }

  void _mergeMeta(String key, PhotoMetadata data) {
    if (!mounted) return;
    final old = _parsedMetas[key] ?? const PhotoMetadata();
    String fill(String current, String next) =>
        current.isEmpty ? next : current;
    _parsedMetas[key] = old.copyWith(
      cameraMake: fill(old.cameraMake, data.cameraMake),
      cameraModel: fill(old.cameraModel, data.cameraModel),
      lensModel: fill(old.lensModel, data.lensModel),
      capturedDate: fill(old.capturedDate, data.capturedDate),
      iso: fill(old.iso, data.iso),
      aperture: fill(old.aperture, data.aperture),
      shutterSpeed: fill(old.shutterSpeed, data.shutterSpeed),
      focalLength: fill(old.focalLength, data.focalLength),
      latitude: data.latitude,
      longitude: data.longitude,
      altitude: data.altitude,
    );
    if (_currentCacheKey == key) {
      setState(() {});
      _metaRevision.value++;
    }
  }

  Future<void> _loadMissingMeta(CameraMediaGroup group, String key) async {
    bool active() =>
        mounted && _currentCacheKey == key && widget.driver.isConnected;
    if (!active() || !_metadataReads.add(key)) {
      return;
    }
    try {
      if (group.isVideo) {
        final video = group.videoItem;
        if (video == null || group.captureDate.isNotEmpty || video.size <= 0) {
          return;
        }
        final date = await _readCameraVideoCaptureDate(
          widget.driver,
          video,
          active,
        );
        if (!active() || date == null) return;
        final restored = CameraExif.fromDate(date);
        widget.onExif?.call(video, restored);
        video.restoreExifDate(date);
        _mergeMeta(key, restored.metadata);
        return;
      }
      if (_completeMeta(key) && _gpsMetadataReads.contains(key)) return;
      for (final item in [
        group.jpegItem,
        group.rawItem,
      ].whereType<CameraFileItem>()) {
        if (!active() ||
            (_completeMeta(key) && _parsedMetas[key]?.hasGps == true)) {
          break;
        }
        final exif = await _readCameraExif(widget.driver, item, active);
        if (!active()) continue;
        if (exif == null) continue;
        widget.onExif?.call(item, exif);
        _mergeMeta(key, exif.metadata);
      }
      if (active()) _gpsMetadataReads.add(key);
    } finally {
      _metadataReads.remove(key);
    }
  }

  /// 后台静默拉取原图，完成后 setState 升级画质 (缩略图 → 清晰原图)。
  void _scheduleFullLoad(CameraFileItem file, {required bool isCurrent}) {
    if (!isCurrent) return;
    final key = cameraCacheKey(file.storageId, file.handle);
    if (widget.fullCache[key] != null || _fullTried.contains(key)) return;
    if (_fullInFlight.contains(key) || _stableLoadTimers.containsKey(key))
      return;
    if (!widget.driver.isConnected) return;
    final epoch = _navigationEpoch;
    _stableLoadTimers[key] = Timer(const Duration(milliseconds: 250), () async {
      _stableLoadTimers.remove(key);
      if (!mounted || !widget.driver.isConnected) return;
      if (epoch != _navigationEpoch || _currentCacheKey != key) return;
      _fullInFlight.add(key);
      final bytes = await fetchFullPhotoBytesSilent(
        widget.driver,
        widget.fullCache,
        file,
        isActive: () =>
            mounted && epoch == _navigationEpoch && _currentCacheKey == key,
      );
      _fullInFlight.remove(key);
      if (!mounted) return;
      if (bytes == null || bytes.isEmpty) {
        // If navigation away cancelled an in-flight read and the user has
        // already returned to the same photo, restart the stable-page load.
        if (epoch != _navigationEpoch && _currentCacheKey == key) {
          _scheduleFullLoad(file, isCurrent: true);
        }
        return;
      }
      _fullTried.add(key);
      if (!_completeMeta(key)) unawaited(_parsePreviewMeta(file, key, bytes));
      if (mounted) setState(() {});
      _scheduleNeighborPreload();
    });
  }

  void _scheduleNeighborPreload() {
    _neighborTimer?.cancel();
    final prefs = AppSettings.instance;
    if (!prefs.preloadNeighbors ||
        widget.groups.length < 2 ||
        !widget.driver.isConnected) {
      return;
    }
    final epoch = _navigationEpoch;
    final anchor = _currentIndex;
    _neighborTimer = Timer(const Duration(milliseconds: 700), () async {
      if (!mounted || epoch != _navigationEpoch || anchor != _currentIndex) {
        return;
      }
      for (final index in <int>[anchor - 1, anchor + 1]) {
        if (index < 0 || index >= widget.groups.length) continue;
        final item = widget.groups[index].primaryItem;
        final key = cameraCacheKey(item.storageId, item.handle);
        if (widget.fullCache[key] != null || _fullTried.contains(key)) {
          continue;
        }
        if (!_fullInFlight.add(key)) continue;
        // Preload only the current neighbor pair. The activity predicate drops
        // queued range reads as soon as the user moves away.
        unawaited(
          fetchFullPhotoBytesSilent(
                widget.driver,
                widget.fullCache,
                item,
                background: true,
                isActive: () =>
                    mounted &&
                    epoch == _navigationEpoch &&
                    anchor == _currentIndex &&
                    widget.driver.isConnected,
              )
              .then((bytes) {
                if (mounted &&
                    bytes != null &&
                    bytes.isNotEmpty &&
                    _currentIndex == index) {
                  setState(() {});
                } else if (mounted &&
                    _currentIndex == index &&
                    (bytes == null || bytes.isEmpty)) {
                  _fullInFlight.remove(key);
                  _scheduleFullLoad(item, isCurrent: true);
                }
              })
              .whenComplete(() => _fullInFlight.remove(key)),
        );
      }
    });
  }

  /// 去调色：等待原图传输完成后退出预览并进入水印工坊调色
  Future<void> _handleOpenFilter(CameraFileItem primary) async {
    final bytes = await fetchFullPhotoBytesWithDialog(
      context,
      widget.driver,
      widget.fullCache,
      primary,
    );
    if (!mounted) return;
    if (bytes == null || bytes.isEmpty) return;
    Navigator.pop(context);
    widget.onOpenWatermark?.call(primary, bytes, openFilter: true);
  }

  /// 照片渲染：本地导出 > 原图 > 缩略图(带原图加载进度角标)
  Widget _buildPhotoWidget(
    CameraFileItem file, {
    BoxFit fit = BoxFit.contain,
    bool isCurrent = false,
  }) {
    final localItem = ExportHistoryManager().findExportedItem(
      file.fileName,
      sourceKey: ExportHistoryManager.sourceKey(
        file.storageId,
        file.fileName,
        file.size,
        file.captureDate,
      ),
    );
    if (localItem != null) {
      return ExportedMediaImage(
        item: localItem,
        fit: fit,
        cacheWidth: _viewerPreviewCacheWidth(context),
        errorBuilder: (_, __, ___) =>
            _buildCameraPreview(file, fit, isCurrent: isCurrent),
      );
    }
    return _buildCameraPreview(file, fit, isCurrent: isCurrent);
  }

  Widget _buildCameraPreview(
    CameraFileItem file,
    BoxFit fit, {
    required bool isCurrent,
  }) {
    final dark = ZyncPalette.dark;
    final fullKey = cameraCacheKey(file.storageId, file.handle);
    final full = widget.fullCache[fullKey];
    if (full != null && full.isNotEmpty) {
      return Image.memory(
        full,
        fit: fit,
        cacheWidth: _viewerPreviewCacheWidth(context),
        gaplessPlayback: true,
        errorBuilder: (_, __, ___) =>
            Icon(Icons.broken_image, color: dark.textTertiary, size: 64),
      );
    }

    final cachedThumb = widget.thumbCache[fullKey];
    if (cachedThumb != null && cachedThumb.isNotEmpty) {
      _scheduleFullLoad(file, isCurrent: isCurrent);
      return _buildThumbStage(cachedThumb, fit, isCurrent: isCurrent);
    }

    return FutureBuilder<Uint8List>(
      future: widget.resolveThumb(file),
      builder: (ctx, snap) {
        if (snap.hasData && snap.data!.isNotEmpty) {
          widget.thumbCache[fullKey] = snap.data!;
          _scheduleFullLoad(file, isCurrent: isCurrent);
          return _buildThumbStage(snap.data!, fit, isCurrent: isCurrent);
        }
        return Center(
          child: SizedBox(
            width: 28,
            height: 28,
            child: CircularProgressIndicator(
              strokeWidth: 2.5,
              valueColor: AlwaysStoppedAnimation(dark.accent),
            ),
          ),
        );
      },
    );
  }

  /// 缩略图 + 「原图加载中」角标（只有当前页显示角标，避免预建页误导）。
  Widget _buildThumbStage(
    Uint8List thumbBytes,
    BoxFit fit, {
    required bool isCurrent,
  }) {
    final dark = ZyncPalette.dark;
    return Stack(
      fit: StackFit.expand,
      children: [
        Image.memory(
          thumbBytes,
          fit: fit,
          gaplessPlayback: true,
          errorBuilder: (_, __, ___) =>
              Icon(Icons.broken_image, color: dark.textTertiary, size: 64),
        ),
        if (isCurrent)
          Positioned(
            top: 10,
            right: 10,
            child: SizedBox(
              width: 14,
              height: 14,
              child: CircularProgressIndicator(
                strokeWidth: 2,
                color: dark.accent,
              ),
            ),
          ),
      ],
    );
  }

  void _showExifDetailSheet(BuildContext context, CameraMediaGroup group) {
    final palette = context.zc;
    final l10n = context.l10n;
    final primary = group.primaryItem;
    final key = _currentCacheKey;
    unawaited(_loadMissingMeta(group, key));

    showZSheet<void>(
      context: context,
      builder: (ctx) => ValueListenableBuilder<int>(
        valueListenable: _metaRevision,
        builder: (_, revision, child) {
          final meta = _parsedMetas[key] ?? const PhotoMetadata();
          final date = group.captureDate.isEmpty
              ? meta.capturedDate
              : formatCaptureDate(group.captureDate);
          return SingleChildScrollView(
            child: Padding(
              padding: const EdgeInsets.all(20),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        l10n.galleryExifDetailSheetTitle,
                        style: TextStyle(
                          color: palette.textPrimary,
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      IconButton(
                        icon: Icon(ZIcons.close, color: palette.textPrimary),
                        onPressed: () => Navigator.pop(ctx),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: palette.surfaceHigh,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: palette.outline),
                    ),
                    child: Column(
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: _buildExifParamItem(
                                l10n.galleryExifShutter,
                                meta.shutterSpeed.isNotEmpty
                                    ? meta.shutterSpeed
                                    : '—',
                              ),
                            ),
                            Expanded(
                              child: _buildExifParamItem(
                                l10n.galleryExifAperture,
                                meta.aperture.isNotEmpty ? meta.aperture : '—',
                              ),
                            ),
                            Expanded(
                              child: _buildExifParamItem(
                                'ISO',
                                meta.iso.isNotEmpty
                                    ? meta.iso.replaceAll('ISO ', '')
                                    : '—',
                              ),
                            ),
                            Expanded(
                              child: _buildExifParamItem(
                                l10n.galleryExifFocal,
                                meta.focalLength.isNotEmpty
                                    ? meta.focalLength
                                    : '—',
                              ),
                            ),
                          ],
                        ),
                        const Divider(height: 20, thickness: 0.8),
                        _buildExifMetaRow(
                          l10n.galleryExifCamera,
                          meta.cameraModel.isNotEmpty
                              ? meta.cameraModel
                              : widget.driver.cameraModel,
                        ),
                        const SizedBox(height: 6),
                        _buildExifMetaRow(
                          l10n.galleryExifLens,
                          meta.lensModel.isNotEmpty ? meta.lensModel : '—',
                        ),
                        if (meta.hasGps) ...[
                          const SizedBox(height: 6),
                          _buildExifMetaRow('GPS', meta.gpsSummary),
                        ],
                        const SizedBox(height: 6),
                        _buildExifMetaRow(
                          l10n.collageFileSize,
                          '${primary.fileName} (${primary.sizeFormatted})',
                        ),
                        if (date.isNotEmpty) ...[
                          const SizedBox(height: 6),
                          _buildExifMetaRow(l10n.wmStyleShowDate, date),
                        ],
                      ],
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _buildExifParamItem(String label, String value) {
    final palette = context.zc;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Text(
          label,
          style: TextStyle(color: palette.textTertiary, fontSize: 10),
        ),
        const SizedBox(height: 2),
        Text(
          value,
          style: TextStyle(
            color: palette.textPrimary,
            fontSize: 13,
            fontWeight: FontWeight.bold,
            fontFamily: 'monospace',
          ),
        ),
      ],
    );
  }

  Widget _buildExifMetaRow(String label, String value) {
    final palette = context.zc;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: 64,
          child: Text(
            label,
            style: TextStyle(color: palette.textTertiary, fontSize: 11),
          ),
        ),
        Expanded(
          child: Text(
            value,
            style: TextStyle(
              color: palette.textPrimary,
              fontSize: 11,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final dark = ZyncPalette.dark;
    final l10n = context.l10n;
    if (widget.groups.isEmpty) {
      return Scaffold(
        backgroundColor: dark.bg,
        appBar: AppBar(backgroundColor: dark.bg),
        body: Center(
          child: Text(
            l10n.galleryNoPhotos,
            style: TextStyle(color: dark.textSecondary),
          ),
        ),
      );
    }

    final currentGroup =
        widget.groups[_currentIndex.clamp(0, widget.groups.length - 1)];
    final primary = currentGroup.primaryItem;
    final totalCount = widget.groups.length;
    final key = cameraCacheKey(primary.storageId, primary.handle);
    final meta = _parsedMetas[key] ?? const PhotoMetadata();

    final date =
        ExportHistoryManager.parseCapturedAt(currentGroup.captureDate) ??
        ExportHistoryManager.parseCapturedAt(meta.capturedDate);
    return photoCanvas([
      // 1. 暗房画布全屏滑动预览
      Positioned.fill(
        child: _ZoomablePhoto(
          pages: _pageController,
          onTap: toggleControls,
          controls: controlsVisible,
          group: currentGroup,
          driver: widget.driver,
          cache: widget.fullCache,
          child: PageView.builder(
            physics: const NeverScrollableScrollPhysics(),
            controller: _pageController,
            itemCount: totalCount,
            onPageChanged: (idx) {
              setState(() => _onPageChanged(idx));
            },
            itemBuilder: (context, index) {
              final file = widget.groups[index].primaryItem;
              return _buildPhotoWidget(
                file,
                fit: BoxFit.contain,
                isCurrent: index == _currentIndex,
              );
            },
          ),
        ),
      ),

      _ViewerChrome(
        visible: controlsVisible,
        name: primary.fileName,
        pageLabel: '${_currentIndex + 1} / $totalCount',
        format: currentGroup.formatBadge,
        date: date,
        onInfo: () => _showExifDetailSheet(context, currentGroup),
        actions: [
          _ViewerAction(
            ZIcons.grade,
            l10n.galleryActionGradeShort,
            () => _handleOpenFilter(primary),
          ),
          if ((currentGroup.rawItem != null || primary.isRaw) &&
              widget.onOpenProfessionalRaw != null)
            _ViewerAction(ZIcons.retouch, l10n.galleryActionProRawGrade, () {
              Navigator.pop(context);
              widget.onOpenProfessionalRaw!(currentGroup);
            }),
          if (widget.onExportSingle != null)
            _ViewerAction(
              ZIcons.download,
              l10n.gallerySyncToPhoneButton,
              () => widget.onExportSingle!(currentGroup),
            ),
        ],
      ),
    ]);
  }
}
