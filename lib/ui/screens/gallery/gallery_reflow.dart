part of '../gallery_screen.dart';

class _GallerySectionCache<T> {
  _GallerySectionCache(this.items, this.dayOf);

  final List<T> items;
  final CalendarDay? Function(T) dayOf;
  final _sections = <GalleryGroupingGranularity, List<GalleryDateSection<T>>>{};

  final _flatItems = <GalleryGroupingGranularity, List<T>>{};

  List<T> flatItemsFor(GalleryZoomTier tier) => _flatItems.putIfAbsent(
    tier.granularity,
    () => flattenSections(sectionsFor(tier)),
  );

  List<GalleryDateSection<T>> sectionsFor(GalleryZoomTier tier) =>
      _sections.putIfAbsent(
        tier.granularity,
        () => groupMediaByPeriod(items, dayOf, tier.granularity),
      );
}

/// Geometry shared by the moving tiles and the final scroll destination.
class _GalleryReflowLayout {
  _GalleryReflowLayout(this.tier, double width, this.padding, List<int> counts)
    : columns = tier.columnsForWidth(width),
      tile =
          ((width -
                      padding.horizontal -
                      tier.spacing * (tier.columnsForWidth(width) - 1)) /
                  tier.columnsForWidth(width))
              .clamp(0.0, double.infinity) {
    var top = padding.top;
    var start = 0;
    for (final count in counts) {
      final rows = (count + columns - 1) ~/ columns;
      final end =
          top + tier.headerHeight + rows * tile + (rows - 1) * tier.spacing;
      sections.add((top: top, end: end, start: start, count: count));
      top = end + tier.sectionBottomGap;
      start += count;
    }
  }

  final GalleryZoomTier tier;
  final EdgeInsets padding;
  final int columns;
  final double tile;
  final sections = <({double top, double end, int start, int count})>[];
  double get stride => tile + tier.spacing;

  double clampScroll(double offset, double height) => offset.clamp(
    0.0,
    ((sections.isEmpty ? padding.top : sections.last.end) +
            padding.bottom -
            height)
        .clamp(0.0, double.infinity),
  );

  int sectionOf(int index) {
    var lo = 0;
    var hi = sections.length;
    while (lo < hi) {
      final mid = (lo + hi) ~/ 2;
      final s = sections[mid];
      if (index >= s.start + s.count) {
        lo = mid + 1;
      } else {
        hi = mid;
      }
    }
    return lo;
  }

  Rect? itemRect(int index) {
    final section = sectionOf(index);
    if (index < 0 || section == sections.length) return null;
    final s = sections[section];
    final local = index - s.start;
    return Rect.fromLTWH(
      padding.left + (local % columns) * stride,
      s.top + tier.headerHeight + (local ~/ columns) * stride,
      tile,
      tile,
    );
  }

  Iterable<int> visibleItems(double scroll, double height) sync* {
    for (var i = _firstSectionEndingAfter(scroll); i < sections.length; i++) {
      final s = sections[i];
      final gridTop = s.top + tier.headerHeight;
      if (gridTop >= scroll + height) break;
      if (s.end <= scroll || stride <= 0) continue;
      final first = (((scroll - gridTop) / stride).floor() * columns).clamp(
        0,
        s.count,
      );
      final end =
          ((((scroll + height - gridTop) / stride).floor() + 1) * columns)
              .clamp(0, s.count);
      for (var i = first; i < end; i++) {
        yield s.start + i;
      }
    }
  }

  Iterable<(int, double)> visibleHeaders(double scroll, double height) sync* {
    for (var i = _firstSectionEndingAfter(scroll); i < sections.length; i++) {
      final top = sections[i].top;
      if (top >= scroll + height) break;
      if (top + tier.headerHeight > scroll) yield (i, top);
    }
  }

  int _firstSectionEndingAfter(double y) {
    var lo = 0;
    var hi = sections.length;
    while (lo < hi) {
      final mid = (lo + hi) ~/ 2;
      if (sections[mid].end <= y) {
        lo = mid + 1;
      } else {
        hi = mid;
      }
    }
    return lo;
  }

  int? closestItem(Offset position) {
    if (sections.isEmpty || stride <= 0) return null;
    final section = _firstSectionEndingAfter(position.dy);
    final col = ((position.dx - padding.left - tile / 2) / stride)
        .round()
        .clamp(0, columns - 1);
    int candidate(int i) {
      final s = sections[i];
      final row =
          ((position.dy - s.top - tier.headerHeight - tile / 2) / stride)
              .round()
              .clamp(0, (s.count - 1) ~/ columns);
      return s.start + (row * columns + col).clamp(0, s.count - 1);
    }

    if (section == sections.length) return candidate(section - 1);
    final next = candidate(section);
    if (section == 0 ||
        position.dy >= sections[section].top + tier.headerHeight) {
      return next;
    }
    final previous = candidate(section - 1);
    return (itemRect(previous)!.center - position).distanceSquared <
            (itemRect(next)!.center - position).distanceSquared
        ? previous
        : next;
  }
}

