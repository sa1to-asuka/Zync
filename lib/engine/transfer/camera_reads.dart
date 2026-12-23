import 'dart:async';
import 'dart:typed_data';

import '../../protocol/camera_driver.dart';

class CameraReadCancelled implements Exception {
  const CameraReadCancelled();
}

enum CameraReadPriority { foreground, background }

/// Shares one serial FIFO lane per camera connection.
///
/// A chunk never overlaps a preview request, formal download or live-view
/// command at the transport. Identical keys share one physical read. A
/// foreground caller promotes an already queued background read, and each
/// waiter keeps its own cancellation predicate.
class CameraReads {
  CameraReads._();

  static final Expando<CameraReads> _instances = Expando<CameraReads>();

  static CameraReads of(CameraDriver driver) =>
      _instances[driver] ??= CameraReads._();

  final Map<String, _ReadGroup> _inFlight = <String, _ReadGroup>{};
  final List<_ReadGroup> _queue = <_ReadGroup>[];
  bool _draining = false;

  Future<Uint8List> run(
    String key,
    Future<Uint8List> Function() load, {
    CameraReadPriority priority = CameraReadPriority.foreground,
    bool Function()? isActive,
  }) {
    final waiter = _ReadWaiter(checkActive: isActive);
    final existing = _inFlight[key];
    if (existing != null) {
      existing.waiters.add(waiter);
      if (priority == CameraReadPriority.foreground) {
        existing.priority = CameraReadPriority.foreground;
      }
      return waiter.completer.future;
    }

    final group = _ReadGroup(
      key: key,
      load: load,
      priority: priority,
      waiters: <_ReadWaiter>[waiter],
    );
    _inFlight[key] = group;
    _queue.add(group);
    if (!_draining) unawaited(_drain());
    return waiter.completer.future;
  }

  Future<void> _drain() async {
    _draining = true;
    try {
      while (_queue.isNotEmpty) {
        final group = _takeNext();
        if (!group.hasActiveWaiter) {
          group.completeError(const CameraReadCancelled());
          _remove(group);
          continue;
        }
        try {
          final result = await group.load();
          for (final waiter in group.waiters) {
            if (waiter.isActive) {
              waiter.complete(result);
            } else {
              waiter.completeError(const CameraReadCancelled());
            }
          }
        } catch (error, stackTrace) {
          for (final waiter in group.waiters) {
            if (waiter.isActive) {
              waiter.completeError(error, stackTrace);
            } else {
              waiter.completeError(const CameraReadCancelled());
            }
          }
        } finally {
          group.waiters.clear();
          _remove(group);
        }
      }
    } finally {
      _draining = false;
    }
  }

  _ReadGroup _takeNext() {
    final foreground = _queue.indexWhere(
      (group) => group.priority == CameraReadPriority.foreground,
    );
    return _queue.removeAt(foreground < 0 ? 0 : foreground);
  }

  void _remove(_ReadGroup group) {
    if (identical(_inFlight[group.key], group)) {
      _inFlight.remove(group.key);
    }
  }
}

class _ReadGroup {
  _ReadGroup({
    required this.key,
    required this.load,
    required this.priority,
    required this.waiters,
  });

  final String key;
  final Future<Uint8List> Function() load;
  CameraReadPriority priority;
  final List<_ReadWaiter> waiters;

  bool get hasActiveWaiter => waiters.any((waiter) => waiter.isActive);

  void completeError(Object error, [StackTrace? stackTrace]) {
    for (final waiter in waiters) {
      waiter.completeError(error, stackTrace);
    }
  }
}

class _ReadWaiter {
  _ReadWaiter({bool Function()? checkActive}) : _checkActive = checkActive;

  final bool Function()? _checkActive;
  final Completer<Uint8List> completer = Completer<Uint8List>();

  bool get isActive {
    final check = _checkActive;
    if (check == null) return true;
    try {
      return check();
    } catch (_) {
      return false;
    }
  }

  void complete(Uint8List value) {
    if (!completer.isCompleted) completer.complete(value);
  }

  void completeError(Object error, [StackTrace? stackTrace]) {
    if (!completer.isCompleted) {
      completer.completeError(error, stackTrace);
    }
  }
}
