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
  });

  final _ZoomablePhoto photo;
  final TransformationController transformation;
  final double dragOffset;
  final bool showTiles;
  final void Function(Size imageSize, Offset? focal) onFitToPixels;

  @override
  State<_PhotoDetailLayer> createState() => _PhotoDetailLayerState();
}

class _PhotoDetailLayerState extends State<_PhotoDetailLayer> {
  late final PhotoDetailController _controller;
  Map<PhotoTile, ui.Image> _displayedTiles = {};
  List<PhotoTile> _requestedTiles = const [];
  int _tileGeneration = 0;
  Timer? _settle;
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
    )..addListener(_onDetailChanged);
    _controller.onFitToPixels = _fitToPixels;
    widget.transformation.addListener(_onTransformChanged);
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
      _controller.reset(widget.photo.identity);
    }
  }

  Future<Uint8List?> _loadBytes(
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
    final item = group?.jpegItem;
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
    final cached = photo.cache?[cacheKey];
    if (cached != null && cached.length == item.size) return cached;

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
    final tiles = _controller.tiles;
    if (!listEquals(tiles, _requestedTiles)) {
      _requestedTiles = tiles;
      final generation = ++_tileGeneration;
      if (tiles.isEmpty) {
        _replaceTiles({});
      } else {
        unawaited(_decodeTiles(tiles, generation));
      }
    }
    setState(() {});
  }

  Future<void> _decodeTiles(List<PhotoTile> tiles, int generation) async {
    final decoded = <PhotoTile, ui.Image>{};
    try {
      for (final tile in tiles) {
        decoded[tile] =
            _displayedTiles[tile]?.clone() ??
            await decodeImageFromList(tile.bytes);
        if (!mounted || generation != _tileGeneration) return;
      }
      setState(() => _replaceTiles(Map.of(decoded)));
      decoded.clear();
    } catch (_) {
      // Keep the previous complete layer if a region fails to decode.
    } finally {
      for (final image in decoded.values) {
        image.dispose();
      }
    }
  }

  void _replaceTiles(Map<PhotoTile, ui.Image> next) {
    for (final image in _displayedTiles.values) {
      image.dispose();
    }
    _displayedTiles = next;
  }

  void _fitToPixels(Size size) {
    widget.onFitToPixels(size, _pendingFocal);
    _pendingFocal = null;
  }

  Future<void> _inspect({bool fitToPixels = false, Offset? focal}) async {
    _pendingFocal = focal;
    final loaded = await _controller.inspect(fitToPixels: fitToPixels);
    if (!mounted || !loaded) return;
    if (fitToPixels) {
      setState(() => _pixelMode = true);
    }
    _onTransformChanged();
  }

  void leavePixelMode() {
    if (!_pixelMode || !mounted) return;
    setState(() => _pixelMode = false);
  }

  void inspectOriginal({Offset? focal}) {
    unawaited(_inspect(fitToPixels: true, focal: focal));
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
    if (AppSettings.instance.autoDetail && !_controller.failed) {
      unawaited(_inspect());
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
    _settle?.cancel();
    widget.transformation.removeListener(_onTransformChanged);
    _controller
      ..removeListener(_onDetailChanged)
      ..dispose();
    _replaceTiles({});
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final photo = widget.photo;
    return Stack(
      fit: StackFit.expand,
      children: <Widget>[
        if (_displayedTiles.isNotEmpty && widget.showTiles)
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
                        for (final MapEntry(key: tile, value: frame)
                            in _displayedTiles.entries)
                          Positioned.fromRect(
                            key: ObjectKey(tile),
                            rect: Rect.fromLTRB(
                              fitted.left + tile.rect.left * scale,
                              fitted.top + tile.rect.top * scale,
                              fitted.left + tile.rect.right * scale,
                              fitted.top + tile.rect.bottom * scale,
                            ),
                            child: RawImage(
                              image: frame,
                              fit: BoxFit.fill,
                              filterQuality: FilterQuality.medium,
                            ),
                          ),
                      ],
                    ),
                    builder: (context, matrix, child) => Transform(
                      key: const ValueKey<String>('photo-detail-tile-layer'),
                      transform: matrix,
                      child: Offstage(
                        offstage:
                            !_pixelMode && matrix.getMaxScaleOnAxis() <= 1.01,
                        child: child,
                      ),
                    ),
                  );
                },
              ),
            ),
          ),
        if (_controller.loading || (photo.controls && _controller.failed))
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
    return TextButton.icon(
      onPressed: () =>
          _inspect(fitToPixels: _pendingFocal != null, focal: _pendingFocal),
      icon: const Icon(Icons.refresh, color: ZSwatch.pureWhite, size: 18),
      label: Text(
        l10n.commonRetry,
        style: const TextStyle(color: ZSwatch.pureWhite),
      ),
    );
  }
}
