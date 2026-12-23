part of '../gallery_screen.dart';

double photoPixelZoom(Size image, Size viewport, double devicePixelRatio) {
  final fitted = applyBoxFit(BoxFit.contain, image, viewport).destination;
  return math.max(image.width / fitted.width, image.height / fitted.height) /
      devicePixelRatio;
}

class _PhotoDetailLayer extends StatefulWidget {
  const _PhotoDetailLayer({
    super.key,
    required this.photo,
    required this.transformation,
    required this.dragOffset,
    required this.showTiles,
    required this.onFitToPixels,
    required this.onReset,
  });

  final _ZoomablePhoto photo;
  final TransformationController transformation;
  final double dragOffset;
  final bool showTiles;
  final void Function(Size imageSize, Offset? focal) onFitToPixels;
  final VoidCallback onReset;

  @override
  State<_PhotoDetailLayer> createState() => _PhotoDetailLayerState();
}

class _PhotoDetailLayerState extends State<_PhotoDetailLayer> {
  late final PhotoDetailController _controller;
  final Map<PhotoTile, ImageProvider> _providers = <PhotoTile, ImageProvider>{};
  Timer? _settle;
  Timer? _dwell;
  bool _pixelMode = false;
  Offset? _pendingFocal;

  Size? get imageSize => _controller.imageSize;

  @override
  void initState() {
    super.initState();
    final photo = widget.photo;
    _controller = PhotoDetailController(
      identity: photo.identity,
      loadBytes: _loadBytes,
      isRawOnly: photo.raw,
    )..addListener(_onDetailChanged);
    _controller
      ..onFitToPixels = _fitToPixels
      ..reset(photo.identity, rawOnly: photo.raw);
    widget.transformation.addListener(_onTransformChanged);
    _scheduleDwell();
  }

