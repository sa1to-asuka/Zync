part of '../gallery_screen.dart';

/// URI 媒体与旧路径共用的图片组件：
/// - 优先命中 [ExportHistoryManager] 同步内存缓存，切 Tab 与缩放重建零闪烁；
/// - 加载中仅展示柔和纯底色占位，绝不闪现破损图标；
/// - 仅在真正读取/解码失败时展示 [errorBuilder] 或破损图标。
class ExportedMediaImage extends StatefulWidget {
  final ExportedMediaItem item;
  final BoxFit fit;
  final int? cacheWidth;
  final int retryGeneration;
  final bool showVideoOverlay;
  final ImageErrorWidgetBuilder? errorBuilder;

  const ExportedMediaImage({
    super.key,
    required this.item,
    this.fit = BoxFit.contain,
    this.cacheWidth,
    this.retryGeneration = 0,
    this.showVideoOverlay = true,
    this.errorBuilder,
  });

  @override
  State<ExportedMediaImage> createState() => _ExportedMediaImageState();
}

class _ExportedMediaImageState extends State<ExportedMediaImage> {
  Future<Object?>? _preview;
  Object? _initialPreview;
  bool _retried = false;
  int _revision = 0;

  bool get _useGridThumb =>
      widget.fit == BoxFit.cover &&
      !widget.item.isVideo &&
      widget.item.mediaUri?.startsWith('content://') == true;

  Future<Object?> _loadPreview(ExportedMediaItem item, int width) async {
    final history = ExportHistoryManager();
    if (item.isVideo) {
      final target = item.mediaUri ?? item.file.path;
      final path = await CameraNativeBridge.getVideoThumbnail(
        target,
        width: width,
        height: width,
      );
      if (path == null || path.isEmpty) return null;
      final file = File(path);
      if (!await file.exists()) return null;
      history.cacheVideoThumb(item, file);
      return file;
    }
    if (_useGridThumb && !_retried) {
      final thumb = await history.gridThumbnail(item);
      if (thumb != null) return thumb;
    }
    final file = await history.ensureLocalFile(item);
    if (!item.isRaw) return file;
    final bytes = await RawPreviewExtractor.extractEmbeddedJpeg(
      await file.readAsBytes(),
    );
    if (bytes != null && bytes.isNotEmpty) history.cacheRawPreview(item, bytes);
    return bytes;
  }

  void _reset({bool retry = false}) {
    _revision++;
    _retried = retry;
    final item = widget.item;
    final history = ExportHistoryManager();
    _initialPreview = _useGridThumb
        ? history.peekGridThumb(item)
        : item.isVideo
        ? history.peekVideoThumb(item)
        : item.isRaw
        ? history.peekRawPreview(item)
        : history.peekLocalFile(item);
    // Keep a strong reference for this mounted tile even if the shared LRU
    // evicts the entry while the larger zoom grid is being populated.
    _preview = _initialPreview == null
        ? _loadPreview(item, widget.cacheWidth ?? 360)
        : null;
  }

  @override
  void initState() {
    super.initState();
    _reset();
  }

  @override
  void didUpdateWidget(ExportedMediaImage old) {
    super.didUpdateWidget(old);
    if (old.fit != widget.fit ||
        old.item.mediaUri != widget.item.mediaUri ||
        old.item.file.path != widget.item.file.path ||
        old.item.modifiedTime != widget.item.modifiedTime ||
        old.item.size != widget.item.size ||
        old.retryGeneration != widget.retryGeneration) {
      _reset();
    }
  }

  /// 加载中使用的柔和纯底色占位，绝不展示破损图标避免闪烁。
  Widget _loadingPlaceholder(BuildContext context) =>
      ColoredBox(color: context.zc.surfaceHigh);

  Widget _errorPlaceholder(BuildContext context) =>
      widget.errorBuilder?.call(context, 'no preview', null) ??
      Center(
        child: Icon(
          Icons.broken_image_outlined,
          color: context.zc.textSecondary,
        ),
      );

  Widget _wrapVideoPlayOverlay(BuildContext context, Widget base) {
    final zc = context.zc;
    return Stack(
      fit: StackFit.expand,
      children: [
        base,
        Center(
          child: Container(
            width: 32,
            height: 32,
            decoration: BoxDecoration(
              color: zc.scrim.withAlpha(140),
              shape: BoxShape.circle,
              border: Border.all(color: zc.outline.withAlpha(120), width: 0.8),
            ),
            child: Icon(Icons.play_arrow_rounded, color: zc.onAccent, size: 20),
          ),
        ),
      ],
    );
  }

  Widget _handleFailure(BuildContext context, Object error, StackTrace? stack) {
    if (widget.item.isVideo ||
        _retried ||
        widget.item.mediaUri?.startsWith('content://') != true) {
      return widget.errorBuilder?.call(context, error, stack) ??
          _errorPlaceholder(context);
    }
    final revision = _revision;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || revision != _revision) return;
      ExportHistoryManager().invalidatePreview(widget.item);
      setState(() => _reset(retry: true));
    });
    return _loadingPlaceholder(context);
  }

  Widget _render(Object? preview, BuildContext context) => switch (preview) {
    File file => Image.file(
      file,
      fit: widget.fit,
      cacheWidth: widget.cacheWidth,
      gaplessPlayback: true,
      errorBuilder: _handleFailure,
    ),
    Uint8List bytes when bytes.isNotEmpty => Image.memory(
      bytes,
      fit: widget.fit,
      cacheWidth: widget.cacheWidth,
      gaplessPlayback: true,
      errorBuilder: _handleFailure,
    ),
    _ => _handleFailure(context, 'no preview', null),
  };

  @override
  Widget build(BuildContext context) {
    final preview = _initialPreview;
    final content = preview != null
        ? _render(preview, context)
        : FutureBuilder<Object?>(
            key: ObjectKey(_preview),
            future: _preview,
            builder: (context, snapshot) =>
                snapshot.connectionState == ConnectionState.done
                ? _render(snapshot.data, context)
                : _loadingPlaceholder(context),
          );
    return widget.item.isVideo && widget.showVideoOverlay
        ? _wrapVideoPlayOverlay(context, content)
        : content;
  }
}
