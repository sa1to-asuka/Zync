part of '../gallery_screen.dart';

const double _photoElasticLimit = 0.4;

/// Adds a small, bounded overshoot past the configured zoom limit while the
/// gesture is still active. Release snaps back to [maxScale].
double photoGestureScale(
  double requested, {
  required double minScale,
  required double maxScale,
}) {
  if (requested <= maxScale) {
    return requested.clamp(minScale, maxScale).toDouble();
  }
  final excess = requested - maxScale;
  return maxScale + _photoElasticLimit * excess / (1 + excess);
}

/// The viewer owns the whole pointer sequence, including fingers added while
/// a page is moving. Only a horizontal drag at fit scale drives the pager.
class _ZoomablePhoto extends StatefulWidget {
  const _ZoomablePhoto({
    super.key,
    required this.pages,
    required this.onTap,
    required this.child,
    required this.controls,
    this.group,
    this.driver,
    this.cache,
    this.local,
  });

  final PageController pages;
  final VoidCallback onTap;
  final Widget child;
  final bool controls;
  final CameraMediaGroup? group;
  final CameraDriver? driver;
  final LruImageCache? cache;
  final ExportedMediaItem? local;

  Object? get identity => local ?? group;
  bool get raw => local?.isRaw ?? group?.isRawOnly ?? false;
  bool get video => local?.isVideo ?? group?.isVideo ?? false;

  @override
  State<_ZoomablePhoto> createState() => _ZoomablePhotoState();
}

enum _PhotoDrag { undecided, page, dismiss, image }

