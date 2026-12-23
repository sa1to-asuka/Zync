import 'dart:collection';

/// Tracks transfer throughput from cumulative byte counters.
///
/// Samples are kept in a short rolling window so a transient camera stall
/// lowers the displayed speed without making the estimate jump forever.
class TransferRateTracker {
  TransferRateTracker({
    this.window = const Duration(seconds: 4),
    this.staleAfter = const Duration(seconds: 3),
  });

  final Duration window;
  final Duration staleAfter;
  final Queue<_RateSample> _samples = Queue<_RateSample>();

  void clear() => _samples.clear();

  void record(int totalBytes, DateTime at) {
    if (totalBytes < 0) return;
    if (_samples.isNotEmpty && at.isBefore(_samples.last.at)) {
      clear();
    }
    if (_samples.isNotEmpty && totalBytes < _samples.last.totalBytes) {
      clear();
    }
    final previous = _samples.isEmpty ? null : _samples.last;
    if (previous != null &&
        previous.totalBytes == totalBytes &&
        previous.at == at) {
      return;
    }
    if (previous != null &&
        previous.totalBytes == totalBytes &&
        _samples.length >= 2) {
      _samples.removeLast();
    }
    _samples.addLast(_RateSample(totalBytes, at));
    while (_samples.length > 2 && at.difference(_samples.first.at) > window) {
      _samples.removeFirst();
    }
    // A timestamp-only update is equivalent to the previous sample. Keep the
    // newest timestamp so a stalled transfer becomes stale at the right time.
  }

  double bytesPerSecondAt(DateTime at) {
    if (_samples.length < 2) return 0;
    final last = _samples.last;
    if (at.difference(last.at) > staleAfter) return 0;
    final first = _samples.first;
    final seconds = last.at.difference(first.at).inMicroseconds / 1e6;
    if (seconds <= 0 || last.totalBytes < first.totalBytes) return 0;
    return (last.totalBytes - first.totalBytes) / seconds;
  }

  Duration? remainingAt({
    required int totalBytes,
    required int transferredBytes,
    required DateTime at,
  }) {
    final remaining = totalBytes - transferredBytes;
    if (remaining <= 0) return Duration.zero;
    final speed = bytesPerSecondAt(at);
    if (speed <= 0) return null;
    final seconds = remaining / speed;
    if (!seconds.isFinite || seconds <= 0) return null;
    return Duration(milliseconds: (seconds * 1000).ceil());
  }
}

class _RateSample {
  const _RateSample(this.totalBytes, this.at);

  final int totalBytes;
  final DateTime at;
}
