import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';

import '../../core/constants/ptp_opcodes.dart';
import '../../core/settings/app_settings.dart';
import '../../core/utils/app_log_manager.dart';
import '../../core/utils/camera_error_mapper.dart';
import '../../l10n/l10n.dart';
import '../../protocol/camera_driver.dart';
import '../../protocol/camera_native_bridge.dart';
import '../../protocol/ptp_ip_client.dart';
import 'camera_reads.dart';
import 'download_queue_store.dart';
import 'export_history_manager.dart';
import 'keep_alive_arbiter.dart';
import 'transfer_metrics.dart';

enum DownloadTaskStatus {
  queued,
  downloading,
  paused,
  pausedWaitingReconnect,
  failed,
  completed,
  canceled,
}

class DownloadTask {
  DownloadTask({
    required this.fileItem,
    this.status = DownloadTaskStatus.queued,
    this.downloadedBytes = 0,
    required this.totalBytes,
    this.progress = 0,
    this.localPath,
    this.error,
    this.retryCount = 0,
    this.partPath,
    this.batchGroupId,
    this.needsHandleRefresh = false,
  });

  CameraFileItem fileItem;
  DownloadTaskStatus status;
  int downloadedBytes;
  int totalBytes;
  double progress;
  String? localPath;
  String? error;
  int retryCount;
  String? partPath;
  String? batchGroupId;
  bool cancelRequested = false;
  bool needsHandleRefresh = false;

  String get id => DownloadQueueEntry.buildId(
    storageId: fileItem.storageId,
    fileName: fileItem.fileName,
    captureDate: fileItem.captureDate,
    sizeBytes: totalBytes,
  );

  bool get isPending =>
      status == DownloadTaskStatus.queued ||
      status == DownloadTaskStatus.downloading ||
      status == DownloadTaskStatus.paused ||
      status == DownloadTaskStatus.pausedWaitingReconnect;

  bool get isCancelable =>
      status == DownloadTaskStatus.queued ||
      status == DownloadTaskStatus.paused ||
      status == DownloadTaskStatus.pausedWaitingReconnect ||
      status == DownloadTaskStatus.failed ||
      status == DownloadTaskStatus.downloading;
}

enum TransferKeepAliveState { none, active, paused }

bool bytesContainExifMarker(List<int> bytes) {
  const marker = <int>[0x45, 0x78, 0x69, 0x66, 0x00, 0x00];
  final limit = bytes.length - marker.length;
  for (var i = 0; i <= limit; i++) {
    var matched = true;
    for (var j = 0; j < marker.length; j++) {
      if (bytes[i + j] != marker[j]) {
        matched = false;
        break;
      }
    }
    if (matched) return true;
  }
  return false;
}

void logExportExifPresence(File file, String fileName) {
  try {
    final raf = file.openSync();
    try {
      final head = raf.readSync(128 * 1024);
      final hasExif = bytesContainExifMarker(head);
      AppLogManager.instance.add(
        '导出 $fileName：${file.lengthSync()} 字节，原图 EXIF=${hasExif ? "有" : "无"}',
      );
    } finally {
      raf.closeSync();
    }
  } catch (e) {
    AppLogManager.instance.add('导出 $fileName：EXIF 检查失败 $e');
  }
}

TransferKeepAliveState transferKeepAliveState({
  required int queued,
  required int downloading,
  required bool paused,
}) {
  if (queued == 0 && downloading == 0) return TransferKeepAliveState.none;
  return paused ? TransferKeepAliveState.paused : TransferKeepAliveState.active;
}

typedef TransferStorageSpaceProvider = Future<int> Function();
typedef TransferSavedLengthProvider = Future<int?> Function(String target);
typedef TransferSavedDelete = Future<bool> Function(String target);
typedef TransferSaveMedia = Future<String?> Function(
  String sourcePath,
  String fileName, {
  String? subDir,
});
typedef TransferRetryDelay = Future<void> Function(Duration duration);
typedef TransferCompletionNotifier = Future<void> Function({
  required String title,
  required String message,
});

const int _transferChunkBytes = 512 * 1024;
const int _storageReserveBytes = 32 * 1024 * 1024;

/// One serial, resumable camera transfer queue.
///
/// Every camera read goes through [CameraReads], so a preview cannot overlap a
/// formal media transfer on the same PTP transport. A task only becomes
/// completed after both the temporary and saved files match the declared size.
class DownloadManager extends ChangeNotifier {
  DownloadManager({
    required this.driver,
    DateTime Function()? clock,
    TransferStorageSpaceProvider? storageSpaceProvider,
    TransferSaveMedia? saveMedia,
    TransferSavedLengthProvider? savedLengthProvider,
    TransferSavedDelete? savedDelete,
    TransferRetryDelay? retryDelay,
    TransferCompletionNotifier? completionNotifier,
    Future<Directory> Function()? tempDirectoryProvider,
    this.retryBackoff = const <Duration>[
      Duration(seconds: 2),
      Duration(seconds: 5),
      Duration(seconds: 10),
      Duration(seconds: 30),
    ],
  }) : _clock = clock ?? DateTime.now,
       _storageSpaceProvider =
           storageSpaceProvider ?? CameraNativeBridge.availableStorageBytes,
       _saveMedia = saveMedia ?? CameraNativeBridge.saveMediaToGallery,
       _savedLengthProvider =
           savedLengthProvider ?? CameraNativeBridge.savedMediaLength,
       _savedDelete = savedDelete ?? CameraNativeBridge.deleteMedia,
       _retryDelay =
           retryDelay ?? ((duration) => Future<void>.delayed(duration)),
       _completionNotifier =
           completionNotifier ??
           (({required title, required message}) =>
               CameraNativeBridge.notifyTransferComplete(
                 title: title,
                 message: message,
               )),
       _tempDirectoryProvider =
           tempDirectoryProvider ?? _defaultTempDirectoryProvider;