  @override
  void didUpdateWidget(_PhotoDetailLayer oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.transformation != widget.transformation) {
      oldWidget.transformation.removeListener(_onTransformChanged);
      widget.transformation.addListener(_onTransformChanged);
    }
    if (oldWidget.photo.identity != widget.photo.identity ||
        oldWidget.photo.raw != widget.photo.raw) {
      _settle?.cancel();
      _settle = null;
      _pixelMode = false;
      _pendingFocal = null;
      _controller.onFitToPixels = _fitToPixels;
      _controller.reset(widget.photo.identity, rawOnly: widget.photo.raw);
      _evictUnusedTiles();
      _scheduleDwell();
    }
  }

  Future<Uint8List?> _loadBytes(
    bool raw,
    void Function(double) onProgress,
    bool Function() isActive,
  ) async {
    final photo = widget.photo;
    final local = photo.local;
    if (local != null) {
      final file = await ExportHistoryManager().ensureLocalFile(local);
      final bytes = await file.readAsBytes();
      return bytes.isNotEmpty && isActive() ? bytes : null;
    }

    final group = photo.group;
    final item = raw ? group?.rawItem : group?.primaryItem;
    final driver = photo.driver;
    if (item == null || driver == null || item.size <= 0) return null;
    final cacheKey = cameraCacheKey(item.storageId, item.handle);
    try {
      final exported = ExportHistoryManager().findExportedItem(
        item.fileName,
        sourceKey: ExportHistoryManager.sourceKey(
          item.storageId,
          item.fileName,
          item.size,
          item.captureDate,
        ),
      );
      if (exported != null) {
        final file = await ExportHistoryManager().ensureLocalFile(exported);
        final bytes = await file.readAsBytes();
        if (bytes.length == item.size && isActive()) return bytes;
      }
    } catch (_) {
      // A missing local copy is re-read from the camera below.
    }
    if (!isActive() || !driver.isConnected) return null;
    if (!raw) {
      final cached = photo.cache?[cacheKey];
      if (cached != null && cached.length == item.size) return cached;
    }

    // JPEG detail uses the same per-file range keys as background loading and
    // full-screen prefetch. Sharing that path lets CameraReads merge duplicate
    // PTP work instead of issuing a second, differently-keyed download.
    try {
      final bytes = await _readCameraOriginal(
        driver,
        item,
        isActive: isActive,
        onProgress: (done, total) {
          if (isActive() && total > 0) onProgress(done / total);
        },
      );
      if (!isActive() || bytes.length != item.size) return null;
      photo.cache?[cacheKey] = bytes;
      return bytes;
    } on CameraReadCancelled {
      return null;
    }
  }

  void _onDetailChanged() {
    if (!mounted) return;
    _evictUnusedTiles();
    setState(() {});
    _onTransformChanged();
  }

  void _evictUnusedTiles() {
    final live = _controller.tiles.toSet();
    _providers.removeWhere((tile, provider) {
      if (live.contains(tile)) return false;
      unawaited(provider.evict());
      return true;
    });
  }

  void _scheduleDwell() {
    _dwell?.cancel();
    final photo = widget.photo;
    if (!photo.raw ||
        photo.video ||
        AppSettings.instance.rawLoadMode != RawLoadMode.dwell) {
      return;
    }
    _dwell = Timer(const Duration(seconds: 1), () {
      if (mounted) unawaited(_inspect(raw: true));
    });
  }

  void _fitToPixels(Size size) {
    widget.onFitToPixels(size, _pendingFocal);
    _pendingFocal = null;
  }

  Future<void> _inspect({
    required bool raw,
    bool fitToPixels = false,
    Offset? focal,
  }) async {
    _dwell?.cancel();
    _pendingFocal = focal;
    final loaded = await _controller.inspect(
      raw: raw,
      fitToPixels: fitToPixels,
    );
    if (!mounted || !loaded) return;
    if (fitToPixels) {
      setState(() => _pixelMode = true);
    }
    _onTransformChanged();
  }

  void _togglePixelInspection() {
    if (_pixelMode) {
      leavePixelMode();
      widget.onReset();
      return;
    }
    unawaited(_inspect(raw: widget.photo.raw, fitToPixels: true));
  }

  void leavePixelMode() {
    if (!_pixelMode || !mounted) return;
    setState(() => _pixelMode = false);
  }

  void inspectOriginal({Offset? focal}) {
    unawaited(_inspect(raw: widget.photo.raw, fitToPixels: true, focal: focal));
  }

  void _onTransformChanged() {
    final scale = widget.transformation.value.getMaxScaleOnAxis();
    final zoomed = (scale - 1).abs() > 0.01;
    if (!zoomed && !_pixelMode) {
      _settle?.cancel();
      _settle = null;
      return;
    }
    _settle?.cancel();
    _settle = Timer(const Duration(milliseconds: 80), () {
      if (!mounted) return;
      final currentScale = widget.transformation.value.getMaxScaleOnAxis();
      _requestAutoDetail(currentScale);
      _requestVisibleTiles();
    });
  }

  void _requestAutoDetail(double scale) {
    if (!(scale > 1.01) || _controller.ready || _controller.loading) return;
    final prefs = AppSettings.instance;
    final photo = widget.photo;
    if (photo.video) return;
    if (photo.raw) {
      if (prefs.rawLoadMode == RawLoadMode.zoom) {
        unawaited(_inspect(raw: true));
      }
    } else if (prefs.autoDetail) {
      unawaited(_inspect(raw: false));
    }
  }

  void _requestVisibleTiles() {
    final image = _controller.imageSize;
    if (!_controller.ready || image == null || !mounted) return;
    final viewport = context.size;
    if (viewport == null || viewport.isEmpty) return;
    final fitted = Alignment.center.inscribe(
      applyBoxFit(BoxFit.contain, image, viewport).destination,
      Offset.zero & viewport,
    );
    final matrix = widget.transformation.value;
    final sceneVisible = MatrixUtils.transformRect(
      Matrix4.inverted(matrix),
      Offset.zero & viewport,
    );
    final left = (sceneVisible.left - fitted.left) / fitted.width;
    final top = (sceneVisible.top - fitted.top) / fitted.height;
    final right = (sceneVisible.right - fitted.left) / fitted.width;
    final bottom = (sceneVisible.bottom - fitted.top) / fitted.height;
    final source = Rect.fromLTRB(
      left * image.width,
      top * image.height,
      right * image.width,
      bottom * image.height,
    );
    final scale = matrix.getMaxScaleOnAxis();
    final pixelsPerSource =
        scale *
        fitted.width /
        image.width *
        MediaQuery.devicePixelRatioOf(context);
    _controller.ensureVisible(source, pixelsPerSource);
  }

  @override
  void dispose() {
    _dwell?.cancel();
    _settle?.cancel();
    widget.transformation.removeListener(_onTransformChanged);
    _controller
      ..removeListener(_onDetailChanged)
      ..dispose();
    for (final provider in _providers.values) {
      unawaited(provider.evict());
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final photo = widget.photo;
    return Stack(
      fit: StackFit.expand,
      children: <Widget>[
        if (_controller.tiles.isNotEmpty && widget.showTiles)
          IgnorePointer(
            child: Transform.translate(
              offset: Offset(0, widget.dragOffset),
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final image = _controller.imageSize;
                  if (image == null) return const SizedBox.shrink();
                  final fitted = Alignment.center.inscribe(
                    applyBoxFit(
                      BoxFit.contain,
                      image,
                      constraints.biggest,
                    ).destination,
                    Offset.zero & constraints.biggest,
                  );
                  final scale = fitted.width / image.width;
                  return ValueListenableBuilder<Matrix4>(
                    valueListenable: widget.transformation,
                    child: Stack(
                      clipBehavior: Clip.none,
                      children: <Widget>[
                        for (final tile in _controller.tiles)
                          Positioned.fromRect(
                            rect: Rect.fromLTRB(
                              fitted.left + tile.rect.left * scale,
                              fitted.top + tile.rect.top * scale,
                              fitted.left + tile.rect.right * scale,
                              fitted.top + tile.rect.bottom * scale,
                            ),
                            child: Image(
                              image: _providers.putIfAbsent(
                                tile,
                                () => MemoryImage(tile.bytes),
                              ),
                              fit: BoxFit.fill,
                              filterQuality: FilterQuality.medium,
                              gaplessPlayback: true,
                            ),
                          ),
                      ],
                    ),
                    builder: (context, matrix, child) => Transform(
                      key: const ValueKey<String>('photo-detail-tile-layer'),
                      transform: matrix,
                      child: child,
                    ),
                  );
                },
              ),
            ),
          ),
        if ((photo.controls || _controller.loading) && !photo.video)
          Positioned(
            top: MediaQuery.paddingOf(context).top + 60,
            left: 14,
            right: 14,
            child: Align(
              alignment: Alignment.centerLeft,
              child: Material(
                color: ZSwatch.black54,
                borderRadius: BorderRadius.circular(22),
                clipBehavior: Clip.antiAlias,
                child: _buildInspectionControls(context, l10n),
              ),
            ),
          ),
      ],
    );
  }

  Widget _buildInspectionControls(BuildContext context, AppLocalizations l10n) {
    final photo = widget.photo;
    if (_controller.loading) {
      return Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Padding(
            padding: const EdgeInsets.only(left: 12),
            child: SizedBox.square(
              dimension: 18,
              child: CircularProgressIndicator(
                value: _controller.progress > 0 ? _controller.progress : null,
                strokeWidth: 2,
                color: ZSwatch.pureWhite,
              ),
            ),
          ),
          TextButton(
            onPressed: _controller.cancel,
            child: Text(
              l10n.commonCancel,
              style: const TextStyle(color: ZSwatch.pureWhite),
            ),
          ),
        ],
      );
    }
    if (_controller.failed) {
      return TextButton.icon(
        onPressed: () =>
            _inspect(raw: _controller.sourceIsRaw, fitToPixels: true),
        icon: const Icon(Icons.refresh, color: ZSwatch.pureWhite, size: 18),
        label: Text(
          l10n.commonRetry,
          style: const TextStyle(color: ZSwatch.pureWhite),
        ),
      );
    }
    final group = photo.group;
    return Wrap(
      crossAxisAlignment: WrapCrossAlignment.center,
      children: <Widget>[
        TextButton.icon(
          onPressed: _togglePixelInspection,
          icon: const Icon(
            Icons.center_focus_strong_outlined,
            color: ZSwatch.pureWhite,
            size: 18,
          ),
          label: Text(
            _pixelMode ? l10n.commonReset : l10n.originalPixels,
            style: const TextStyle(color: ZSwatch.pureWhite),
          ),
        ),
        if (group?.isRawAndJpeg == true)
          TextButton(
            onPressed: () =>
                _inspect(raw: !_controller.sourceIsRaw, fitToPixels: true),
            child: Text(
              _controller.sourceIsRaw ? 'JPEG' : l10n.originalRaw,
              style: const TextStyle(color: ZSwatch.pureWhite),
            ),
          ),
        if (photo.raw)
          Padding(
            padding: const EdgeInsets.only(right: 12),
            child: Text(
              _controller.ready && _controller.sourceIsRaw
                  ? l10n.originalRaw
                  : l10n.previewOnly,
              style: const TextStyle(color: ZSwatch.white70, fontSize: 11),
            ),
          ),
      ],
    );
  }
}
