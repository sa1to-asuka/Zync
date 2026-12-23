import '../../core/settings/app_settings.dart';
import '../../protocol/camera_driver.dart';

/// The three independently downloadable formats represented by one gallery
/// group. Keeping this independent from widgets makes selection rules easy to
/// verify without mounting the gallery.
class DownloadGroupFormats {
  const DownloadGroupFormats({this.jpeg, this.raw, this.video});

  final CameraFileItem? jpeg;
  final CameraFileItem? raw;
  final CameraFileItem? video;
}

class DownloadPlan {
  const DownloadPlan({required this.items, required this.skippedCount});

  final List<CameraFileItem> items;
  final int skippedCount;

  int get totalBytes => items.fold<int>(0, (sum, item) => sum + item.size);
}

typedef DownloadedFilePredicate = bool Function(CameraFileItem item);

/// Applies a download mode to a gallery selection.
///
/// `jpegFirst` deliberately changes ordering only: every JPEG is placed before
/// the RAW files. `missing` always chooses every locally absent format,
/// regardless of [skipDownloaded], so JPEG+RAW pairs can be repaired without
/// downloading the format that is already intact.
DownloadPlan buildDownloadPlan(
  Iterable<DownloadGroupFormats> groups,
  SyncFormat format, {
  bool includeVideos = false,
  bool skipDownloaded = true,
  DownloadedFilePredicate? isDownloaded,
}) {
  final jpegItems = <CameraFileItem>[];
  final rawItems = <CameraFileItem>[];
  final groupedItems = <CameraFileItem>[];
  final videoItems = <CameraFileItem>[];
  var skipped = 0;

  void add(
    CameraFileItem? item,
    List<CameraFileItem> destination, {
    bool grouped = true,
    bool alwaysSkipDownloaded = false,
  }) {
    if (item == null) return;
    final downloaded = isDownloaded?.call(item) ?? false;
    if ((alwaysSkipDownloaded || skipDownloaded) && downloaded) {
      skipped++;
      return;
    }
    destination.add(item);
    if (grouped) groupedItems.add(item);
  }

  for (final group in groups) {
    switch (format) {
      case SyncFormat.jpeg:
        add(group.jpeg, jpegItems, grouped: false);
        break;
      case SyncFormat.raw:
        add(group.raw, rawItems, grouped: false);
        break;
      case SyncFormat.both:
        add(group.jpeg, jpegItems);
        add(group.raw, rawItems);
        break;
      case SyncFormat.missing:
        add(group.jpeg, jpegItems, alwaysSkipDownloaded: true);
        add(group.raw, rawItems, alwaysSkipDownloaded: true);
        break;
      case SyncFormat.jpegFirst:
        add(group.jpeg, jpegItems, grouped: false);
        add(group.raw, rawItems, grouped: false);
        break;
    }
    if (includeVideos) {
      add(
        group.video,
        videoItems,
        grouped: false,
        alwaysSkipDownloaded: format == SyncFormat.missing,
      );
    }
  }

  final items = switch (format) {
    SyncFormat.jpeg => jpegItems,
    SyncFormat.raw => rawItems,
    SyncFormat.jpegFirst => <CameraFileItem>[...jpegItems, ...rawItems],
    SyncFormat.both || SyncFormat.missing => groupedItems,
  };
  return DownloadPlan(
    items: <CameraFileItem>[...items, ...videoItems],
    skippedCount: skipped,
  );
}

class DownloadPlanSummary {
  const DownloadPlanSummary({
    required this.format,
    required this.itemCount,
    required this.totalBytes,
    required this.skippedCount,
  });

  final SyncFormat format;
  final int itemCount;
  final int totalBytes;
  final int skippedCount;
}

List<DownloadPlanSummary> summarizeDownloadPlans(
  Iterable<DownloadGroupFormats> groups, {
  bool includeVideos = false,
  bool skipDownloaded = true,
  DownloadedFilePredicate? isDownloaded,
}) {
  final snapshot = List<DownloadGroupFormats>.of(groups);
  return <DownloadPlanSummary>[
    for (final format in SyncFormat.values)
      () {
        final plan = buildDownloadPlan(
          snapshot,
          format,
          includeVideos: includeVideos,
          skipDownloaded: skipDownloaded,
          isDownloaded: isDownloaded,
        );
        return DownloadPlanSummary(
          format: format,
          itemCount: plan.items.length,
          totalBytes: plan.totalBytes,
          skippedCount: plan.skippedCount,
        );
      }(),
  ];
}
