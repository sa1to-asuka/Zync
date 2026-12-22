part of '../gallery_screen.dart';

/// The viewer owns the whole pointer sequence, including fingers added while
/// a page is moving. Only a horizontal drag at fit scale drives the pager.
class _ZoomablePhoto extends StatefulWidget {
  const _ZoomablePhoto({
    super.key,
    required this.pages,
    required this.onTap,
    required this.child,
  });

  final PageController pages;
  final VoidCallback onTap;
  final Widget child;

  @override
  State<_ZoomablePhoto> createState() => _ZoomablePhotoState();
}

enum _PhotoDrag { undecided, page, dismiss, image }

class _ZoomablePhotoState extends State<_ZoomablePhoto>
    with SingleTickerProviderStateMixin {
  final _controller = TransformationController();
  final _pointers = <int, Offset>{};
  static const _maxScale = 4.5;
  bool _multiTouch = false;
  late Offset _sceneAnchor;
  late double _startScale;
  late double _startSpan;
  Size? _imageSize;
  late final _zoom = AnimationController(vsync: this, duration: ZMotion.medium)
    ..addListener(_animateZoom);
  late Matrix4Tween _motion;
  Offset _tapPosition = Offset.zero;
  late Offset _start;
  late VelocityTracker _velocity;
  late int _startPage;
  _PhotoDrag _mode = _PhotoDrag.undecided;
  Drag? _pageDrag;
  double _dragOffset = 0;

  bool get _isZoomed => _controller.value.getMaxScaleOnAxis() > 1.001;

  @override
  void dispose() {
    _zoom.dispose();
    _controller.dispose();
    super.dispose();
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

  void _toggleZoom() {
    if (_multiTouch || _pointers.isNotEmpty) return;
    _readImageSize();
    _animateTo(
      _isZoomed
          ? Matrix4.identity()
          : _transform(2.2, _tapPosition, _tapPosition),
    );
  }

  // Read the decoded frame only at the start of an interaction. This also
  // works when a camera thumbnail has been replaced by the full image.
  void _readImageSize() {
    _imageSize = null;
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
    final size = context.size!;
    final fitted = applyBoxFit(
      BoxFit.contain,
      _imageSize ?? size,
      size,
    ).destination;
    final zoom = scale.clamp(1.0, _maxScale);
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
    _startScale = _controller.value.getMaxScaleOnAxis();
  }

  void _moveImage() {
    final (focal, span) = _focalAndSpan();
    final scale = _startScale * span / _startSpan;
    _controller.value = _transform(scale, _sceneAnchor, focal);
    // Reverse a drag immediately at a boundary, without retracing overshoot.
    if (_pointers.length == 1) _sceneAnchor = _controller.toScene(focal);
    if (scale > _maxScale || scale < 1) {
      _startScale = scale.clamp(1.0, _maxScale);
      _startSpan = span;
      _sceneAnchor = _controller.toScene(focal);
    }
  }

  void _onPointerDown(PointerDownEvent event) {
    _zoom.stop();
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
    if (_pageDrag != null) pages.jumpToPage(_startPage);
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
        _mode = _PhotoDrag.page;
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
    if (_multiTouch || _mode == _PhotoDrag.undecided) return;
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
        widget.pages.jumpToPage(_startPage);
      } else {
        final vx = velocity.dx.clamp(-8000.0, 8000.0);
        _pageDrag?.end(
          DragEndDetails(
            velocity: Velocity(pixelsPerSecond: Offset(vx, 0)),
            primaryVelocity: vx,
          ),
        );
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

  @override
  Widget build(BuildContext context) {
    return Listener(
      behavior: HitTestBehavior.opaque,
      onPointerDown: _onPointerDown,
      onPointerMove: _onPointerMove,
      onPointerUp: _onPointerEnd,
      onPointerCancel: _onPointerEnd,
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
            maxScale: _maxScale,
            onInteractionStart: (details) {
              if (_pointers.isNotEmpty) return;
              _zoom.stop();
              _readImageSize();
              _sceneAnchor = _controller.toScene(details.localFocalPoint);
              _startScale = _controller.value.getMaxScaleOnAxis();
            },
            onInteractionUpdate: (details) {
              if (_pointers.isNotEmpty) return;
              _controller.value = _transform(
                _startScale * details.scale,
                _sceneAnchor,
                details.localFocalPoint,
              );
            },
            child: widget.child,
          ),
        ),
      ),
    );
  }
}
