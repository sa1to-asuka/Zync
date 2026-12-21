import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:zync/core/utils/capture_date.dart';
import 'package:zync/core/utils/exif_helper.dart';
import 'package:zync/protocol/camera_driver.dart';

Uint8List _pngWithoutExif() {
  final image = img.Image(width: 8, height: 8);
  return Uint8List.fromList(img.encodePng(image));
}

void main() {
  test('formatCaptureDate 兼容 PTP / EXIF / ISO / 纯日期', () {
    expect(formatCaptureDate('20261011T100000'), '2026.10.11 10:00');
    expect(formatCaptureDate('2026:10:11 10:00:00'), '2026.10.11 10:00');
    expect(formatCaptureDate('2026.10.11 10:00'), '2026.10.11 10:00');
    expect(formatCaptureDate('2026-10-11T10:00:00'), '2026.10.11 10:00');
    expect(formatCaptureDate('2026-10-11'), '2026.10.11 00:00');
    expect(formatCaptureDate('00000000T000000'), '');
    expect(formatCaptureDate(''), '');
    expect(formatCaptureDate('not a date'), 'not a date');
  });

  test('无 EXIF 的图片不再回退到示例拍摄时间', () async {
    final meta = await ExifHelper.parseBytes(_pngWithoutExif());
    expect(meta.capturedDate, '');
    expect(meta.cameraModel, '');
    expect(meta.cameraMake, '');
    expect(meta.shutterSpeed, '');
    expect(meta.aperture, '');
    expect(meta.iso, '');
  });

  test('CameraFileItem 保留原始 captureDate，展示值归一化', () {
    final item = CameraFileItem(
      handle: 1,
      storageId: 1,
      format: 0x3801,
      size: 1,
      fileName: 'DSC_0001.JPG',
      captureDate: '20261011T100000',
    );
    expect(item.captureDate, '20261011T100000');
    expect(item.captureDateDisplay, '2026.10.11 10:00');
  });

  test('parseCaptureDateDay 解析有效日期并过滤零值与非法值', () {
    expect(parseCaptureDateDay('20261217T102030'), const CalendarDay(2026, 12, 17));
    expect(parseCaptureDateDay('2025:12:01 08:00:00'), const CalendarDay(2025, 12, 1));
    expect(parseCaptureDateDay('2026-03-09'), const CalendarDay(2026, 3, 9));
    expect(parseCaptureDateDay('0000:00:00 00:00:00'), isNull);
    expect(parseCaptureDateDay(''), isNull);
    expect(parseCaptureDateDay('2026-13-01'), isNull);
    expect(parseCaptureDateDay('not a date'), isNull);
  });

  test('formatGalleryDateHeader 当年省去年份、跨年保留年份并支持多语言', () {
    final now = DateTime(2026, 12, 21);
    expect(
      formatGalleryDateHeader(
        const CalendarDay(2026, 12, 17),
        localeName: 'zh',
        unknownLabel: '未知日期',
        now: now,
      ),
      '12月17日',
    );
    expect(
      formatGalleryDateHeader(
        const CalendarDay(2025, 12, 1),
        localeName: 'zh',
        unknownLabel: '未知日期',
        now: now,
      ),
      '2025年12月1日',
    );
    expect(
      formatGalleryDateHeader(
        const CalendarDay(2026, 12, 17),
        localeName: 'ja',
        unknownLabel: '日付不明',
        now: now,
      ),
      '12月17日',
    );
    expect(
      formatGalleryDateHeader(
        null,
        localeName: 'zh',
        unknownLabel: '未知日期',
        now: now,
      ),
      '未知日期',
    );
    expect(
      formatGalleryDateHeader(
        const CalendarDay(2026, 12, 17),
        localeName: 'en',
        unknownLabel: 'Unknown Date',
        now: now,
      ),
      'Dec 17',
    );
    expect(
      formatGalleryDateHeader(
        const CalendarDay(2025, 12, 1),
        localeName: 'en',
        unknownLabel: 'Unknown Date',
        now: now,
      ),
      'Dec 1, 2025',
    );
  });

  test('periodKeyFor 与 formatGalleryPeriodHeader 支持按日/按月/按年粒度', () {
    final now = DateTime(2026, 12, 21);
    const dec17 = CalendarDay(2026, 12, 17);
    const nov02 = CalendarDay(2026, 11, 2);
    const prevYear = CalendarDay(2025, 12, 1);

    expect(periodKeyFor(dec17, GalleryGroupingGranularity.day), dec17);
    expect(
      periodKeyFor(dec17, GalleryGroupingGranularity.month),
      const CalendarDay(2026, 12, 1),
    );
    expect(
      periodKeyFor(dec17, GalleryGroupingGranularity.year),
      const CalendarDay(2026, 1, 1),
    );
    expect(periodKeyFor(null, GalleryGroupingGranularity.month), isNull);

    expect(
      formatGalleryPeriodHeader(
        periodKeyFor(dec17, GalleryGroupingGranularity.month),
        granularity: GalleryGroupingGranularity.month,
        localeName: 'zh',
        unknownLabel: '未知日期',
        now: now,
      ),
      '2026年12月',
    );
    expect(
      formatGalleryPeriodHeader(
        periodKeyFor(nov02, GalleryGroupingGranularity.month),
        granularity: GalleryGroupingGranularity.month,
        localeName: 'zh',
        unknownLabel: '未知日期',
        now: now,
      ),
      '2026年11月',
    );
    expect(
      formatGalleryPeriodHeader(
        periodKeyFor(dec17, GalleryGroupingGranularity.year),
        granularity: GalleryGroupingGranularity.year,
        localeName: 'zh',
        unknownLabel: '未知日期',
        now: now,
      ),
      '2026年',
    );
    expect(
      formatGalleryPeriodHeader(
        periodKeyFor(prevYear, GalleryGroupingGranularity.year),
        granularity: GalleryGroupingGranularity.year,
        localeName: 'zh',
        unknownLabel: '未知日期',
        now: now,
      ),
      '2025年',
    );
    expect(
      formatGalleryPeriodHeader(
        periodKeyFor(dec17, GalleryGroupingGranularity.month),
        granularity: GalleryGroupingGranularity.month,
        localeName: 'en',
        unknownLabel: 'Unknown Date',
        now: now,
      ),
      'Dec 2026',
    );
    expect(
      formatGalleryPeriodHeader(
        periodKeyFor(prevYear, GalleryGroupingGranularity.year),
        granularity: GalleryGroupingGranularity.year,
        localeName: 'en',
        unknownLabel: 'Unknown Date',
        now: now,
      ),
      '2025',
    );
  });
}
