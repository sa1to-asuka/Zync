part of '../gallery_screen.dart';

/// 相册四档缩放密度：
/// - 手机（< 600dp）：4 列（按日）/ 5 列（按日）/ 8 列（按月）/ 16 列（按年）
/// - 平板（>= 600dp）：8 列（按日）/ 9 列（按日）/ 18 列（按月）/ 36 列（按年）
enum GalleryZoomTier {
  dayLarge,
  dayCompact,
  month,
  year;

  static GalleryZoomTier fromIndex(int index) =>
      GalleryZoomTier.values[index.clamp(0, GalleryZoomTier.values.length - 1)];

  int columnsForWidth(double availableWidth) {
    final wide = availableWidth >= kAdaptiveRailBreakpoint;
    return switch (this) {
      GalleryZoomTier.dayLarge => wide ? 8 : 4,
      GalleryZoomTier.dayCompact => wide ? 9 : 5,
      GalleryZoomTier.month => wide ? 18 : 8,
      GalleryZoomTier.year => wide ? 36 : 16,
    };
  }

  GalleryGroupingGranularity get granularity => switch (this) {
        GalleryZoomTier.dayLarge ||
        GalleryZoomTier.dayCompact =>
          GalleryGroupingGranularity.day,
        GalleryZoomTier.month => GalleryGroupingGranularity.month,
        GalleryZoomTier.year => GalleryGroupingGranularity.year,
      };

  /// 后两档（按月 / 按年）为密集总览态：隐藏角标、禁用多选，点击照片放大至第二档。
  bool get isDenseOverview =>
      this == GalleryZoomTier.month || this == GalleryZoomTier.year;

  double get spacing => switch (this) {
        GalleryZoomTier.dayLarge => 3.0,
        GalleryZoomTier.dayCompact => 2.5,
        GalleryZoomTier.month => 2.0,
        GalleryZoomTier.year => 1.0,
      };

  double get horizontalPadding => switch (this) {
        GalleryZoomTier.dayLarge => 4.0,
        GalleryZoomTier.dayCompact => 4.0,
        GalleryZoomTier.month => 3.0,
        GalleryZoomTier.year => 2.0,
      };

  double get cornerRadius => switch (this) {
        GalleryZoomTier.dayLarge => 3.0,
        GalleryZoomTier.dayCompact => 2.5,
        GalleryZoomTier.month => 1.5,
        GalleryZoomTier.year => 0.0,
      };

  int get thumbCacheWidth => switch (this) {
        GalleryZoomTier.dayLarge => 360,
        GalleryZoomTier.dayCompact => 300,
        GalleryZoomTier.month => 180,
        GalleryZoomTier.year => 96,
      };

  double get headerHeight => switch (this) {
        GalleryZoomTier.dayLarge => 42.0,
        GalleryZoomTier.dayCompact => 40.0,
        GalleryZoomTier.month => 38.0,
        GalleryZoomTier.year => 36.0,
      };

  double get sectionBottomGap => switch (this) {
        GalleryZoomTier.dayLarge => 12.0,
        GalleryZoomTier.dayCompact => 10.0,
        GalleryZoomTier.month => 10.0,
        GalleryZoomTier.year => 8.0,
      };
}

/// 相册按日期/月/年分组后的单个分组。
class GalleryDateSection<T> {
  const GalleryDateSection({
    required this.day,
    required this.items,
    required this.startIndex,
  });

  /// 归一化后的分组键；无法解析拍摄/修改时间时为 `null`（展示为「未知日期」并置于最底部）。
  final CalendarDay? day;

  /// 该分组内已按新到旧排序的条目。
  final List<T> items;

  /// 该分组首项在展平列表中的全局下标。
  final int startIndex;
}

/// 将已按时间倒序排列的条目按指定粒度（日/月/年）分组：
/// - 桶间按时间降序排列，`null`（未知日期）固定排在最后；
/// - 桶内保持输入的新到旧顺序；
/// - 计算并写入每组的全局起始下标 [GalleryDateSection.startIndex]。
List<GalleryDateSection<T>> groupMediaByPeriod<T>(
  List<T> sortedItems,
  CalendarDay? Function(T item) dayOf,
  GalleryGroupingGranularity granularity,
) {
  if (sortedItems.isEmpty) return const [];

  final buckets = <CalendarDay?, List<T>>{};
  for (final item in sortedItems) {
    final key = periodKeyFor(dayOf(item), granularity);
    buckets.putIfAbsent(key, () => <T>[]).add(item);
  }

  final keys = buckets.keys.toList()
    ..sort((a, b) {
      if (a == null && b == null) return 0;
      if (a == null) return 1;
      if (b == null) return -1;
      return b.compareTo(a);
    });

  final sections = <GalleryDateSection<T>>[];
  var offset = 0;
  for (final day in keys) {
    final items = buckets[day]!;
    sections.add(
      GalleryDateSection<T>(
        day: day,
        items: items,
        startIndex: offset,
      ),
    );
    offset += items.length;
  }
  return sections;
}