  final CameraDriver driver;
  final DateTime Function() _clock;
  final TransferStorageSpaceProvider _storageSpaceProvider;
  final TransferSaveMedia _saveMedia;
  final TransferSavedLengthProvider _savedLengthProvider;
  final TransferSavedDelete _savedDelete;
  final TransferRetryDelay _retryDelay;
  final TransferCompletionNotifier _completionNotifier;
  final Future<Directory> Function() _tempDirectoryProvider;
  final List<Duration> retryBackoff;

  final List<DownloadTask> _tasks = <DownloadTask>[];
  final TransferRateTracker _rate = TransferRateTracker();
  DownloadQueueStore? _store;
  bool _isProcessing = false;
  bool _disposed = false;
  Future<void>? _resumeFuture;
  bool _wasWorking = false;
  int _completedSinceWork = 0;
  bool _interruptedSinceWork = false;
  String? _activeBatchId;

  bool _isPowerPaused = false;
  bool _isManualPaused = false;
  String _powerPauseReason = '';
  Future<void>? _powerCheck;

  static const Duration _keepAliveThrottle = Duration(milliseconds: 500);
  static const String _keepAliveKey = 'transfer';
  DateTime _lastKeepAliveSync = DateTime.fromMillisecondsSinceEpoch(0);
  TransferKeepAliveState _keepAliveState = TransferKeepAliveState.none;

  bool get _powerProtectionEnabled =>
      AppSettings.instance.powerProtectionEnabled;
  int get _lowPowerThreshold => AppSettings.instance.powerThreshold;
  bool get _notifyDownloads => AppSettings.instance.notifyDownloads;

  @override
  void notifyListeners() {
    if (_disposed) return;
    _syncTransferKeepAlive();
    _store?.scheduleSave(_snapshotForStore(), manualPaused: _isManualPaused);
    super.notifyListeners();
  }

  List<DownloadQueueEntry> _snapshotForStore() => _tasks
      .where(
        (task) =>
            task.status != DownloadTaskStatus.completed &&
            task.status != DownloadTaskStatus.canceled,
      )
      .map(_toEntry)
      .toList(growable: false);

  void persistQueueForBackground() {
    final store = _store;
    if (store == null || _disposed) return;
    unawaited(
      store
          .save(_snapshotForStore(), manualPaused: _isManualPaused)
          .catchError(
            (Object error) =>
                AppLogManager.instance.add('Transfer checkpoint: $error'),
          ),
    );
  }

  Future<void> _persistCompletedTask(DownloadTask completed) async {
    final store = _store;
    if (store == null) return;
    final remaining = _tasks
        .where(
          (task) =>
              !identical(task, completed) &&
              task.status != DownloadTaskStatus.completed &&
              task.status != DownloadTaskStatus.canceled,
        )
        .map(_toEntry)
        .toList(growable: false);
    await store.save(remaining, manualPaused: _isManualPaused);
  }

  DownloadQueueEntry _toEntry(DownloadTask task) => DownloadQueueEntry(
    id: task.id,
    storageId: task.fileItem.storageId,
    handle: task.fileItem.handle,
    fileName: task.fileItem.fileName,
    captureDate: task.fileItem.captureDate,
    sizeBytes: task.totalBytes,
    isRaw: task.fileItem.isRaw,
    isVideo: task.fileItem.isVideo,
    tempPartPath: task.partPath ?? '',
    targetPath: task.localPath ?? '',
    bytesTransferred: task.downloadedBytes,
    status: _statusToQueue(task.status),
    batchGroupId: task.batchGroupId,
    lastError: task.error,
  );

  static DownloadQueueStatus _statusToQueue(DownloadTaskStatus status) =>
      switch (status) {
        DownloadTaskStatus.queued => DownloadQueueStatus.queued,
        DownloadTaskStatus.downloading => DownloadQueueStatus.downloading,
        DownloadTaskStatus.paused => DownloadQueueStatus.paused,
        DownloadTaskStatus.pausedWaitingReconnect =>
          DownloadQueueStatus.pausedWaitingReconnect,
        DownloadTaskStatus.failed => DownloadQueueStatus.failed,
        DownloadTaskStatus.completed => DownloadQueueStatus.completed,
        DownloadTaskStatus.canceled => DownloadQueueStatus.canceled,
      };

  static DownloadTaskStatus _statusFromQueue(DownloadQueueStatus status) =>
      switch (status) {
        DownloadQueueStatus.queued => DownloadTaskStatus.queued,
        DownloadQueueStatus.downloading => DownloadTaskStatus.queued,
        DownloadQueueStatus.paused => DownloadTaskStatus.paused,
        DownloadQueueStatus.pausedWaitingReconnect =>
          DownloadTaskStatus.pausedWaitingReconnect,
        DownloadQueueStatus.failed => DownloadTaskStatus.failed,
        DownloadQueueStatus.completed => DownloadTaskStatus.completed,
        DownloadQueueStatus.canceled => DownloadTaskStatus.canceled,
      };

  void _syncTransferKeepAlive() {
    final waiting = queuedCount + pausedCount + waitingReconnectCount;
    final next = transferKeepAliveState(
      queued: waiting,
      downloading: activeCount,
      paused: isPaused || pausedCount > 0,
    );
    final isTransition = next != _keepAliveState;
    if (!isTransition &&
        DateTime.now().difference(_lastKeepAliveSync) < _keepAliveThrottle) {
      return;
    }
    _lastKeepAliveSync = DateTime.now();
    final previous = _keepAliveState;
    _keepAliveState = next;

    final arbiter = KeepAliveArbiter.instance;
    if (next == TransferKeepAliveState.none) {
      if (previous != TransferKeepAliveState.none) {
        arbiter.release(_keepAliveKey);
        final hasFreshCompletion = _completedSinceWork > 0;
        _completedSinceWork = 0;
        if (_wasWorking &&
            hasFreshCompletion &&
            !_interruptedSinceWork &&
            _notifyDownloads &&
            !isPaused) {
          unawaited(
            _completionNotifier(
              title: L10n.current.transferCompleteTitle,
              message: L10n.current.transferFinished,
            ),
          );
        }
      }
      _wasWorking = false;
      return;
    }
    if (previous == TransferKeepAliveState.none) {
      _completedSinceWork = 0;
      _interruptedSinceWork = false;
      _rate.clear();
    }
    _wasWorking = true;
    if (previous == TransferKeepAliveState.none) {
      arbiter.acquire(
        _keepAliveKey,
        title: EngineL10n.transferKeepAliveTitle(L10n.current.localeName),
      );
    }
    arbiter.update(
      _keepAliveKey,
      completed: transferredBytes,
      total: totalTransferBytes,
      paused: next == TransferKeepAliveState.paused,
    );
  }