class _GalleryZoomSession {
  _GalleryZoomSession({
    required this.source,
    required this.size,
    required this.layoutFor,
    required this.baseScroll,
    required this.anchor,
    required this.anchorFractionY,
    required this.anchorFocalOffsetY,
  });

  final Object source;
  final Size size;
  final _GalleryReflowLayout Function(GalleryZoomTier) layoutFor;
  final int? anchor;
  final double anchorFractionY;
  final double anchorFocalOffsetY;
  double baseScroll;

  double scrollFor(GalleryZoomTier tier, double focalY) {
    final layout = layoutFor(tier);
    final rect = anchor == null ? null : layout.itemRect(anchor!);
    return layout.clampScroll(
      rect == null
          ? baseScroll
          : rect.top +
                rect.height * anchorFractionY -
                focalY -
                anchorFocalOffsetY,
      size.height,
    );
  }
}

/// Apply zoom anchoring before the viewport lays out its new slivers. A jump
/// after the frame briefly paints the new density at the old scroll offset.
class _GalleryScrollController extends ScrollController {
  double? zoomOffset;

  @override
  ScrollPosition createScrollPosition(
    ScrollPhysics physics,
    ScrollContext context,
    ScrollPosition? oldPosition,
  ) => _GalleryScrollPosition(
    controller: this,
    physics: physics,
    context: context,
    oldPosition: oldPosition,
  );
}

class _GalleryScrollPosition extends ScrollPositionWithSingleContext {
  _GalleryScrollPosition({
    required this.controller,
    required super.physics,
    required super.context,
    super.oldPosition,
  });

  final _GalleryScrollController controller;
  bool _applyingZoom = false;

  @override
  bool applyViewportDimension(double viewportDimension) {
    final target = controller.zoomOffset;
    if (target != null) {
      controller.zoomOffset = null;
      _applyingZoom = true;
      correctBy(target - pixels);
    }
    return super.applyViewportDimension(viewportDimension);
  }

  @override
  bool applyContentDimensions(double minScrollExtent, double maxScrollExtent) {
    if (_applyingZoom) {
      final clamped = pixels.clamp(minScrollExtent, maxScrollExtent);
      if ((pixels - clamped).abs() > 0.01) {
        correctBy(clamped - pixels);
        return false;
      }
    }
    final accepted = super.applyContentDimensions(
      minScrollExtent,
      maxScrollExtent,
    );
    if (_applyingZoom && accepted) {
      _applyingZoom = false;
      saveScrollOffset();
    }
    return accepted;
  }
}

class _GalleryReflowTile {
  const _GalleryReflowTile(
    this.from,
    this.to,
    this.layoutSize, {
    this.headerSide,
  });

  final Rect from;
  final Rect to;
  final Size layoutSize;
  // null = moves in both layouts. false/true = source/destination header.
  final bool? headerSide;
}

/// The image and header widgets keep fixed constraints. Finger movement only
/// changes the paint transform, even when hundreds of thumbnails are visible.
class _GalleryReflowFlow extends FlowDelegate {
  _GalleryReflowFlow({
    required Listenable repaint,
    required this.tiles,
    required this.progress,
    required this.startScroll,
    required this.endScroll,
  }) : super(repaint: repaint);

  final List<_GalleryReflowTile> tiles;
  final double Function() progress;
  final double startScroll;
  final double Function() endScroll;

  @override
  BoxConstraints getConstraintsForChild(int i, BoxConstraints constraints) =>
      BoxConstraints.tight(tiles[i].layoutSize);

  @override
  void paintChildren(FlowPaintingContext context) {
    final t = progress();
    final destinationScroll = endScroll();
    final scroll = lerpDouble(startScroll, destinationScroll, t)!;
    final size = context.size;
    for (var i = 0; i < tiles.length; i++) {
      final tile = tiles[i];
      final side = tile.headerSide;
      final opacity = switch (side) {
        false => 1.0 - ((t - 0.22) / 0.28).clamp(0.0, 1.0),
        true => ((t - 0.50) / 0.28).clamp(0.0, 1.0),
        null => 1.0,
      };
      if (opacity <= 0) continue;
      final top = lerpDouble(tile.from.top, tile.to.top, t)! - scroll;
      final left = lerpDouble(tile.from.left, tile.to.left, t)!;
      final width = lerpDouble(tile.from.width, tile.to.width, t)!;
      final height = lerpDouble(tile.from.height, tile.to.height, t)!;
      if (top >= size.height ||
          top + height <= 0 ||
          left >= size.width ||
          left + width <= 0 ||
          width <= 0 ||
          height <= 0) {
        continue;
      }
      final transform = Matrix4.diagonal3Values(
        width / tile.layoutSize.width,
        height / tile.layoutSize.height,
        1,
      )..setTranslationRaw(left, top, 0);
      context.paintChild(i, transform: transform, opacity: opacity);
    }
  }

  @override
  bool shouldRelayout(_GalleryReflowFlow oldDelegate) =>
      tiles != oldDelegate.tiles;

  @override
  bool shouldRepaint(_GalleryReflowFlow oldDelegate) => true;
}
