/// 拍摄时间字符串归一化。
///
/// PTP 相机返回 `YYYYMMDDThhmmss`，EXIF 常见 `YYYY:MM:DD HH:MM:SS`，
/// 也有的来源已经格式化成 `YYYY.MM.DD HH:MM` 或使用 `-` 分隔。
/// 这里统一成 `YYYY.MM.DD HH:MM`，不做任何时区换算（PTP 是相机本地墙钟）。
String formatCaptureDate(String raw) {
  final text = raw.trim();
  if (text.isEmpty) return '';

  final match = _dateTimePattern.firstMatch(text) ??
      _ptpPattern.firstMatch(text) ??
      _dateOnlyPattern.firstMatch(text);
  if (match == null) return text;

  final year = int.tryParse(match.group(1) ?? '');
  final month = int.tryParse(match.group(2) ?? '');
  final day = int.tryParse(match.group(3) ?? '');
  if (year == null || month == null || day == null) return text;
  // 相机未写入时间时常见 0000:00:00 00:00:00。
  if (year == 0 || month == 0 || day == 0) return '';
  if (month > 12 || day > 31) return text;

  var hour = 0;
  var minute = 0;
  if (match.groupCount >= 5) {
    hour = int.tryParse(match.group(4) ?? '') ?? 0;
    minute = int.tryParse(match.group(5) ?? '') ?? 0;
    if (hour > 23 || minute > 59) return text;
  }

  String two(int value) => value.toString().padLeft(2, '0');
  return '$year.${two(month)}.${two(day)} ${two(hour)}:${two(minute)}';
}

/// 将拍摄时间解析为可按字典序比较的时间键（`YYYYMMDDHHMMSS`）。
/// 无法识别或零值日期返回 `null`。
String? captureDateSortKey(String raw) {
  final text = raw.trim();
  if (text.isEmpty) return null;

  final match = _dateTimePattern.firstMatch(text) ??
      _ptpPattern.firstMatch(text) ??
      _dateOnlyPattern.firstMatch(text);
  if (match == null) return null;

  final year = int.tryParse(match.group(1) ?? '');
  final month = int.tryParse(match.group(2) ?? '');
  final day = int.tryParse(match.group(3) ?? '');
  if (year == null || month == null || day == null) return null;
  if (year == 0 || month == 0 || day == 0) return null;
  if (month > 12 || day > 31) return null;

  var hour = 0;
  var minute = 0;
  var second = 0;
  if (match.groupCount >= 5) {
    hour = int.tryParse(match.group(4) ?? '') ?? 0;
    minute = int.tryParse(match.group(5) ?? '') ?? 0;
    if (match.groupCount >= 6) {
      second = int.tryParse(match.group(6) ?? '') ?? 0;
    }
    if (hour > 23 || minute > 59 || second > 59) return null;
  }

  String two(int v) => v.toString().padLeft(2, '0');
  return '${year.toString().padLeft(4, '0')}${two(month)}${two(day)}'
      '${two(hour)}${two(minute)}${two(second)}';
}

/// 按拍摄时间由新到旧排序的比较器；当时间缺失或相同时按句柄从大到小降序。
int compareCaptureDateNewestFirst(
  String dateA,
  int handleA,
  String dateB,
  int handleB,
) {
  final keyA = captureDateSortKey(dateA);
  final keyB = captureDateSortKey(dateB);
  if (keyA != null && keyB != null) {
    final cmp = keyB.compareTo(keyA);
    if (cmp != 0) return cmp;
  } else if (keyA != null) {
    return -1;
  } else if (keyB != null) {
    return 1;
  }
  return handleB.compareTo(handleA);
}

/// 不可变日历日期值类型（用于相册按天分组与倒序排列）。
class CalendarDay implements Comparable<CalendarDay> {
  final int year;
  final int month;
  final int day;

  const CalendarDay(this.year, this.month, this.day);

  factory CalendarDay.fromDateTime(DateTime dt) =>
      CalendarDay(dt.year, dt.month, dt.day);