  int get transferredBytes => _tasks
      .where((task) => task.status != DownloadTaskStatus.canceled)
      .fold<int>(
        0,
        (sum, task) =>
            sum +
            mathMin(
              task.downloadedBytes,
              task.totalBytes < 0 ? 0 : task.totalBytes,
            ),
      );

  int get totalTransferBytes => _tasks
      .where((task) => task.status != DownloadTaskStatus.canceled)
      .fold<int>(
        0,
        (sum, task) => sum + (task.totalBytes < 0 ? 0 : task.totalBytes),
      );

  double get progress {
    final total = totalTransferBytes;
    if (total <= 0) {
      final count = totalCount;
      if (count == 0) return 0;
      return completedCount / count;
    }
    return (transferredBytes / total).clamp(0.0, 1.0);
  }

  double get bytesPerSecond =>
      isPaused || activeCount == 0 ? 0 : _rate.bytesPerSecondAt(_clock());

  Duration? get remainingTime {
    final remaining = totalTransferBytes - transferredBytes;
    if (remaining <= 0) return Duration.zero;
    if (isPaused || activeCount == 0) return null;
    return _rate.remainingAt(
      totalBytes: totalTransferBytes,
      transferredBytes: transferredBytes,
      at: _clock(),
    );
  }

  int get pendingCount => _tasks.where((task) => task.isPending).length;

  int get waitingReconnectCount => _tasks
      .where((task) => task.status == DownloadTaskStatus.pausedWaitingReconnect)
      .length;

  Future<void> attachStore(DownloadQueueStore store) async {
    _store = store;
    final restored = await store.loadState();
    _isManualPaused = restored.manualPaused;
    if (restored.entries.isEmpty) return;
    final connected = driver.isConnected;
    for (final entry in restored.entries) {
      if (_tasks.any((task) => task.id == entry.id)) continue;
      var actual = await _fileLength(entry.tempPartPath);
      if (actual != null &&
          entry.sizeBytes > 0 &&
          actual > entry.sizeBytes &&
          entry.tempPartPath.isNotEmpty) {
        try {
          await File(entry.tempPartPath).delete();
        } catch (_) {}
        actual = null;
      }
      final reconciled = reconcilePartWithDisk(
        entry,
        actual,
        isConnected: connected,
      );
      final restoredStatus = _statusFromQueue(reconciled.status);
      _tasks.add(
        DownloadTask(
          fileItem: CameraFileItem(
            handle: entry.handle,
            storageId: entry.storageId,
            format: entry.isRaw ? 0xB101 : 0,
            size: entry.sizeBytes,
            fileName: entry.fileName,
            captureDate: entry.captureDate,
          ),
          totalBytes: entry.sizeBytes,
          downloadedBytes: reconciled.bytesTransferred,
          status: restoredStatus,
          partPath: entry.tempPartPath.isEmpty ? null : entry.tempPartPath,
          batchGroupId: entry.batchGroupId,
          error: reconciled.lastError,
          // Object handles belong to one PTP session. A task restored from
          // disk must always be rebound before its first range request.
          needsHandleRefresh:
              restoredStatus != DownloadTaskStatus.completed &&
              restoredStatus != DownloadTaskStatus.canceled,
        ),
      );
    }
    notifyListeners();
    if (connected) {
      unawaited(resumeAfterReconnect());
    }
  }

  void pauseForReconnect() {
    var changed = false;
    for (final task in _tasks) {
      if (task.status == DownloadTaskStatus.completed ||
          task.status == DownloadTaskStatus.canceled) {
        continue;
      }
      if (task.status == DownloadTaskStatus.queued ||
          task.status == DownloadTaskStatus.downloading) {
        task.status = DownloadTaskStatus.pausedWaitingReconnect;
        changed = true;
      }
      if (!task.needsHandleRefresh) {
        // PTP object handles are scoped to a camera session. This includes
        // tasks the user paused individually: disconnecting and reconnecting
        // changes their handles even though their paused status must survive.
        task.needsHandleRefresh = true;
        changed = true;
      }
    }
    if (changed) {
      _markTransferInterrupted();
      notifyListeners();
    }
  }

  Future<void> resumeAfterReconnect() {
    final running = _resumeFuture;
    if (running != null) return running;
    final future = _resumeAfterReconnect();
    _resumeFuture = future;
    return future.whenComplete(() {
      if (identical(_resumeFuture, future)) _resumeFuture = null;
    });
  }

