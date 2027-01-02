import 'dart:math' as math;
import 'dart:typed_data';

import 'package:image/image.dart' as img;

import '../../core/utils/capture_date.dart';
import '../../protocol/camera_driver.dart';
import 'camera_sequence_store.dart';

final _clock = RegExp(
  r'^(?:\d{8}T\d{6}|\d{4}[:.\-]\d\d[:.\-]\d\d[ T]\d\d:\d\d:\d\d)(?:\.(\d{1,6}))?(?:Z|[+\-]\d{2}:?\d{2})?$',
);
final _fileNumber = RegExp(r'^(.*?)(\d+)(?:\.[^.]+)$');

bool cameraFramesAreConsecutive(CameraFileItem older, CameraFileItem newer) {
  if (older.storageId != newer.storageId || older.isVideo || newer.isVideo) {
    return false;
  }
  final first = _fileNumber.firstMatch(older.fileName);
  final next = _fileNumber.firstMatch(newer.fileName);
  return first != null &&
      next != null &&
      first.group(1)?.toUpperCase() == next.group(1)?.toUpperCase() &&
      int.tryParse(next.group(2)!) == (int.tryParse(first.group(2)!) ?? -2) + 1;
}

bool cameraBurstNeedsPreciseTime(CameraFileItem older, CameraFileItem newer) {
  if (!cameraFramesAreConsecutive(older, newer)) return false;
  final a = _time(older.effectiveCaptureDate);
  final b = _time(newer.effectiveCaptureDate);
  if (a == null || b == null) return true;
  final secondsApart = b.time ~/ 1000000 - a.time ~/ 1000000;
  return secondsApart >= 0 && secondsApart <= 1;
}

/// Nikon records continuous shutter mode in ordinary MakerNote metadata.
/// Use it with measured frame spacing so camera movement does not split a burst.
List<List<CameraFileItem>> nikonRecordedBursts(
  List<CameraFileItem> newestFirst,
  Map<String, String?> timestamps,
  Set<String> continuous, {
  Set<String> excluded = const {},
}) {
  final cards = <int, List<CameraFileItem>>{};
  for (final file in newestFirst.reversed) {
    cards.putIfAbsent(file.storageId, () => []).add(file);
  }
  final groups = <List<CameraFileItem>>[];
  for (final files in cards.values) {
    var run = <CameraFileItem>[];
    int? last;
    int? previousGap;
    for (final file in files) {
      final key = cameraSequenceFrameKey(file);
      final time = _time(timestamps[key] ?? file.effectiveCaptureDate);
      final eligible =
          continuous.contains(key) &&
          !excluded.contains(key) &&
          time != null &&
          time.fractional &&
          !file.isVideo;
      final gap = last == null || time == null ? null : time.time - last;
      if (!eligible ||
          gap == null ||
          gap <= 0 ||
          gap > 520000 ||
          (previousGap != null && gap >= 180000 && gap >= previousGap * 3) ||
          !cameraFramesAreConsecutive(run.last, file)) {
        if (run.length >= 2) groups.add(run);
        run = [];
        previousGap = null;
      } else {
        previousGap = gap;
      }
      if (eligible) run.add(file);
      last = eligible ? time.time : null;
    }
    if (run.length >= 2) groups.add(run);
  }
  return groups;
}

({int time, bool fractional})? _time(String rawDate) {
  final raw = rawDate.trim();
  final match = _clock.firstMatch(raw);
  final key = captureDateSortKey(raw);
  if (match == null || key == null) return null;
  int number(int from, int to) => int.parse(key.substring(from, to));
  final time = DateTime.utc(
    number(0, 4),
    number(4, 6),
    number(6, 8),
    number(8, 10),
    number(10, 12),
    number(12, 14),
  );
  final digits = match.group(1);
  final micros = digits == null ? 0 : int.parse(digits.padRight(6, '0'));
  return (
    time: time.microsecondsSinceEpoch + micros,
    fractional: digits != null,
  );
}

/// Time and consecutive file numbers only nominate candidates. The caller
/// must independently verify that every thumbnail matches the first frame.
List<List<CameraFileItem>> cameraCadenceCandidates(
  List<CameraFileItem> frames,
  Set<String> knownKeys, {
  Map<String, String?> preciseTimes = const {},
}) {
  ({int time, bool fractional})? timeOf(CameraFileItem file) => _time(
    preciseTimes[cameraSequenceFrameKey(file)] ?? file.effectiveCaptureDate,
  );
  final cards = <int, List<CameraFileItem>>{};
  for (final frame in frames.reversed) {
    cards.putIfAbsent(frame.storageId, () => []).add(frame);
  }
  final output = <List<CameraFileItem>>[];
  for (final card in cards.values) {
    var start = 0;
    while (start < card.length) {
      final first = timeOf(card[start]);
      if (first == null ||
          card[start].isVideo ||
          knownKeys.contains(cameraSequenceFrameKey(card[start]))) {
        start++;
        continue;
      }
      final fast = first.fractional;
      final limit = fast ? 850000 : 2000000;
      final gaps = <int>[];
      var end = start + 1;
      while (end < card.length) {
        final previous = card[end - 1];
        final current = card[end];
        final a = timeOf(previous);
        final b = timeOf(current);
        if (a == null || b == null) break;
        final gap = b.time - a.time;
        if (knownKeys.contains(cameraSequenceFrameKey(current)) ||
            !cameraFramesAreConsecutive(previous, current) ||
            a.fractional != fast ||
            b.fractional != fast ||
            gap < (fast ? 35000 : 1000000) ||
            gap > limit)
          break;
        gaps.add(gap);
        end++;
      }
      if (gaps.length >= (fast ? 3 : 4) && gaps.length <= 31) {
        final minGap = gaps.reduce(math.min);
        final maxGap = gaps.reduce(math.max);
        final last = timeOf(card[end - 1])!;
        final before = start == 0 ? null : timeOf(card[start - 1]);
        final after = end == card.length ? null : timeOf(card[end]);
        final separation = math.max(2200000, maxGap * 3);
        if (maxGap <= minGap * 1.5 &&
            (start == 0 ||
                before != null && first.time - before.time >= separation) &&
            (end == card.length ||
                after != null && after.time - last.time >= separation)) {
          output.add(card.sublist(start, end));
        }
      }
      start = end;
    }
  }
  return output;
}

