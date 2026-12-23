import 'package:flutter_test/flutter_test.dart';
import 'package:zync/engine/transfer/transfer_metrics.dart';

void main() {
  test('滚动窗口计算传输速度和剩余时间', () {
    final tracker = TransferRateTracker();
    final start = DateTime.utc(2026, 12, 23, 12);
    tracker.record(0, start);
    tracker.record(1024 * 1024, start.add(const Duration(seconds: 2)));

    expect(
      tracker.bytesPerSecondAt(start.add(const Duration(seconds: 2))),
      512 * 1024,
    );
    expect(
      tracker.remainingAt(
        totalBytes: 2 * 1024 * 1024,
        transferredBytes: 1024 * 1024,
        at: start.add(const Duration(seconds: 2)),
      ),
      const Duration(seconds: 2),
    );
  });

  test('长时间没有字节增长时速度归零且不给出虚假 ETA', () {
    final tracker = TransferRateTracker();
    final start = DateTime.utc(2026, 12, 23, 12);
    tracker.record(0, start);
    tracker.record(1000, start.add(const Duration(seconds: 1)));
    final stalledAt = start.add(const Duration(seconds: 5));
    expect(tracker.bytesPerSecondAt(stalledAt), 0);
    expect(
      tracker.remainingAt(
        totalBytes: 2000,
        transferredBytes: 1000,
        at: stalledAt,
      ),
      isNull,
    );
  });

  test('总字节回退时重建窗口，清理已完成任务不会污染新传输速度', () {
    final tracker = TransferRateTracker();
    final start = DateTime.utc(2026, 12, 23, 12);
    tracker.record(0, start);
    tracker.record(10 * 1024 * 1024, start.add(const Duration(seconds: 2)));
    tracker.record(0, start.add(const Duration(seconds: 3)));
    tracker.record(1024 * 1024, start.add(const Duration(seconds: 5)));
    expect(
      tracker.bytesPerSecondAt(start.add(const Duration(seconds: 5))),
      512 * 1024,
    );
  });
}