  Future<void> _resumeAfterReconnect() async {
    final refreshable = _tasks
        .where(
          (task) =>
              task.needsHandleRefresh &&
              task.status != DownloadTaskStatus.failed &&
              task.status != DownloadTaskStatus.completed &&
              task.status != DownloadTaskStatus.canceled,
        )
        .toList(growable: false);
    if (refreshable.isEmpty) {
      if (!isPaused) unawaited(_processQueue());
      return;
    }
    if (!driver.isConnected) return;

    final byStorage = <int, List<CameraFileItem>?>{};
    for (final task in refreshable) {
      if (!driver.isConnected) break;
      final entry = _toEntry(task);
      CameraFileItem? current;
      if (entry.captureDate.isNotEmpty) {
        try {
          final candidate = await driver.getObjectInfo(entry.handle);
          if (candidate != null &&
              candidate.storageId == entry.storageId &&
              candidate.fileName == entry.fileName &&
              candidate.size == entry.sizeBytes &&
              candidate.captureDate == entry.captureDate) {
            current = candidate;
          }
        } catch (_) {
          // Handles are allowed to change when the camera reconnects.
        }
      }
      if (current == null && !byStorage.containsKey(entry.storageId)) {
        byStorage[entry.storageId] = await _indexStorage(entry.storageId);
      }
      if (!driver.isConnected) break;
      if (task.status == DownloadTaskStatus.completed ||
          task.status == DownloadTaskStatus.canceled ||
          !_tasks.contains(task)) {
        continue;
      }
      final candidates = current == null
          ? byStorage[entry.storageId]
          : [current];
      if (candidates == null) {
        // The storage index itself failed (camera busy, disconnect during the
        // scan, etc.). Keep the old part and status for a later retry rather
        // than declaring the source file missing.
        if (task.status == DownloadTaskStatus.queued) {
          task.status = DownloadTaskStatus.pausedWaitingReconnect;
        }
        task.error = L10n.current.sourceIssue;
        continue;
      }
      final handle = matchHandleFor(
        entry,
        candidates.where(
          (candidate) =>
              task.downloadedBytes == 0 ||
              entry.captureDate.isEmpty ||
              entry.captureDate == candidate.captureDate,
        ),
      );
      if (handle == null) {
        task.error = L10n.current.sourceIssue;
        if (task.status != DownloadTaskStatus.paused) {
          task.status = DownloadTaskStatus.failed;
        }
        continue;
      }
      final renewed = candidates.firstWhere(
        (candidate) => candidate.handle == handle,
      );
      task.fileItem = renewed;
      task.totalBytes = renewed.size > 0 ? renewed.size : task.totalBytes;
      task.needsHandleRefresh = false;
      if (task.status == DownloadTaskStatus.pausedWaitingReconnect) {
        task.status = DownloadTaskStatus.queued;
      }
      task.error = null;
      task.retryCount = 0;
    }
    notifyListeners();
    if (!isPaused) unawaited(_processQueue());
  }

  Future<List<CameraFileItem>?> _indexStorage(int storageId) async {
    try {
      final handles = await driver.listObjectHandles(storageId);
      if (!driver.isConnected) return null;
      final result = <CameraFileItem>[];
      for (final handle in handles) {
        if (!driver.isConnected) return null;
        final info = await driver.getObjectInfo(handle);
        if (info != null) result.add(info);
      }
      return result;
    } catch (_) {
      return null;
    }
  }

  Future<int?> _fileLength(String? path) async {
    if (path == null || path.isEmpty) return null;
    try {
      final file = File(path);
      return await file.exists() ? await file.length() : null;
    } catch (_) {
      return null;
    }
  }

  void beginBatch(String batchGroupId) => _activeBatchId = batchGroupId;
  void endBatch() => _activeBatchId = null;

  bool pauseTask(DownloadTask task) {
    if (task.cancelRequested) return false;
    if (task.status == DownloadTaskStatus.queued ||
        task.status == DownloadTaskStatus.pausedWaitingReconnect ||
        task.status == DownloadTaskStatus.downloading) {
      task.status = DownloadTaskStatus.paused;
      task.error = null;
      _markTransferInterrupted();
      notifyListeners();
      return true;
    }
    return false;
  }

  bool resumeTask(DownloadTask task) {
    if (task.status != DownloadTaskStatus.paused) return false;
    task.error = null;
    if (task.needsHandleRefresh) {
      task.status = DownloadTaskStatus.pausedWaitingReconnect;
      notifyListeners();
      unawaited(resumeAfterReconnect());
      return true;
    }
    task.status = DownloadTaskStatus.queued;
    notifyListeners();
    unawaited(_processQueue());
    return true;
  }

  bool cancelTask(DownloadTask task) {
    if (!task.isCancelable) return false;
    if (task.status == DownloadTaskStatus.downloading) {
      task.cancelRequested = true;
      task.error = null;
      _markTransferInterrupted();
      notifyListeners();
      return true;
    }
    task.status = DownloadTaskStatus.canceled;
    task.error = null;
    _markTransferInterrupted();
    final part = task.partPath;
    if (part != null) unawaited(_deleteIfExists(File(part)));
    notifyListeners();
    return true;
  }

  bool removeTask(DownloadTask task) {
    if (task.status == DownloadTaskStatus.downloading ||
        task.status == DownloadTaskStatus.queued ||
        task.cancelRequested) {
      return false;
    }
    if (!_tasks.remove(task)) return false;
    final part = task.partPath;
    if (part != null && task.status != DownloadTaskStatus.completed) {
      unawaited(_deleteIfExists(File(part)));
    }
    notifyListeners();
    return true;
  }

  bool prioritizeTask(DownloadTask task) {
    if (!_tasks.contains(task) ||
        (task.status != DownloadTaskStatus.queued &&
            task.status != DownloadTaskStatus.paused &&
            task.status != DownloadTaskStatus.pausedWaitingReconnect)) {
      return false;
    }
    _tasks.remove(task);
    final firstWaiting = _tasks.indexWhere(
      (candidate) =>
          candidate.status == DownloadTaskStatus.queued &&
          !candidate.cancelRequested,
    );
    _tasks.insert(firstWaiting < 0 ? 0 : firstWaiting, task);
    notifyListeners();
    return true;
  }

  /// Reorders the queued/paused/reconnecting subset. [newIndex] is already
  /// adjusted for the removed item, matching `onReorderItem`.
  bool reorderWaiting(int oldIndex, int newIndex) {
    final waiting = _tasks.where(_isWaitingForOrder).toList();
    if (oldIndex < 0 || oldIndex >= waiting.length) return false;
    if (newIndex < 0 || newIndex >= waiting.length) return false;
    if (newIndex == oldIndex) return true;
    final moving = waiting.removeAt(oldIndex);
    waiting.insert(newIndex, moving);
    var cursor = 0;
    for (var i = 0; i < _tasks.length; i++) {
      if (_isWaitingForOrder(_tasks[i])) _tasks[i] = waiting[cursor++];
    }
    notifyListeners();
    return true;
  }