class _ZoomablePhotoState extends State<_ZoomablePhoto>
    with SingleTickerProviderStateMixin {
  final _controller = TransformationController();
  final _pointers = <int, Offset>{};
  final GlobalKey<_PhotoDetailLayerState> _detailKey =
      GlobalKey<_PhotoDetailLayerState>();
  double _pixelZoom = 1;
  double get _minScale => math.min(1.0, _pixelZoom);
  double get _maxScale =>
      math.max(AppSettings.instance.maxPhotoScale, _pixelZoom).toDouble();
  bool _multiTouch = false;
  bool _pageSettling = false;
  ScrollPosition? _settlingPagePosition;
  late Offset _sceneAnchor;
  late double _startScale;
  late double _startSpan;
  Size? _imageSize;
  late final _zoom = AnimationController(vsync: this, duration: ZMotion.medium)
    ..addListener(_animateZoom);
  late Matrix4Tween _motion;
  Offset _tapPosition = Offset.zero;
  Offset? _pendingDoubleTap;
  int _doubleTapWaitGeneration = 0;
  late Offset _start;
  late VelocityTracker _velocity;
  late int _startPage;
  _PhotoDrag _mode = _PhotoDrag.undecided;
  Drag? _pageDrag;
  double _dragOffset = 0;
  bool _trackpadActive = false;
  double _trackpadStartScale = 1;
  Offset _trackpadSceneAnchor = Offset.zero;
  Offset _trackpadStartFocal = Offset.zero;
  Offset _trackpadFocal = Offset.zero;

  bool get _isZoomed =>
      (_controller.value.getMaxScaleOnAxis() - 1).abs() > 0.001;

  @override
  void dispose() {
    _stopTrackingPageSettle();
    _zoom.dispose();
    _controller.dispose();
    super.dispose();
  }

  @override
  void didUpdateWidget(_ZoomablePhoto oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.identity != widget.identity || oldWidget.raw != widget.raw) {
      _zoom.stop();
      _controller.value = Matrix4.identity();
      _pixelZoom = 1;
      _imageSize = null;
      _cancelPendingDoubleTap();
      // PageView reports the next photo at the midpoint of an active drag.
      // Keep the pointer sequence so its release can settle or cancel the page.
    }
  }

  void _trackPageSettle() {
    final position = widget.pages.position;
    if (identical(_settlingPagePosition, position)) return;
    _stopTrackingPageSettle();
    _settlingPagePosition = position;
    position.isScrollingNotifier.addListener(_onPageScrollChanged);
  }

  void _onPageScrollChanged() {
    if (_settlingPagePosition?.isScrollingNotifier.value == true) return;
    _finishPageSettle();
  }

  void _finishPageSettle() {
    _stopTrackingPageSettle();
    if (mounted && _pageSettling) {
      setState(() => _pageSettling = false);
    }
  }

  void _stopTrackingPageSettle() {
    final position = _settlingPagePosition;
    if (position != null) {
      position.isScrollingNotifier.removeListener(_onPageScrollChanged);
    }
    _settlingPagePosition = null;
  }

  void _fitToPixels(Size image, Offset? focal) {
    if (!mounted) return;
    final viewport = context.findRenderObject()! as RenderBox;
    final focalPoint = focal ?? viewport.size.center(Offset.zero);
    final scenePoint = _controller.toScene(focalPoint);
    _imageSize = image;
    _pixelZoom = photoPixelZoom(
      image,
      viewport.size,
      MediaQuery.devicePixelRatioOf(context),
    );
    _animateTo(_transform(_pixelZoom, scenePoint, focalPoint));
  }

  void _animateZoom() {
    final t = ZMotion.emphasizedDecelerate.transform(_zoom.value);
    _controller.value = _motion.transform(t);
  }

  void _animateTo(Matrix4 target) {
    if (ZMotion.isDisabled(context)) {
      _controller.value = target;
      return;
    }
    _motion = Matrix4Tween(begin: _controller.value, end: target);
    _zoom.forward(from: 0);
  }

  double get _doubleTapScale {
    final scale = AppSettings.instance.doubleTapScale;
    return scale == 0 && (widget.raw || widget.video) ? 2.2 : scale;
  }

  void _toggleZoom() {
    if (_multiTouch || _pointers.isNotEmpty) return;
    _readImageSize();
    final doubleTapZoom = _doubleTapScale;
    if (!_isZoomed && doubleTapZoom == 0) {
      _detailKey.currentState?.inspectOriginal(focal: _tapPosition);
      return;
    }
    if (_imageSize == null) {
      _pendingDoubleTap = _tapPosition;
      _waitForImageSize();
      return;
    }
    _cancelPendingDoubleTap();
    if (_isZoomed) {
      _pixelZoom = 1;
      _detailKey.currentState?.leavePixelMode();
      _animateTo(Matrix4.identity());
    } else {
      _animateTo(_transform(doubleTapZoom, _tapPosition, _tapPosition));
    }
  }

  void _waitForImageSize([int attempt = 0]) {
    final generation = _doubleTapWaitGeneration;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted ||
          generation != _doubleTapWaitGeneration ||
          _pendingDoubleTap == null) {
        return;
      }
      _readImageSize();
      if (_imageSize == null) {
        if (attempt < 120) {
          _waitForImageSize(attempt + 1);
        } else {
          _pendingDoubleTap = null;
        }
        return;
      }
      final focal = _pendingDoubleTap!;
      _pendingDoubleTap = null;
      if (_isZoomed) return;
      final doubleTapZoom = _doubleTapScale;
      if (doubleTapZoom == 0) {
        _detailKey.currentState?.inspectOriginal(focal: focal);
      } else {
        _animateTo(_transform(doubleTapZoom, focal, focal));
      }
    });
  }

  void _cancelPendingDoubleTap() {
    _pendingDoubleTap = null;
    _doubleTapWaitGeneration++;
  }

  // Read the decoded frame only at the start of an interaction. This also
  // works when a camera thumbnail has been replaced by the full image.
  void _readImageSize() {
    _imageSize = _detailKey.currentState?.imageSize;
    final viewport = context.findRenderObject()! as RenderBox;
    void visit(RenderObject node) {
      if (_imageSize != null) return;
      if (node is RenderImage && node.image != null) {
        final center = node.localToGlobal(
          node.size.center(Offset.zero),
          ancestor: viewport,
        );
        if (!_isZoomed && !(Offset.zero & viewport.size).contains(center)) {
          return;
        }
        final frame = node.image!;
        _imageSize = Size(frame.width.toDouble(), frame.height.toDouble());
      } else {
        node.visitChildren(visit);
      }
    }

    visit(viewport);
  }

  Matrix4 _transform(double scale, Offset scenePoint, Offset focalPoint) {
    final zoom = scale.clamp(_minScale, _maxScale).toDouble();
    return _matrixForScale(zoom, scenePoint, focalPoint);
  }

  Matrix4 _matrixForScale(double zoom, Offset scenePoint, Offset focalPoint) {
    final size = context.size!;
    final fitted = applyBoxFit(
      BoxFit.contain,
      _imageSize ?? size,
      size,
    ).destination;
    final shift = focalPoint - scenePoint * zoom;
    // Letterboxed axes stay centered until the image fills that dimension.
    double bound(double value, double viewport, double image) {
      final center = viewport * (1 - zoom) / 2;
      final extent = math.max(0.0, (image * zoom - viewport) / 2);
      return value.clamp(center - extent, center + extent);
    }

    return Matrix4.diagonal3Values(zoom, zoom, 1)..setTranslationRaw(
      bound(shift.dx, size.width, fitted.width),
      bound(shift.dy, size.height, fitted.height),
      0,
    );
  }

  (Offset, double) _focalAndSpan() {
    final points = _pointers.values.iterator..moveNext();
    final a = points.current;
    if (!points.moveNext()) return (a, 1);
    final b = points.current;
    return ((a + b) / 2, math.max(8.0, (a - b).distance));
  }

  void _rebaseImage() {
    _readImageSize();
    final (focal, span) = _focalAndSpan();
    _sceneAnchor = _controller.toScene(focal);
    _startSpan = span;
    // Once a finger leaves a pinch, continue from the bounded scale. Any
    // remaining overshoot is a temporary visual-only rubber band and must not
    // become the base for another damped scale.
    _startScale = _controller.value
        .getMaxScaleOnAxis()
        .clamp(_minScale, _maxScale)
        .toDouble();
  }

  void _moveImage() {
    final (focal, span) = _focalAndSpan();
    final requested = _startScale * span / _startSpan;
    final displayed = photoGestureScale(
      requested,
      minScale: _minScale,
      maxScale: _maxScale,
    );
    _controller.value = _matrixForScale(displayed, _sceneAnchor, focal);
    // Reverse a drag immediately at a boundary, without retracing overshoot.
    if (_pointers.length == 1) _sceneAnchor = _controller.toScene(focal);
  }

  bool _settleElasticScale(Offset focalPoint) {
    final scale = _controller.value.getMaxScaleOnAxis();
    if (scale <= _maxScale + 0.001 && scale >= _minScale - 0.001) {
      return false;
    }
    final scenePoint = _controller.toScene(focalPoint);
    _animateTo(_transform(scale, scenePoint, focalPoint));
    return true;
  }

  void _onPointerDown(PointerDownEvent event) {
    _zoom.stop();
    _cancelPendingDoubleTap();
    if (_pageSettling) {
      _stopTrackingPageSettle();
      setState(() => _pageSettling = false);
    }
    _pointers[event.pointer] = event.localPosition;
    final pages = widget.pages;
    if (_pointers.length == 1) {
      _multiTouch = false;
      _start = event.localPosition;
      _startPage = pages.page!.round();
      if (pages.position.isScrollingNotifier.value) {
        pages.jumpToPage(_startPage);
      }
      _velocity = VelocityTracker.withKind(event.kind)
        ..addPosition(event.timeStamp, event.position);
      _mode = _isZoomed ? _PhotoDrag.image : _PhotoDrag.undecided;
      if (_isZoomed) _rebaseImage();
      return;
    }
    _multiTouch = true;
    _mode = _PhotoDrag.image;
    if (_pageDrag != null) {
      _pageDrag?.cancel();
      _pageDrag = null;
      pages.jumpToPage(_startPage);
    }
    _rebaseImage();
    if (_dragOffset != 0) setState(() => _dragOffset = 0);
  }

  void _onPointerMove(PointerMoveEvent event) {
    if (!_pointers.containsKey(event.pointer)) return;
    _pointers[event.pointer] = event.localPosition;
    if (!_multiTouch) _velocity.addPosition(event.timeStamp, event.position);
    if (_mode == _PhotoDrag.image) {
      _moveImage();
      return;
    }
    final delta = event.localPosition - _start;
    var dx = event.localDelta.dx;
    if (_mode == _PhotoDrag.undecided) {
      if (delta.distance < 18) return;
      if (delta.dx.abs() > delta.dy.abs()) {
        setState(() {
          _mode = _PhotoDrag.page;
          _pageSettling = true;
        });
        _trackPageSettle();
        _pageDrag = widget.pages.position.drag(
          DragStartDetails(
            globalPosition: event.position,
            kind: event.kind,
            sourceTimeStamp: event.timeStamp,
          ),
          () => _pageDrag = null,
        );
        dx = delta.dx;
      } else {
        _mode = _PhotoDrag.dismiss;
      }
    }
    if (_mode == _PhotoDrag.page) {
      _pageDrag?.update(
        DragUpdateDetails(
          sourceTimeStamp: event.timeStamp,
          globalPosition: event.position,
          delta: Offset(dx, 0),
          primaryDelta: dx,
        ),
      );
    } else if (_mode == _PhotoDrag.dismiss) {
      final offset = math.max(0.0, delta.dy);
      if (offset != _dragOffset) setState(() => _dragOffset = offset);
    }
  }

  void _onPointerEnd(PointerEvent event) {
    final lastPosition = _pointers.remove(event.pointer);
    if (lastPosition == null) return;
    if (_pointers.isNotEmpty) {
      _rebaseImage();
      return;
    }
    final wasMultiTouch = _multiTouch;
    _multiTouch = false;
    if (_settleElasticScale(lastPosition)) {
      _mode = _PhotoDrag.undecided;
      return;
    }
    if (wasMultiTouch || _mode == _PhotoDrag.undecided) {
      _mode = _PhotoDrag.undecided;
      return;
    }
    final cancelled = event is PointerCancelEvent;
    _velocity.addPosition(event.timeStamp, event.position);
    final velocity = _velocity.getVelocity().pixelsPerSecond;
    if (_mode == _PhotoDrag.image &&
        _isZoomed &&
        !cancelled &&
        velocity.distance > 150) {
      final destination = lastPosition + velocity * 0.085;
      _animateTo(
        _transform(_startScale, _controller.toScene(lastPosition), destination),
      );
    } else if (_mode == _PhotoDrag.page) {
      if (cancelled) {
        _finishPageSettle();
        widget.pages.jumpToPage(_startPage);
      } else {
        final vx = velocity.dx.clamp(-8000.0, 8000.0);
        _pageDrag?.end(
          DragEndDetails(
            velocity: Velocity(pixelsPerSecond: Offset(vx, 0)),
            primaryVelocity: vx,
          ),
        );
        _pageDrag = null;
        if (widget.pages.position.isScrollingNotifier.value == false) {
          _finishPageSettle();
        }
      }
    } else if (_mode == _PhotoDrag.dismiss) {
      final distance = _dragOffset;
      setState(() => _dragOffset = 0);
      if (!cancelled &&
          (distance > 120 || (distance > 40 && velocity.dy > 800))) {
        if (ModalRoute.isCurrentOf(context) == true &&
            Navigator.canPop(context)) {
          Navigator.pop(context);
        }
      }
    }
  }

  void _onPointerSignal(PointerSignalEvent event) {
    if (event is! PointerScrollEvent || _pointers.isNotEmpty) return;
    _zoom.stop();
    _readImageSize();
    final oldScale = _controller.value
        .getMaxScaleOnAxis()
        .clamp(_minScale, _maxScale)
        .toDouble();
    final factor = math.pow(1.0018, -event.scrollDelta.dy).toDouble();
    final nextScale = (oldScale * factor).clamp(_minScale, _maxScale);
    if ((nextScale - oldScale).abs() < 0.0001) return;
    final focal = event.localPosition;
    final scenePoint = _controller.toScene(focal);
    _animateTo(_transform(nextScale, scenePoint, focal));
  }

  void _onPanZoomStart(PointerPanZoomStartEvent event) {
    _zoom.stop();
    _readImageSize();
    _trackpadActive = true;
    _trackpadStartScale = _controller.value
        .getMaxScaleOnAxis()
        .clamp(_minScale, _maxScale)
        .toDouble();
    _trackpadStartFocal = event.localPosition;
    _trackpadFocal = event.localPosition;
    _trackpadSceneAnchor = _controller.toScene(event.localPosition);
  }

  void _onPanZoomUpdate(PointerPanZoomUpdateEvent event) {
    if (!_trackpadActive) return;
    final requested = _trackpadStartScale * event.scale;
    final displayed = photoGestureScale(
      requested,
      minScale: _minScale,
      maxScale: _maxScale,
    );
    final focal = _trackpadStartFocal + event.localPan;
    _trackpadFocal = focal;
    _controller.value = _matrixForScale(displayed, _trackpadSceneAnchor, focal);
  }

  void _onPanZoomEnd(PointerPanZoomEndEvent event) {
    if (!_trackpadActive) return;
    _trackpadActive = false;
    _settleElasticScale(_trackpadFocal);
  }

  @override
  Widget build(BuildContext context) {
    return Stack(
      fit: StackFit.expand,
      children: <Widget>[
        Listener(
          behavior: HitTestBehavior.opaque,
          onPointerDown: _onPointerDown,
          onPointerMove: _onPointerMove,
          onPointerUp: _onPointerEnd,
          onPointerCancel: _onPointerEnd,
          onPointerSignal: _onPointerSignal,
          onPointerPanZoomStart: _onPanZoomStart,
          onPointerPanZoomUpdate: _onPanZoomUpdate,
          onPointerPanZoomEnd: _onPanZoomEnd,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () {
              if (!_multiTouch && _pointers.isEmpty) widget.onTap();
            },
            onDoubleTapDown: (details) => _tapPosition = details.localPosition,
            onDoubleTap: _toggleZoom,
            child: AnimatedContainer(
              duration: _dragOffset == 0
                  ? ZMotion.resolve(context, ZMotion.fast)
                  : Duration.zero,
              curve: ZMotion.emphasizedDecelerate,
              transform: Matrix4.translationValues(0, _dragOffset, 0),
              child: InteractiveViewer(
                transformationController: _controller,
                // Raw touch starts with the very first span. Let the viewer
                // normalize wheel / trackpad gestures through its callbacks.
                panEnabled: false,
                scaleEnabled: false,
                minScale: 1.0,
                maxScale: AppSettings.instance.maxPhotoScale,
                child: widget.child,
              ),
            ),
          ),
        ),
        if (!widget.video && !widget.raw)
          _PhotoDetailLayer(
            key: _detailKey,
            photo: widget,
            transformation: _controller,
            dragOffset: _dragOffset,
            showTiles: !_pageSettling,
            onFitToPixels: _fitToPixels,
          ),
      ],
    );
  }
}