  @override
  int compareTo(CalendarDay other) {
    final y = year.compareTo(other.year);
    if (y != 0) return y;
    final m = month.compareTo(other.month);
    if (m != 0) return m;
    return day.compareTo(other.day);
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is CalendarDay &&
          year == other.year &&
          month == other.month &&
          day == other.day;

  @override
  int get hashCode => Object.hash(year, month, day);

  @override
  String toString() =>
      '${year.toString().padLeft(4, '0')}-${month.toString().padLeft(2, '0')}-${day.toString().padLeft(2, '0')}';
}

/// 从拍摄时间字符串中解析出日历日期 [CalendarDay]。
/// 兼容 PTP (`YYYYMMDDThhmmss`)、EXIF (`YYYY:MM:DD HH:MM:SS`) 与纯日期；
/// 无法识别或零值日期返回 `null`。
CalendarDay? parseCaptureDateDay(String raw) {
  final text = raw.trim();
  if (text.isEmpty) return null;

  final match = _dateTimePattern.firstMatch(text) ??
      _ptpPattern.firstMatch(text) ??
      _dateOnlyPattern.firstMatch(text);
  if (match == null) return null;

  final year = int.tryParse(match.group(1) ?? '');
  final month = int.tryParse(match.group(2) ?? '');
  final day = int.tryParse(match.group(3) ?? '');
  if (year == null || month == null || day == null) return null;
  if (year == 0 || month == 0 || day == 0) return null;
  if (month < 1 || month > 12 || day < 1 || day > 31) return null;

  return CalendarDay(year, month, day);
}

const List<String> _shortMonthsEn = <String>[
  'Jan',
  'Feb',
  'Mar',
  'Apr',
  'May',
  'Jun',
  'Jul',
  'Aug',
  'Sep',
  'Oct',
  'Nov',
  'Dec',
];

/// 格式化相册日期分组标题。
///
/// - 中文/日文：当年显示 `12月17日`，非当年显示 `2025年12月1日`。
/// - 英文等其他语言：当年显示 `Dec 17`，非当年显示 `Dec 1, 2025`。
/// - 缺失日期返回 [unknownLabel]。
String formatGalleryDateHeader(
  CalendarDay? day, {
  required String localeName,
  required String unknownLabel,
  DateTime? now,
}) {
  if (day == null) return unknownLabel;
  final currentYear = (now ?? DateTime.now()).year;
  final lang = localeName.toLowerCase();
  if (lang.startsWith('zh') || lang.startsWith('ja')) {
    if (day.year == currentYear) {
      return '${day.month}月${day.day}日';
    }
    return '${day.year}年${day.month}月${day.day}日';
  }
  final monthName = _shortMonthsEn[(day.month - 1).clamp(0, 11)];
  if (day.year == currentYear) {
    return '$monthName ${day.day}';
  }
  return '$monthName ${day.day}, ${day.year}';
}

/// 相册分组时间粒度：按日、按月、按年。
enum GalleryGroupingGranularity { day, month, year }

/// 将日历日期归一化为对应分组粒度的桶键。
CalendarDay? periodKeyFor(
  CalendarDay? day,
  GalleryGroupingGranularity granularity,
) {
  if (day == null) return null;
  return switch (granularity) {
    GalleryGroupingGranularity.day => day,
    GalleryGroupingGranularity.month => CalendarDay(day.year, day.month, 1),
    GalleryGroupingGranularity.year => CalendarDay(day.year, 1, 1),
  };
}

/// 格式化相册分组标题（支持按日 / 按月 / 按年三种粒度）。
///
/// - `day`：复用 [formatGalleryDateHeader]（当年 `12月17日`，跨年 `2025年12月1日`）。
/// - `month`：中文/日文统一带年份（`2026年12月`、`2026年11月`），英文 `Dec 2026`。
/// - `year`：中文/日文 `2026年`，英文 `2026`。
/// - 缺失日期返回 [unknownLabel]。
String formatGalleryPeriodHeader(
  CalendarDay? period, {
  required GalleryGroupingGranularity granularity,
  required String localeName,
  required String unknownLabel,
  DateTime? now,
}) {
  if (period == null) return unknownLabel;
  if (granularity == GalleryGroupingGranularity.day) {
    return formatGalleryDateHeader(
      period,
      localeName: localeName,
      unknownLabel: unknownLabel,
      now: now,
    );
  }
  final lang = localeName.toLowerCase();
  if (granularity == GalleryGroupingGranularity.month) {
    if (lang.startsWith('zh') || lang.startsWith('ja')) {
      return '${period.year}年${period.month}月';
    }
    final monthName = _shortMonthsEn[(period.month - 1).clamp(0, 11)];
    return '$monthName ${period.year}';
  }
  if (lang.startsWith('zh') || lang.startsWith('ja')) {
    return '${period.year}年';
  }
  return '${period.year}';
}

final RegExp _dateTimePattern = RegExp(
  r'^(\d{4})[:.\-/](\d{1,2})[:.\-/](\d{1,2})[ T](\d{1,2}):(\d{2})(?::(\d{2}))?',
);

final RegExp _ptpPattern = RegExp(
  r'^(\d{4})(\d{2})(\d{2})[T ](\d{2})(\d{2})(\d{2})',
);

final RegExp _dateOnlyPattern = RegExp(
  r'^(\d{4})[:.\-/](\d{1,2})[:.\-/](\d{1,2})$',
);