  bool _isWaitingForOrder(DownloadTask task) =>
      task.status == DownloadTaskStatus.queued ||
      task.status == DownloadTaskStatus.paused ||
      task.status == DownloadTaskStatus.pausedWaitingReconnect;

  List<DownloadTask> get tasks => List<DownloadTask>.unmodifiable(_tasks);

  DownloadTask? get currentTask {
    for (final task in _tasks) {
      if (task.status == DownloadTaskStatus.downloading) return task;
    }
    return null;
  }

  List<DownloadTask> get activeTasks => _tasks
      .where((task) => task.status == DownloadTaskStatus.downloading)
      .toList(growable: false);

  List<DownloadTask> get waitingTasks => _tasks
      .where(
        (task) =>
            task.status == DownloadTaskStatus.queued ||
            task.status == DownloadTaskStatus.paused ||
            task.status == DownloadTaskStatus.pausedWaitingReconnect,
      )
      .toList(growable: false);

  int get activeCount => _tasks
      .where((task) => task.status == DownloadTaskStatus.downloading)
      .length;
  int get pausedCount =>
      _tasks.where((task) => task.status == DownloadTaskStatus.paused).length;
  int get completedCount => _tasks
      .where((task) => task.status == DownloadTaskStatus.completed)
      .length;
  int get queuedCount =>
      _tasks.where((task) => task.status == DownloadTaskStatus.queued).length;
  int get failedCount =>
      _tasks.where((task) => task.status == DownloadTaskStatus.failed).length;
  int get totalCount =>
      _tasks.where((task) => task.status != DownloadTaskStatus.canceled).length;

  bool get powerProtectionEnabled => _powerProtectionEnabled;
  int get lowPowerThreshold => _lowPowerThreshold;
  bool get isPowerPaused => _isPowerPaused;
  bool get isManualPaused => _isManualPaused;
  bool get isPaused => _isPowerPaused || _isManualPaused;
  String get powerPauseReason => _powerPauseReason;

  set powerProtectionEnabled(bool value) {
    AppSettings.instance.setPowerProtectionEnabled(value);
    unawaited(checkPowerState());
    notifyListeners();
  }

  set lowPowerThreshold(int value) {
    AppSettings.instance.setPowerThreshold(value);
    unawaited(checkPowerState());
    notifyListeners();
  }

  void setManualPaused(bool paused) {
    if (_isManualPaused == paused) return;
    _isManualPaused = paused;
    if (paused) _markTransferInterrupted();
    notifyListeners();
    if (!isPaused) unawaited(_processQueue());
  }

  void toggleManualPause() => setManualPaused(!_isManualPaused);

  Future<void> checkPowerState() {
    final existing = _powerCheck;
    if (existing != null) return existing;
    final future = _checkPowerState();
    _powerCheck = future;
    return future.whenComplete(() {
      if (identical(_powerCheck, future)) _powerCheck = null;
    });
  }

  Future<void> _checkPowerState() async {
    if (!_powerProtectionEnabled) {
      if (_isPowerPaused) {
        _isPowerPaused = false;
        _powerPauseReason = '';
        notifyListeners();
        if (!_isManualPaused) unawaited(_processQueue());
      }
      return;
    }
    if (!driver.isConnected) return;

    try {
      final phonePower = await CameraNativeBridge.getDevicePowerInfo();
      final phoneLevel = (phonePower['level'] as num?)?.toInt() ?? 100;
      final isCharging = phonePower['isCharging'] as bool? ?? false;
      final isPowerSave = phonePower['isPowerSaveMode'] as bool? ?? false;
      final cameraLevel = driver.batteryLevel;
      final lang = L10n.current.localeName;
      String? pauseReason;
      if (isPowerSave) {
        pauseReason = EngineL10n.powerPausePowerSave(lang);
      } else if (!isCharging && phoneLevel <= _lowPowerThreshold) {
        pauseReason = EngineL10n.powerPausePhoneLow(
          lang,
          phoneLevel,
          _lowPowerThreshold,
        );
      } else if (cameraLevel > 0 && cameraLevel <= _lowPowerThreshold) {
        pauseReason = EngineL10n.powerPauseCameraLow(
          lang,
          cameraLevel,
          _lowPowerThreshold,
        );
      }

      if (pauseReason != null) {
        if (!_isPowerPaused || _powerPauseReason != pauseReason) {
          _isPowerPaused = true;
          _powerPauseReason = pauseReason;
          _markTransferInterrupted();
          notifyListeners();
        }
      } else if (_isPowerPaused) {
        final resumeThreshold = _lowPowerThreshold + 5;
        final phoneOk = isCharging || phoneLevel > resumeThreshold;
        final cameraOk = cameraLevel <= 0 || cameraLevel > resumeThreshold;
        if (!isPowerSave && phoneOk && cameraOk) {
          _isPowerPaused = false;
          _powerPauseReason = '';
          notifyListeners();
          if (!_isManualPaused) unawaited(_processQueue());
        }
      }
    } catch (_) {}
  }

  void enqueue(CameraFileItem file) {
    final task = _newTask(file);
    if (task == null) return;
    _tasks.add(task);
    notifyListeners();
    unawaited(checkPowerState());
    unawaited(_processQueue());
  }

  int enqueueAll(List<CameraFileItem> files) {
    var added = 0;
    for (final file in files) {
      final task = _newTask(file);
      if (task == null) continue;
      _tasks.add(task);
      added++;
    }
    if (added == 0) return 0;
    notifyListeners();
    unawaited(checkPowerState());
    unawaited(_processQueue());
    return added;
  }

  DownloadTask? _newTask(CameraFileItem file) {
    final id = DownloadQueueEntry.buildId(
      storageId: file.storageId,
      fileName: file.fileName,
      captureDate: file.captureDate,
      sizeBytes: file.size,
    );
    final existingIndex = _tasks.indexWhere((task) => task.id == id);
    DownloadTask? previous;
    if (existingIndex >= 0) {
      previous = _tasks[existingIndex];
      if (previous.isPending || previous.cancelRequested) return null;
      _tasks.removeAt(existingIndex);
      if (previous.status != DownloadTaskStatus.failed) previous = null;
    }
    return DownloadTask(
      fileItem: file,
      totalBytes: file.size,
      batchGroupId: _activeBatchId,
      partPath: previous?.partPath,
      downloadedBytes: previous?.downloadedBytes ?? 0,
      progress: previous?.progress ?? 0,
    );
  }

