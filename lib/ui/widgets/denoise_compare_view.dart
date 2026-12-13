import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../../engine/editor/photo_edit_controller.dart';
import '../../engine/filter/photo_filter.dart';
import '../../l10n/l10n.dart';
import '../design/design.dart';

/// Decode once, pan the identical source rectangle in two cached textures.
class DenoiseCompareView extends StatefulWidget {
  final PhotoEditController controller;
  final Future<void> Function() prepareSource;
  final Future<void> Function()? prepareComparison;
  final List<double> colorMatrix;
  final Object? effectsKey;
  final bool preparingSource;
  const DenoiseCompareView({
    super.key,
    required this.controller,
    required this.prepareSource,
    this.prepareComparison,
    this.effectsKey,
    this.preparingSource = false,
    this.colorMatrix = PhotoFilterEngine.identityMatrix,
  });
  @override
  State<DenoiseCompareView> createState() => _DenoiseCompareViewState();
}

class _DenoiseCompareViewState extends State<DenoiseCompareView> {
  bool selecting = false, detail = false, busy = false;
  Offset center = const Offset(.5, .5);
  ui.Image? before, after, overview;
  Object? preparedTransform, preparedEffects;
  int revision = 0;
  bool fetching = false, refreshQueued = false;
  bool comparisonFailed = false;
  Timer? debounce;
  bool get waiting =>
      widget.preparingSource ||
      widget.controller.loading ||
      widget.controller.denoisePending;
  bool get ready =>
      !waiting &&
      (!widget.controller.denoiseEnabled || widget.controller.modelReady);
  @override
  void initState() {
    super.initState();
    widget.controller.addListener(changed);
  }

  void changed() {
    if (!mounted) return;
    setState(() {});
    if (detail && ready && preparedTransform != widget.controller.value)
      schedule();
  }