/// Nearby timestamps only nominate a burst. The caller verifies the actual
/// content and splits separate scenes before persisting any group.
List<List<CameraFileItem>> cameraShortBurstCandidates(
  List<CameraFileItem> newestFirst,
  Set<String> knownKeys, {
  Map<String, String?> preciseTimes = const {},
  bool sustained = false,
}) {
  final byCard = <int, List<CameraFileItem>>{};
  for (final file in newestFirst.reversed) {
    byCard.putIfAbsent(file.storageId, () => []).add(file);
  }
  final candidates = <List<CameraFileItem>>[];
  for (final card in byCard.values) {
    var start = 0;
    int? previousGap;
    for (var i = 1; i <= card.length; i++) {
      int? gap;
      if (i < card.length) {
        final older = card[i - 1];
        final newer = card[i];
        final a = cameraSequenceFrameKey(older);
        final b = cameraSequenceFrameKey(newer);
        if (!knownKeys.contains(a) &&
            !knownKeys.contains(b) &&
            cameraFramesAreConsecutive(older, newer)) {
          final first = _time(preciseTimes[a] ?? older.effectiveCaptureDate);
          final next = _time(preciseTimes[b] ?? newer.effectiveCaptureDate);
          if (first != null && next != null) {
            if (first.fractional && next.fractional) {
              final delta = next.time - first.time;
              if (delta > 0 && delta <= (sustained ? 1250000 : 420000)) {
                gap = delta;
              }
              // Some cameras pad whole-second PTP values with zero fractions.
              if (delta == 0 &&
                  preciseTimes[a] == null &&
                  preciseTimes[b] == null) {
                gap = 0;
              }
            } else {
              final seconds = next.time ~/ 1000000 - first.time ~/ 1000000;
              if (seconds >= 0 && seconds <= (sustained ? 1 : 0)) gap = 0;
            }
          }
        }
      }
      final stop =
          gap == null ||
          (gap >= (sustained ? 750000 : 1) &&
              previousGap != null &&
              previousGap > 0 &&
              gap >= previousGap * 3);
      if (stop) {
        if (i - start >= (sustained ? 4 : 2)) {
          candidates.add(card.sublist(start, i));
        }
        start = i;
      }
      previousGap = stop ? null : gap;
    }
  }
  return candidates;
}

bool cameraThumbnailsMatch(List<Uint8List> photos) {
  if (photos.length < 4) return false;
  final runs = cameraMatchingBurstRuns((photos: photos, strict: false));
  return runs.length == 1 && runs.single.length == photos.length;
}

List<List<int>> cameraMatchingBurstRuns(
  ({List<Uint8List> photos, bool strict}) input,
) {
  final runs = <List<int>>[];
  img.Image? reference;
  var run = <int>[];
  for (final (index, bytes) in input.photos.indexed) {
    final decoded = img.decodeImage(bytes);
    final sample = decoded == null
        ? null
        : img.copyResize(
            img.bakeOrientation(decoded),
            height: 32,
            interpolation: img.Interpolation.average,
          );
    final anchor = reference;
    if (sample != null &&
        anchor != null &&
        _close(anchor, sample, strict: input.strict)) {
      run.add(index);
      continue;
    }
    if (run.length >= 2) runs.add(run);
    reference = sample;
    run = sample == null ? [] : [index];
  }
  if (run.length >= 2) runs.add(run);
  return runs;
}

bool _close(img.Image a, img.Image b, {required bool strict}) {
  if ((a.width - b.width).abs() > 2 || a.width < 12 || b.width < 12)
    return false;
  for (var dy = -1; dy <= 1; dy++) {
    for (var dx = -1; dx <= 1; dx++) {
      var sumA = 0.0,
          sumB = 0.0,
          aa = 0.0,
          bb = 0.0,
          ab = 0.0,
          difference = 0.0;
      var count = 0;
      for (var y = 2; y < 30; y++) {
        for (var x = 2; x < math.min(a.width, b.width) - 2; x++) {
          final p = a.getPixel(x, y);
          final q = b.getPixel(x + dx, y + dy);
          final va = p.luminance;
          final vb = q.luminance;
          sumA += va;
          sumB += vb;
          aa += va * va;
          bb += vb * vb;
          ab += va * vb;
          difference +=
              (p.r - q.r).abs() + (p.g - q.g).abs() + (p.b - q.b).abs();
          count++;
        }
      }
      final varianceA = aa - sumA * sumA / count;
      final varianceB = bb - sumB * sumB / count;
      if (varianceA < count * 144 || varianceB < count * 144) continue;
      final correlation =
          (ab - sumA * sumB / count) / math.sqrt(varianceA * varianceB);
      if (correlation >= (strict ? .99 : .985) &&
          difference / (count * 3) <= (strict ? 7 : 9))
        return true;
    }
  }
  return false;
}