  void retryTask(DownloadTask task) {
    if (task.status != DownloadTaskStatus.failed &&
        task.status != DownloadTaskStatus.pausedWaitingReconnect) {
      return;
    }
    task.error = null;
    task.retryCount = 0;
    if (task.needsHandleRefresh ||
        task.status == DownloadTaskStatus.pausedWaitingReconnect) {
      task.status = DownloadTaskStatus.pausedWaitingReconnect;
      task.needsHandleRefresh = true;
      notifyListeners();
      unawaited(resumeAfterReconnect());
      return;
    }
    task.status = DownloadTaskStatus.queued;
    notifyListeners();
    unawaited(_processQueue());
  }

  void retryAllFailed() {
    var changed = false;
    for (final task in _tasks) {
      if (task.status != DownloadTaskStatus.failed) continue;
      task.error = null;
      task.retryCount = 0;
      if (task.needsHandleRefresh) {
        task.status = DownloadTaskStatus.pausedWaitingReconnect;
      } else {
        task.status = DownloadTaskStatus.queued;
      }
      changed = true;
    }
    if (!changed) return;
    notifyListeners();
    if (_tasks.any((task) => task.needsHandleRefresh)) {
      unawaited(resumeAfterReconnect());
    } else {
      unawaited(_processQueue());
    }
  }

  void cancelAll() {
    var changed = false;
    for (final task in _tasks) {
      if (task.isCancelable) {
        cancelTask(task);
        changed = true;
      }
    }
    if (!changed) return;
  }

  static Future<Directory> _defaultTempDirectoryProvider() async {
    Directory base;
    try {
      base =
          await getExternalStorageDirectory() ??
          await getApplicationDocumentsDirectory();
    } catch (_) {
      base = Directory.systemTemp;
    }
    final directory = Directory('${base.path}/zync_downloads');
    if (!await directory.exists()) await directory.create(recursive: true);
    return directory;
  }

  Future<File> _partialFileFor(DownloadTask task) async {
    final existing = task.partPath;
    if (existing != null && existing.isNotEmpty) return File(existing);
    final directory = await _tempDirectoryProvider();
    final safeName = task.fileItem.fileName
        .replaceAll(RegExp(r'[^A-Za-z0-9._-]'), '_')
        .replaceAll(RegExp(r'^\.+'), '');
    final digest = sha256
        .convert(utf8.encode(task.id))
        .toString()
        .substring(0, 16);
    return File(
      '${directory.path}/${safeName.isEmpty ? "media" : safeName}_$digest.part',
    );
  }

  Future<void> _downloadToFile(
    DownloadTask task,
    File target, {
    required void Function(int current, int total) onProgress,
    bool Function()? isCancelled,
  }) async {
    if (!driver.isConnected) {
      throw const CameraFailure(CameraFailureKind.disconnected);
    }
    if (await target.exists()) {
      final existing = await target.length();
      if (existing > task.totalBytes) {
        await target.delete();
      }
    }
    var received = await target.exists() ? await target.length() : 0;
    task.downloadedBytes = received;
    task.progress = task.totalBytes > 0
        ? (received / task.totalBytes).clamp(0.0, 1.0)
        : 0;
    final sink = await target.open(mode: FileMode.append);
    var lastFlush = received;
    final reads = CameraReads.of(driver);

    bool shouldStop() =>
        (isCancelled?.call() ?? false) ||
        _disposed ||
        !driver.isConnected ||
        isPaused ||
        task.status == DownloadTaskStatus.paused ||
        task.status == DownloadTaskStatus.pausedWaitingReconnect ||
        task.cancelRequested;

    void checkedProgress(int current, int total) {
      task.downloadedBytes = current;
      task.progress = task.totalBytes > 0
          ? (current / task.totalBytes).clamp(0.0, 1.0)
          : 0;
      onProgress(current, task.totalBytes);
    }

    try {
      while (received < task.totalBytes) {
        if (shouldStop()) {
          throw const CameraFailure(CameraFailureKind.transferInterrupted);
        }
        final requested = mathMin(
          _transferChunkBytes,
          task.totalBytes - received,
        );
        final offset = received;
        Uint8List chunk;
        try {
          chunk = await reads.run(
            'transfer:${task.id}:$offset:$requested',
            () => driver.downloadPartialObject(
              task.fileItem.handle,
              offset,
              requested,
            ),
            isActive: () => !shouldStop(),
          );
        } on CameraReadCancelled {
          throw const CameraFailure(CameraFailureKind.transferInterrupted);
        } on PtpException catch (error) {
          final fallback =
              offset == 0 &&
              (error.responseCode == PtpOpCodes.responseAccessDenied ||
                  error.responseCode ==
                      PtpOpCodes.responseOperationNotSupported ||
                  error.responseCode ==
                      PtpOpCodes.responseParameterNotSupported);
          if (!fallback) rethrow;
          final full = await _downloadFullFallback(
            reads,
            task,
            checkedProgress,
            shouldStop,
          );
          if (full.length != task.totalBytes) {
            throw CameraFailure(
              CameraFailureKind.incomplete,
              details: <String, Object?>{
                'actual': full.length,
                'total': task.totalBytes,
              },
            );
          }
          await sink.writeFrom(full);
          received = full.length;
          checkedProgress(received, task.totalBytes);
          break;
        }

        if (chunk.isEmpty) {
          if (offset == 0) {
            final full = await _downloadFullFallback(
              reads,
              task,
              checkedProgress,
              shouldStop,
            );
            if (full.isEmpty) {
              throw const CameraFailure(CameraFailureKind.emptyChunk);
            }
            if (full.length != task.totalBytes) {
              throw CameraFailure(
                CameraFailureKind.incomplete,
                details: <String, Object?>{
                  'actual': full.length,
                  'total': task.totalBytes,
                },
              );
            }
            await sink.writeFrom(full);
            received = full.length;
            checkedProgress(received, task.totalBytes);
            break;
          }
          throw CameraFailure(
            CameraFailureKind.emptyChunk,
            details: <String, Object?>{'offset': offset},
          );
        }
        if (chunk.length > requested) {
          throw CameraFailure(
            CameraFailureKind.incomplete,
            details: <String, Object?>{
              'actual': received + chunk.length,
              'total': task.totalBytes,
            },
          );
        }
        await sink.writeFrom(chunk);
        received += chunk.length;
        if (received - lastFlush >= 4 * 1024 * 1024) {
          await sink.flush();
          lastFlush = received;
        }
        checkedProgress(received, task.totalBytes);
        if (shouldStop()) {
          await sink.flush();
          throw const CameraFailure(CameraFailureKind.transferInterrupted);
        }
      }
      await sink.flush();
    } finally {
      await sink.close();
    }

    final actual = await target.length();
    if (shouldStop()) {
      throw const CameraFailure(CameraFailureKind.transferInterrupted);
    }
    if (actual != task.totalBytes) {
      if (actual > task.totalBytes) await target.delete();
      throw CameraFailure(
        CameraFailureKind.incomplete,
        details: <String, Object?>{'actual': actual, 'total': task.totalBytes},
      );
    }
  }