  @override
  void didUpdateWidget(covariant DenoiseCompareView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.effectsKey != oldWidget.effectsKey ||
        (oldWidget.preparingSource && !widget.preparingSource)) {
      revision++;
      if (detail && ready) schedule();
    }
  }

  void schedule() {
    debounce?.cancel();
    debounce = Timer(const Duration(milliseconds: 120), loadImages);
  }

  @override
  void dispose() {
    revision++;
    debounce?.cancel();
    widget.controller.removeListener(changed);
    before?.dispose();
    after?.dispose();
    overview?.dispose();
    super.dispose();
  }

  Future<void> loadImages() async {
    if (!mounted || !detail || !ready) return;
    if (fetching) {
      refreshQueued = true;
      return;
    }
    fetching = true;
    final token = ++revision;
    final transform = widget.controller.value, effects = widget.effectsKey;
    setState(() {
      busy = true;
      comparisonFailed = false;
    });
    try {
      await widget.prepareComparison?.call();
      if (!mounted || token != revision || !ready || !detail) return;
      final images = await widget.controller.comparisonImages();
      if (!mounted ||
          token != revision ||
          !ready ||
          !detail ||
          transform != widget.controller.value ||
          effects != widget.effectsKey) {
        images.before.dispose();
        images.after.dispose();
        return;
      }
      final oldBefore = before, oldAfter = after;
      setState(() {
        before = images.before;
        after = images.after;
        preparedTransform = transform;
        preparedEffects = effects;
        busy = false;
        center = clampCenter(center);
      });
      oldBefore?.dispose();
      oldAfter?.dispose();
    } catch (_) {
      if (mounted && token == revision)
        setState(() {
          busy = false;
          comparisonFailed = ready && transform == widget.controller.value;
        });
    } finally {
      fetching = false;
      if (mounted && token == revision && busy)
        setState(() {
          busy = false;
        });
      if (refreshQueued && mounted) {
        refreshQueued = false;
        schedule();
      }
    }
  }

  Future<void> selectOriginal() async {
    if (!ready) return;
    final token = ++revision;
    setState(() {
      busy = true;
    });
    try {
      await widget.prepareSource();
      if (!mounted || token != revision || !ready) return;
      final image = await widget.controller.renderBeforePreview();
      if (!mounted || token != revision || !ready) {
        image.dispose();
        return;
      }
      final old = overview;
      setState(() {
        overview = image;
        selecting = true;
        detail = false;
      });
      old?.dispose();
    } catch (_) {
      // The panel owns failure/retry messages; never surface internal errors here.
    } finally {
      if (mounted && token == revision)
        setState(() {
          busy = false;
        });
    }
  }

  double get regionHeight =>
      math.min(512.0, (before?.height ?? 512).toDouble());
  double get regionWidth =>
      math.min(regionHeight / 2, (before?.width ?? 256).toDouble());
  Offset clampCenter(Offset value) {
    if (before == null) return value;
    final dx = regionWidth / before!.width / 2,
        dy = regionHeight / before!.height / 2;
    return Offset(value.dx.clamp(dx, 1 - dx), value.dy.clamp(dy, 1 - dy));
  }

  Widget tag(String text) => DecoratedBox(
    decoration: BoxDecoration(
      color: ZyncPalette.dark.overlayScrim,
      borderRadius: BorderRadius.circular(7),
    ),
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
      child: Text(
        text,
        style: const TextStyle(color: ZSwatch.pureWhite, fontSize: 12),
      ),
    ),
  );
  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return ColoredBox(
      color: context.zc.canvas,
      child: LayoutBuilder(
        builder: (context, bounds) {
          final showDetail = detail && ready && before != null && after != null;
          final image = selecting ? overview : widget.controller.previewImage;
          final aspect = image == null ? 1.0 : image.width / image.height;
          final size = detail
              ? Size.square(math.min(bounds.maxWidth, bounds.maxHeight))
              : Size(
                  math.min(bounds.maxWidth, bounds.maxHeight * aspect),
                  math.min(bounds.maxHeight, bounds.maxWidth / aspect),
                );
          return Stack(
            children: [
              Center(
                child: SizedBox.fromSize(
                  size: size,
                  child: RepaintBoundary(
                    child: GestureDetector(
                      key: const ValueKey('denoise-compare-canvas'),
                      onTapUp: selecting && !detail && ready && !busy
                          ? (event) {
                              setState(() {
                                center = Offset(
                                  (event.localPosition.dx / size.width).clamp(
                                    0,
                                    1,
                                  ),
                                  (event.localPosition.dy / size.height).clamp(
                                    0,
                                    1,
                                  ),
                                );
                                detail = true;
                              });
                              if (preparedTransform !=
                                      widget.controller.value ||
                                  preparedEffects != widget.effectsKey ||
                                  before == null)
                                loadImages();
                            }
                          : null,
                      onPanUpdate: showDetail && !busy
                          ? (event) {
                              setState(() {
                                center = clampCenter(
                                  Offset(
                                    center.dx -
                                        event.delta.dx *
                                            regionWidth /
                                            (size.width / 2) /
                                            before!.width,
                                    center.dy -
                                        event.delta.dy *
                                            regionHeight /
                                            size.height /
                                            before!.height,
                                  ),
                                );
                              });
                            }
                          : null,
                      child: showDetail
                          ? Stack(
                              fit: StackFit.expand,
                              children: [
                                CustomPaint(
                                  key: const ValueKey(
                                    'denoise-cached-comparison',
                                  ),
                                  painter: DenoiseRegionPainter(
                                    before: before!,
                                    after: after!,
                                    center: center,
                                    region: Size(regionWidth, regionHeight),
                                    matrix: widget.colorMatrix,
                                  ),
                                ),
                                Positioned(
                                  left: 5,
                                  bottom: 5,
                                  child: tag(l10n.denoiseBefore),
                                ),
                                Positioned(
                                  right: 5,
                                  bottom: 5,
                                  child: tag(l10n.denoiseAfter),
                                ),
                              ],
                            )
                          : ColorFiltered(
                              colorFilter: ColorFilter.matrix(
                                widget.colorMatrix,
                              ),
                              child: RawImage(
                                image: image,
                                fit: BoxFit.contain,
                              ),
                            ),
                    ),
                  ),
                ),
              ),
              Positioned(
                top: 8,
                left: 8,
                child: FilledButton.tonalIcon(
                  key: const ValueKey('denoise-view-original'),
                  onPressed: detail
                      ? () {
                          revision++;
                          debounce?.cancel();
                          setState(() {
                            detail = false;
                            selecting = true;
                            busy = false;
                          });
                        }
                      : !ready || busy
                      ? null
                      : selectOriginal,
                  icon: Icon(detail ? Icons.arrow_back : Icons.search),
                  label: Text(
                    detail
                        ? l10n.denoiseBackOriginal
                        : l10n.denoiseViewOriginal,
                  ),
                ),
              ),
              if (selecting && !detail && ready && !busy)
                Positioned(
                  bottom: 8,
                  left: 8,
                  right: 8,
                  child: Center(child: tag(l10n.denoiseSelectRegion)),
                ),
              if (waiting || busy || (detail && !showDetail))
                Center(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: context.zc.canvas.withAlpha(235),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.all(18),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (!comparisonFailed &&
                              (widget.controller.renderError == null ||
                                  widget.controller.denoiseRunning)) ...[
                            const CircularProgressIndicator(),
                            const SizedBox(height: 12),
                            Text(
                              widget.controller.denoiseRunning
                                  ? widget.controller.denoiseStage == 'cooling'
                                        ? l10n.denoiseCooling
                                        : '${widget.controller.denoiseStage == 'thermal-limited' ? l10n.denoiseThermalLimited : l10n.denoiseProcessing} ${(widget.controller.denoiseProgress * 100).round()}%'
                                  : l10n.denoiseLoading,
                              textAlign: TextAlign.center,
                            ),
                          ] else ...[
                            Text(l10n.denoiseFailed),
                            if (comparisonFailed)
                              TextButton(
                                onPressed: loadImages,
                                child: Text(l10n.denoiseRetry),
                              ),
                          ],
                        ],
                      ),
                    ),
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}

class DenoiseRegionPainter extends CustomPainter {
  final ui.Image before, after;
  final Offset center;
  final Size region;
  final List<double> matrix;
  DenoiseRegionPainter({
    required this.before,
    required this.after,
    required this.center,
    required this.region,
    required this.matrix,
  });
  @override
  void paint(Canvas canvas, Size size) {
    final source = Rect.fromCenter(
      center: Offset(center.dx * before.width, center.dy * before.height),
      width: region.width,
      height: region.height,
    );
    final paint = Paint()
      ..filterQuality = FilterQuality.low
      ..colorFilter = ColorFilter.matrix(matrix);
    canvas.drawImageRect(
      before,
      source,
      Rect.fromLTWH(0, 0, size.width / 2, size.height),
      paint,
    );
    canvas.drawImageRect(
      after,
      source,
      Rect.fromLTWH(size.width / 2, 0, size.width / 2, size.height),
      paint,
    );
    canvas.drawLine(
      Offset(size.width / 2, 0),
      Offset(size.width / 2, size.height),
      Paint()
        ..color = ZSwatch.pureWhite
        ..strokeWidth = 1,
    );
  }

  @override
  bool shouldRepaint(covariant DenoiseRegionPainter old) =>
      before != old.before ||
      after != old.after ||
      center != old.center ||
      region != old.region ||
      matrix != old.matrix;
}