/// 按日分组的便捷入口（兼容既有调用与测试）。
List<GalleryDateSection<T>> groupMediaByDate<T>(
  List<T> sortedItems,
  CalendarDay? Function(T item) dayOf,
) =>
    groupMediaByPeriod(sortedItems, dayOf, GalleryGroupingGranularity.day);

/// 按分组顺序展平列表，保证全屏预览、多选索引与屏幕渲染顺序严格一致。
List<T> flattenSections<T>(List<GalleryDateSection<T>> sections) =>
    <T>[for (final s in sections) ...s.items];

/// 在带分组标题与间距的多段网格中，将手指相对网格容器的局部坐标换算为全局 flat index。
///
/// 经过标题或分组底部间距时，平滑贴近邻近行（首行/末行），避免跨分组拖动多选跳变或断选。
int? resolveSectionedGridIndex({
  required Offset localPosition,
  required double viewportWidth,
  required double scrollOffset,
  required int crossAxisCount,
  required EdgeInsets gridPadding,
  required double spacing,
  required double childAspectRatio,
  required double headerHeight,
  required double sectionBottomGap,
  required List<int> sectionCounts,
}) {
  if (sectionCounts.isEmpty || crossAxisCount <= 0) return null;
  final gridW = viewportWidth - gridPadding.horizontal;
  if (gridW <= 0) return null;
  final itemW = (gridW - spacing * (crossAxisCount - 1)) / crossAxisCount;
  if (itemW <= 0 || childAspectRatio <= 0) return null;
  final itemH = itemW / childAspectRatio;

  final contentY = localPosition.dy + scrollOffset - gridPadding.top;
  if (contentY < 0) return null;

  var col = ((localPosition.dx - gridPadding.left) / (itemW + spacing)).floor();
  if (col < 0) col = 0;
  if (col >= crossAxisCount) col = crossAxisCount - 1;

  var cursorY = 0.0;
  var globalOffset = 0;
  for (var s = 0; s < sectionCounts.length; s++) {
    final count = sectionCounts[s];
    if (count <= 0) continue;
    final rows = (count + crossAxisCount - 1) ~/ crossAxisCount;
    final gridHeight = rows * itemH + (rows - 1) * spacing;
    final headerEnd = cursorY + headerHeight;
    final gridEnd = headerEnd + gridHeight;
    final gapEnd =
        gridEnd + (s < sectionCounts.length - 1 ? sectionBottomGap : 0.0);

    if (contentY < headerEnd) {
      final idx = col.clamp(0, count - 1);
      return globalOffset + idx;
    }

    if (contentY < gridEnd) {
      final inGridY = contentY - headerEnd;
      final row = (inGridY / (itemH + spacing)).floor().clamp(0, rows - 1);
      final localIdx = row * crossAxisCount + col;
      final clamped = localIdx.clamp(0, count - 1);
      return globalOffset + clamped;
    }

    if (contentY < gapEnd) {
      final lastRowStart = (rows - 1) * crossAxisCount;
      final localIdx = (lastRowStart + col).clamp(0, count - 1);
      return globalOffset + localIdx;
    }

    cursorY = gapEnd;
    globalOffset += count;
  }

  return null;
}

/// 计算指定全局下标条目在目标分组网格中的顶部内容 Y 坐标（不含视口滚动偏移），
/// 用于双指缩放跨档锚定及密集视图点击放大定位。
double computeItemTopOffsetInSections({
  required int flatIndex,
  required double viewportWidth,
  required int crossAxisCount,
  required EdgeInsets gridPadding,
  required double spacing,
  required double childAspectRatio,
  required double headerHeight,
  required double sectionBottomGap,
  required List<int> sectionCounts,
}) {
  if (sectionCounts.isEmpty || crossAxisCount <= 0 || flatIndex < 0) {
    return gridPadding.top;
  }
  final gridW = viewportWidth - gridPadding.horizontal;
  if (gridW <= 0 || childAspectRatio <= 0) return gridPadding.top;
  final itemW = (gridW - spacing * (crossAxisCount - 1)) / crossAxisCount;
  if (itemW <= 0) return gridPadding.top;
  final itemH = itemW / childAspectRatio;

  var cursorY = gridPadding.top;
  var globalOffset = 0;
  for (var s = 0; s < sectionCounts.length; s++) {
    final count = sectionCounts[s];
    if (count <= 0) continue;
    final rows = (count + crossAxisCount - 1) ~/ crossAxisCount;
    if (flatIndex < globalOffset + count) {
      final localIdx = flatIndex - globalOffset;
      final row = localIdx ~/ crossAxisCount;
      return cursorY + headerHeight + row * (itemH + spacing);
    }
    final gridHeight = rows * itemH + (rows - 1) * spacing;
    cursorY += headerHeight +
        gridHeight +
        (s < sectionCounts.length - 1 ? sectionBottomGap : 0.0);
    globalOffset += count;
  }
  return cursorY;
}