  Future<Uint8List> _downloadFullFallback(
    CameraReads reads,
    DownloadTask task,
    void Function(int current, int total) onProgress,
    bool Function() shouldStop,
  ) {
    return reads.run(
      'transfer-full:${task.id}',
      () => driver.downloadFullObject(
        task.fileItem.handle,
        task.totalBytes,
        onProgress: (current, _) => onProgress(current, task.totalBytes),
      ),
      isActive: () => !shouldStop(),
    );
  }

  Future<void> _checkStorage(DownloadTask task) async {
    final free = await _storageSpaceProvider();
    if (free <= 0) return; // Unknown capacity must not block older transports.
    final downloaded = await _fileLength(task.partPath) ?? 0;
    final remaining = (task.totalBytes - downloaded).clamp(0, task.totalBytes);
    // The full final copy and the unfinished part coexist until verification.
    final required = task.totalBytes + remaining + _storageReserveBytes;
    if (free < required) throw const _TransferStorageFailure();
  }

  Future<void> _processQueue() async {
    if (_isProcessing || !driver.isConnected || _disposed) return;
    _isProcessing = true;
    final autoRetry = AppSettings.instance.autoRetry;
    final maxRetries = AppSettings.instance.maxRetries.clamp(0, 20);

    try {
      while (!_disposed) {
        await checkPowerState();
        if (isPaused || !driver.isConnected) break;

        DownloadTask? task;
        for (final candidate in _tasks) {
          if (candidate.status == DownloadTaskStatus.queued &&
              !candidate.needsHandleRefresh) {
            task = candidate;
            break;
          }
        }
        if (task == null) break;

        await _runTask(task, autoRetry: autoRetry, maxRetries: maxRetries);
      }
    } finally {
      _isProcessing = false;
      if (!_disposed &&
          driver.isConnected &&
          !isPaused &&
          _tasks.any((task) => task.status == DownloadTaskStatus.queued)) {
        Future<void>.microtask(() => unawaited(_processQueue()));
      }
    }
  }

  Future<void> _runTask(
    DownloadTask task, {
    required bool autoRetry,
    required int maxRetries,
  }) async {
    if (task.totalBytes <= 0) {
      task.status = DownloadTaskStatus.failed;
      task.error = L10n.current.sourceIssue;
      _markTransferInterrupted();
      notifyListeners();
      return;
    }
    task.status = DownloadTaskStatus.downloading;
    task.cancelRequested = false;
    task.retryCount = 0;
    task.error = null;
    notifyListeners();
    _rate.record(transferredBytes, _clock());

    var success = false;
    while (!success) {
      File? partial;
      String? saved;
      var committed = false;
      try {
        if (_disposed) return;
        partial = await _partialFileFor(task);
        task.partPath = partial.path;
        await _checkStorage(task);
        _rate.record(transferredBytes, _clock());
        await _downloadToFile(
          task,
          partial,
          onProgress: (current, total) {
            _rate.record(transferredBytes, _clock());
            notifyListeners();
          },
        );

        logExportExifPresence(partial, task.fileItem.fileName);
        saved = await _saveMedia(
          partial.path,
          task.fileItem.fileName,
          subDir: AppSettings.instance.exportFolder,
        );
        if (saved == null || saved.isEmpty) {
          throw CameraFailure(
            CameraFailureKind.saveFailed,
            details: <String, Object?>{'fileName': task.fileItem.fileName},
          );
        }
        final savedLength = await _savedLengthProvider(saved);
        if (savedLength != task.totalBytes) {
          throw const _TransferVerificationFailure();
        }
        if (_isStopped(task)) {
          throw const CameraFailure(CameraFailureKind.transferInterrupted);
        }

        // From this point on the saved media and export history form one
        // commit. A late cancel/pause request waits for the commit to finish
        // instead of leaving a gallery entry whose file was deleted again.
        final source = task.fileItem;
        try {
          await ExportHistoryManager().recordSource(
            ExportHistoryManager.sourceKey(
              source.storageId,
              source.fileName,
              source.size,
              source.captureDate,
            ),
            saved,
          );
        } catch (error) {
          AppLogManager.instance.add('照片已保存，但来源索引写入失败：$error');
        }
        try {
          final capturedAt = await ExportHistoryManager.readFileDate(
            partial,
            isVideo: source.isVideo,
          );
          ExportHistoryManager().registerExported(
            source.fileName,
            partial,
            saved,
            capturedAt ?? ExportHistoryManager.parseCapturedAt(source.effectiveCaptureDate),
          );
        } catch (error) {
          AppLogManager.instance.add('照片已保存，但导出历史写入失败：$error');
        }
        committed = true;
        task.cancelRequested = false;
        await _deleteIfExists(partial);
        task.localPath = saved;
        task.downloadedBytes = task.totalBytes;
        task.progress = 1;
        task.error = null;
        _rate.record(transferredBytes, _clock());
        // A notification is only safe after the durable queue snapshot has
        // dropped this task. Otherwise a process killed right after the notice
        // can resurrect an item that was already exported to the gallery.
        await _persistCompletedTask(task);
        task.status = DownloadTaskStatus.completed;
        _completedSinceWork++;
        success = true;
        notifyListeners();
      } catch (error) {
        if (saved != null && !committed) {
          try {
            await _savedDelete(saved);
          } catch (_) {}
        }
        if (_isStopped(task)) {
          final canceled =
              task.cancelRequested ||
              task.status == DownloadTaskStatus.canceled;
          if (canceled) {
            task.cancelRequested = false;
            if (partial != null) await _deleteIfExists(partial);
            task.status = DownloadTaskStatus.canceled;
          } else if (task.status != DownloadTaskStatus.paused) {
            if (task.status == DownloadTaskStatus.pausedWaitingReconnect ||
                !driver.isConnected) {
              task.status = DownloadTaskStatus.pausedWaitingReconnect;
            } else {
              // Manual or low-power pause is global. Keep the task eligible
              // for the same global resume action.
              task.status = DownloadTaskStatus.queued;
            }
          }
          notifyListeners();
          return;
        }
        if (!driver.isConnected) {
          task.status = DownloadTaskStatus.pausedWaitingReconnect;
          task.needsHandleRefresh = true;
          task.error = L10n.current.errDisconnected;
          _markTransferInterrupted();
          notifyListeners();
          return;
        }
        if (!_isRetryable(error) ||
            !autoRetry ||
            task.retryCount >= maxRetries) {
          task.status = DownloadTaskStatus.failed;
          task.error = _describeFailure(error);
          _markTransferInterrupted();
          notifyListeners();
          return;
        }
        final delay = retryBackoff.isEmpty
            ? Duration.zero
            : retryBackoff[task.retryCount.clamp(0, retryBackoff.length - 1)];
        task.retryCount++;
        task.error = EngineL10n.transferRetryNotice(
          L10n.current.localeName,
          delay.inSeconds,
          task.retryCount,
        );
        notifyListeners();
        await _retryDelay(delay);
      }
    }
  }

  bool _isStopped(DownloadTask task) =>
      _disposed ||
      task.cancelRequested ||
      task.status == DownloadTaskStatus.paused ||
      task.status == DownloadTaskStatus.pausedWaitingReconnect ||
      isPaused ||
      !driver.isConnected;

  void _markTransferInterrupted() {
    if (_wasWorking && _keepAliveState != TransferKeepAliveState.none) {
      _interruptedSinceWork = true;
    }
  }

  bool _isRetryable(Object error) {
    if (error is _TransferStorageFailure ||
        error is _TransferVerificationFailure) {
      return false;
    }
    final kind = CameraErrorMapper.kindOf(error);
    return kind != CameraFailureKind.accessDenied &&
        kind != CameraFailureKind.unsupported &&
        kind != CameraFailureKind.saveFailed;
  }

  String _describeFailure(Object error) {
    if (error is _TransferStorageFailure) return L10n.current.lowSpace;
    if (error is _TransferVerificationFailure) {
      return L10n.current.saveIssue;
    }
    return CameraErrorMapper.describe(error, L10n.current);
  }

  Future<File?> downloadToTemp(
    CameraFileItem file, {
    void Function(double progress)? onProgress,
    String suffix = '',
    bool Function()? isCancelled,
  }) async {
    if (!driver.isConnected || file.size <= 0) return null;
    final task = DownloadTask(
      fileItem: file,
      totalBytes: file.size,
      status: DownloadTaskStatus.downloading,
    );
    final directory = await _tempDirectoryProvider();
    final safeName = file.fileName
        .replaceAll(RegExp(r'[^A-Za-z0-9._-]'), '_')
        .replaceAll(RegExp(r'^\.+'), '');
    final suffixSafe = suffix.replaceAll(RegExp(r'[^A-Za-z0-9._-]'), '_');
    final digest = sha256
        .convert(
          utf8.encode(
            '${file.storageId}|${file.fileName}|${file.captureDate}|${file.size}',
          ),
        )
        .toString()
        .substring(0, 16);
    final partial = File(
      '${directory.path}/${safeName.isEmpty ? "media" : safeName}$suffixSafe'
      '_$digest.part',
    );
    try {
      await _deleteIfExists(partial);
      await _downloadToFile(
        task,
        partial,
        isCancelled: isCancelled,
        onProgress: (current, total) {
          if (total > 0) onProgress?.call((current / total).clamp(0.0, 1.0));
        },
      );
      final finalPath = partial.path.endsWith('.part')
          ? partial.path.substring(0, partial.path.length - 5)
          : '${partial.path}.media';
      final finalFile = File(finalPath);
      await _deleteIfExists(finalFile);
      if (isCancelled?.call() ?? false) {
        await _deleteIfExists(partial);
        return null;
      }
      return await partial.rename(finalFile.path);
    } catch (_) {
      if (isCancelled != null) await _deleteIfExists(partial);
      return null;
    }
  }

  void clearCompleted() {
    _tasks.removeWhere((task) => task.status == DownloadTaskStatus.completed);
    notifyListeners();
  }

  static Future<void> _deleteIfExists(File file) async {
    try {
      if (await file.exists()) await file.delete();
    } catch (_) {}
  }

  @override
  void dispose() {
    _disposed = true;
    unawaited(_store?.flush());
    _store?.dispose();
    super.dispose();
  }
}

int mathMin(int a, int b) => a < b ? a : b;

class _TransferStorageFailure implements Exception {
  const _TransferStorageFailure();
}

class _TransferVerificationFailure implements Exception {
  const _TransferVerificationFailure();
}
