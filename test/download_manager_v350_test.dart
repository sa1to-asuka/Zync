import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:zync/core/settings/app_settings.dart';
import 'package:zync/core/utils/camera_error_mapper.dart';
import 'package:zync/engine/transfer/download_manager.dart';
import 'package:zync/engine/transfer/download_queue_store.dart';
import 'package:zync/engine/transfer/keep_alive_arbiter.dart';
import 'package:zync/protocol/camera_driver.dart';

import 'download_integrity_test.dart' show FakeDriver;

class _ManagedDriver extends FakeDriver {
  _ManagedDriver() : super(payload: Uint8List(0));

  final Map<int, Uint8List> payloads = <int, Uint8List>{};
  final List<Completer<Uint8List>> gates = <Completer<Uint8List>>[];
  final List<CameraFileItem> remoteItems = <CameraFileItem>[];
  final List<int> requestedHandles = <int>[];
  int calls = 0;
  bool failOnce = false;
  bool failListing = false;

  @override
  Future<List<int>> listObjectHandles([int? storageId]) async {
    if (failListing) {
      throw const CameraFailure(CameraFailureKind.deviceBusy);
    }
    return remoteItems.map((item) => item.handle).toList(growable: false);
  }

  @override
  Future<CameraFileItem?> getObjectInfo(int handle) async {
    for (final item in remoteItems) {
      if (item.handle == handle) return item;
    }
    return null;
  }

  @override
  Future<Uint8List> downloadPartialObject(
    int handle,
    int offset,
    int maxBytes,
  ) async {
    calls++;
    requestedHandles.add(handle);
    if (failOnce) {
      failOnce = false;
      throw const CameraFailure(CameraFailureKind.deviceBusy);
    }
    if (gates.isNotEmpty) return gates.removeAt(0).future;
    final data = payloads[handle] ?? payload;
    final end = (offset + maxBytes).clamp(0, data.length);
    return Uint8List.sublistView(data, offset, end);
  }
}

class _TestWorkspace {
  _TestWorkspace(this.root) : saved = Directory('${root.path}/saved');

  final Directory root;
  final Directory saved;
  final List<String> saveSources = <String>[];
  final List<String> deleted = <String>[];
  Completer<void>? saveGate;
  Completer<void>? saveStarted;

  Future<String?> save(
    String sourcePath,
    String fileName, {
    String? subDir,
  }) async {
    saveSources.add(sourcePath);
    final target = File('${saved.path}/${saveSources.length}_$fileName');
    await target.parent.create(recursive: true);
    await File(sourcePath).copy(target.path);
    saveStarted?.complete();
    final gate = saveGate;
    if (gate != null) await gate.future;
    return target.path;
  }

  Future<int?> length(String target) async {
    final file = File(target);
    return await file.exists() ? await file.length() : null;
  }

  Future<bool> delete(String target) async {
    deleted.add(target);
    final file = File(target);
    if (await file.exists()) await file.delete();
    return true;
  }
}

CameraFileItem _item(
  int handle,
  String name,
  int size, {
  String captureDate = '20261223T120000',
}) => CameraFileItem(
  handle: handle,
  storageId: 1,
  format: 0x3801,
  size: size,
  fileName: name,
  captureDate: captureDate,
);

Future<void> _until(bool Function() condition) async {
  final deadline = DateTime.now().add(const Duration(seconds: 3));
  while (!condition()) {
    if (DateTime.now().isAfter(deadline)) {
      fail('condition was not reached before timeout');
    }
    await Future<void>.delayed(const Duration(milliseconds: 2));
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory root;
  late _TestWorkspace workspace;
  late _ManagedDriver driver;

  setUp(() async {
    AppSettings.instance.resetForTest();
    KeepAliveArbiter.instance.resetForTest();
    root = await Directory.systemTemp.createTemp('zync_download_manager_');
    workspace = _TestWorkspace(root);
    driver = _ManagedDriver();
  });

  tearDown(() async {
    AppSettings.instance.resetForTest();
    KeepAliveArbiter.instance.resetForTest();
    try {
      await root.delete(recursive: true);
    } catch (_) {}
  });

  DownloadManager createManager({
    Future<int> Function()? storage,
    TransferRetryDelay? retryDelay,
    TransferCompletionNotifier? completionNotifier,
  }) => DownloadManager(
    driver: driver,
    tempDirectoryProvider: () async => root,
    storageSpaceProvider: storage ?? () async => 4 * 1024 * 1024 * 1024,
    saveMedia: workspace.save,
    savedLengthProvider: workspace.length,
    savedDelete: workspace.delete,
    retryDelay: retryDelay ?? (_) async {},
    completionNotifier:
        completionNotifier ?? ({required title, required message}) async {},
  );

  test('同名但大小不同的文件不会互相去重或覆盖断点', () async {
    driver.payloads[1] = Uint8List.fromList(List<int>.filled(1000, 1));
    driver.payloads[2] = Uint8List.fromList(List<int>.filled(2000, 2));
    final manager = createManager();
    final done = Completer<void>();
    manager.addListener(() {
      if (manager.completedCount == 2 && !done.isCompleted) done.complete();
    });

    manager.enqueueAll(<CameraFileItem>[
      _item(1, 'DSC_0001.JPG', 1000),
      _item(2, 'DSC_0001.JPG', 2000),
    ]);
    await done.future;
    await _until(() => manager.completedCount == 2);

    expect(manager.tasks, hasLength(2));
    expect(manager.tasks.map((task) => task.id).toSet(), hasLength(2));
    expect(workspace.saveSources, hasLength(2));
    expect(workspace.saveSources.toSet(), hasLength(2));
    expect(await workspace.length(manager.tasks[0].localPath!), 1000);
    expect(await workspace.length(manager.tasks[1].localPath!), 2000);
    manager.dispose();
  });

  test('保存长度校验失败时不标记完成，并清理错误的最终文件', () async {
    final payload = Uint8List.fromList(List<int>.filled(1200, 7));
    driver.payloads[1] = payload;
    final manager = DownloadManager(
      driver: driver,
      tempDirectoryProvider: () async => root,
      storageSpaceProvider: () async => 4 * 1024 * 1024 * 1024,
      saveMedia: workspace.save,
      savedLengthProvider: (_) async => 1199,
      savedDelete: workspace.delete,
    );
    manager.enqueue(_item(1, 'DSC_BAD.JPG', payload.length));
    await _until(
      () => manager.tasks.single.status == DownloadTaskStatus.failed,
    );

    expect(manager.completedCount, 0);
    expect(workspace.deleted, hasLength(1));
    expect(File(workspace.deleted.single).existsSync(), isFalse);
    expect(File(manager.tasks.single.partPath!).existsSync(), isTrue);
    manager.dispose();
  });

  test('存储空间不足直接提示失败，不进入自动重试', () async {
    driver.payloads[1] = Uint8List(1024);
    var retryAttempts = 0;
    final manager = createManager(
      storage: () async => 1024,
      retryDelay: (_) async => retryAttempts++,
    );
    manager.enqueue(_item(1, 'DSC_SPACE.JPG', 1024));
    await _until(
      () => manager.tasks.single.status == DownloadTaskStatus.failed,
    );

    expect(manager.tasks.single.error, isNotEmpty);
    expect(retryAttempts, 0);
    expect(driver.calls, 0);
    manager.dispose();
  });

  test('单项暂停后保留断点，继续后从相机读取剩余数据', () async {
    final payload = Uint8List.fromList(List<int>.filled(2048, 3));
    driver.payloads[1] = payload;
    final firstRead = Completer<Uint8List>();
    driver.gates.add(firstRead);
    final manager = createManager();
    manager.enqueue(_item(1, 'DSC_PAUSE.JPG', payload.length));
    await _until(() => driver.calls == 1);

    expect(manager.pauseTask(manager.tasks.single), isTrue);
    firstRead.complete(Uint8List.fromList(payload.sublist(0, 1024)));
    await _until(
      () => manager.tasks.single.status == DownloadTaskStatus.paused,
    );
    expect(manager.resumeTask(manager.tasks.single), isTrue);
    await _until(() => manager.completedCount == 1);

    expect(manager.tasks.single.downloadedBytes, payload.length);
    expect(File(manager.tasks.single.partPath!).existsSync(), isFalse);
    manager.dispose();
  });

  test('单项暂停期间断线后，恢复前必须重映射新的 PTP handle', () async {
    final payload = Uint8List.fromList(List<int>.filled(2048, 7));
    driver.payloads[1] = payload;
    driver.payloads[77] = payload;
    final firstRead = Completer<Uint8List>();
    driver.gates.add(firstRead);
    final manager = createManager();
    manager.enqueue(_item(1, 'DSC_PAUSED_RECONNECT.JPG', payload.length));
    await _until(() => driver.calls == 1);

    expect(manager.pauseTask(manager.tasks.single), isTrue);
    firstRead.complete(Uint8List.sublistView(payload, 0, 1024));
    await _until(
      () => manager.tasks.single.status == DownloadTaskStatus.paused,
    );
    expect(manager.tasks.single.needsHandleRefresh, isFalse);

    driver.remoteItems.add(
      _item(77, 'DSC_PAUSED_RECONNECT.JPG', payload.length),
    );
    driver.state = CameraConnectionState.disconnected;
    manager.pauseForReconnect();

    expect(manager.tasks.single.status, DownloadTaskStatus.paused);
    expect(manager.tasks.single.needsHandleRefresh, isTrue);

    driver.state = CameraConnectionState.connected;
    expect(manager.resumeTask(manager.tasks.single), isTrue);
    await _until(() => manager.completedCount == 1);

    expect(driver.requestedHandles.first, 1);
    expect(driver.requestedHandles.last, 77);
    manager.dispose();
  });

  test('保存在进行中取消任务时删除最终文件与临时文件', () async {
    final payload = Uint8List.fromList(List<int>.filled(1024, 5));
    driver.payloads[1] = payload;
    workspace.saveStarted = Completer<void>();
    workspace.saveGate = Completer<void>();
    final manager = createManager();
    manager.enqueue(_item(1, 'DSC_CANCEL.JPG', payload.length));
    await workspace.saveStarted!.future;

    final task = manager.tasks.single;
    expect(manager.cancelTask(task), isTrue);
    workspace.saveGate!.complete();
    await _until(() => task.status == DownloadTaskStatus.canceled);

    expect(manager.completedCount, 0);
    expect(workspace.deleted, hasLength(1));
    expect(File(workspace.deleted.single).existsSync(), isFalse);
    expect(File(task.partPath!).existsSync(), isFalse);
    manager.dispose();
  });

  test('等待队列支持优先下载与拖动手动排序', () {
    driver.state = CameraConnectionState.disconnected;
    final manager = createManager();
    manager.enqueueAll(<CameraFileItem>[
      _item(1, 'DSC_1.JPG', 100),
      _item(2, 'DSC_2.JPG', 100),
      _item(3, 'DSC_3.JPG', 100),
    ]);

    expect(manager.prioritizeTask(manager.tasks[2]), isTrue);
    expect(manager.tasks.map((task) => task.fileItem.handle), <int>[3, 1, 2]);
    expect(manager.reorderWaiting(2, 0), isTrue);
    expect(manager.tasks.map((task) => task.fileItem.handle), <int>[2, 3, 1]);
    manager.dispose();
  });

  test('取消的任务不再计入整体字节进度和剩余数量', () {
    driver.state = CameraConnectionState.disconnected;
    final manager = createManager();
    manager.enqueueAll(<CameraFileItem>[
      _item(1, 'DSC_KEEP.JPG', 1000),
      _item(2, 'DSC_CANCEL.JPG', 4000),
    ]);

    expect(manager.totalCount, 2);
    expect(manager.totalTransferBytes, 5000);
    expect(manager.cancelTask(manager.tasks.last), isTrue);

    expect(manager.totalCount, 1);
    expect(manager.totalTransferBytes, 1000);
    expect(manager.transferredBytes, 0);
    expect(manager.progress, 0);
    expect(manager.bytesPerSecond, 0);
    expect(manager.remainingTime, isNull);
    manager.dispose();
  });

  test('后台重试最终成功，且完成通知只提醒一次', () async {
    final payload = Uint8List.fromList(List<int>.filled(512, 9));
    driver.payloads[1] = payload;
    driver.failOnce = true;
    var notifications = 0;
    final manager = createManager(
      completionNotifier: ({required title, required message}) async {
        notifications++;
      },
    );
    manager.enqueue(_item(1, 'DSC_RETRY.JPG', payload.length));
    await _until(() => manager.completedCount == 1);
    await _until(() => notifications == 1);

    manager.clearCompleted();
    await pumpEventQueue();
    expect(notifications, 1);
    expect(driver.calls, 2);
    manager.dispose();
  });

  test('completion is durable before listeners observe it', () async {
    final payload = Uint8List.fromList(List<int>.filled(512, 3));
    driver.payloads[1] = payload;
    final store = DownloadQueueStore(
      directory: root,
      debounce: const Duration(hours: 1),
    );
    final manager = createManager();
    await manager.attachStore(store);

    manager.enqueue(_item(1, 'DSC_DURABLE.JPG', payload.length));
    await _until(() => manager.completedCount == 1);

    expect(await store.file.exists(), isTrue);
    expect(await DownloadQueueStore(directory: root).load(), isEmpty);

    final restarted = createManager();
    await restarted.attachStore(DownloadQueueStore(directory: root));
    expect(restarted.tasks, isEmpty);

    restarted.dispose();
    manager.dispose();
  });

  test(
    'canceling a later task does not repeat an earlier completion notice',
    () async {
      final firstPayload = Uint8List.fromList(List<int>.filled(256, 1));
      final secondPayload = Uint8List.fromList(List<int>.filled(256, 2));
      driver.payloads[1] = firstPayload;
      driver.payloads[2] = secondPayload;
      var notifications = 0;
      final manager = createManager(
        completionNotifier: ({required title, required message}) async {
          notifications++;
        },
      );

      manager.enqueue(_item(1, 'DSC_FIRST.JPG', firstPayload.length));
      await _until(() => manager.completedCount == 1 && notifications == 1);
      manager.clearCompleted();

      final read = Completer<Uint8List>();
      driver.gates.add(read);
      manager.enqueue(_item(2, 'DSC_LATER.JPG', secondPayload.length));
      await _until(() => driver.calls == 2);
      expect(manager.cancelTask(manager.tasks.single), isTrue);
      read.complete(secondPayload);
      await _until(
        () => manager.tasks.single.status == DownloadTaskStatus.canceled,
      );
      await pumpEventQueue();

      expect(notifications, 1);
      manager.dispose();
    },
  );

  test(
    'a later terminal failure suppresses the all-complete notification',
    () async {
      final firstPayload = Uint8List.fromList(List<int>.filled(256, 1));
      driver.payloads[1] = firstPayload;
      var notifications = 0;
      final manager = createManager(
        completionNotifier: ({required title, required message}) async {
          notifications++;
        },
      );

      manager.enqueueAll(<CameraFileItem>[
        _item(1, 'DSC_FIRST.JPG', firstPayload.length),
        _item(2, 'DSC_MISSING.JPG', 0),
      ]);
      await _until(
        () => manager.completedCount == 1 && manager.failedCount == 1,
      );
      await pumpEventQueue();

      expect(notifications, 0);
      manager.dispose();
    },
  );

  test(
    'a canceled waiting task suppresses the all-complete notification',
    () async {
      final payload = Uint8List.fromList(List<int>.filled(256, 4));
      driver.payloads[1] = payload;
      driver.payloads[2] = payload;
      driver.state = CameraConnectionState.disconnected;
      var notifications = 0;
      final manager = createManager(
        completionNotifier: ({required title, required message}) async {
          notifications++;
        },
      );

      manager.enqueueAll(<CameraFileItem>[
        _item(1, 'DSC_KEEP.JPG', payload.length),
        _item(2, 'DSC_CANCEL.JPG', payload.length),
      ]);
      manager.cancelTask(manager.tasks.last);
      driver.state = CameraConnectionState.connected;
      manager.resumeAfterReconnect();
      await _until(() => manager.completedCount == 1);
      await pumpEventQueue();

      expect(notifications, 0);
      manager.dispose();
    },
  );

  test('重启后的任务先重映射句柄，绝不沿用过期的 PTP handle', () async {
    final expected = Uint8List.fromList(List<int>.filled(512, 0x5a));
    final stale = Uint8List.fromList(List<int>.filled(512, 0x11));
    driver.requestedHandles.clear();
    driver.payloads[77] = expected;
    driver.payloads[1] = stale;
    final remote = _item(77, 'DSC_REFRESH.JPG', expected.length);
    driver.remoteItems.add(remote);

    final store = DownloadQueueStore(
      directory: root,
      debounce: const Duration(hours: 1),
    );
    await store.save(<DownloadQueueEntry>[
      DownloadQueueEntry(
        id: DownloadQueueEntry.buildId(
          storageId: 1,
          fileName: remote.fileName,
          captureDate: remote.captureDate,
          sizeBytes: remote.size,
        ),
        storageId: 1,
        handle: 1,
        fileName: remote.fileName,
        captureDate: remote.captureDate,
        sizeBytes: remote.size,
        isRaw: false,
        isVideo: false,
        tempPartPath: '',
        targetPath: '',
        bytesTransferred: 0,
        status: DownloadQueueStatus.downloading,
      ),
    ]);

    final manager = createManager();
    await manager.attachStore(store);
    await _until(() => manager.completedCount == 1);

    expect(driver.requestedHandles, isNotEmpty);
    expect(driver.requestedHandles, everyElement(77));
    final saved = await File(manager.tasks.single.localPath!).readAsBytes();
    expect(saved, expected);
    manager.dispose();
  });

  test('重连扫描暂时失败时保留任务并允许手动重试', () async {
    final payload = Uint8List.fromList(List<int>.filled(256, 0x33));
    driver.payloads[88] = payload;
    final remote = _item(88, 'DSC_SCAN_RETRY.JPG', payload.length);
    driver.remoteItems.add(remote);
    driver.failListing = true;

    final store = DownloadQueueStore(
      directory: root,
      debounce: const Duration(hours: 1),
    );
    await store.save(<DownloadQueueEntry>[
      DownloadQueueEntry(
        id: DownloadQueueEntry.buildId(
          storageId: 1,
          fileName: remote.fileName,
          captureDate: remote.captureDate,
          sizeBytes: remote.size,
        ),
        storageId: 1,
        handle: 8,
        fileName: remote.fileName,
        captureDate: remote.captureDate,
        sizeBytes: remote.size,
        isRaw: false,
        isVideo: false,
        tempPartPath: '',
        targetPath: '',
        bytesTransferred: 0,
        status: DownloadQueueStatus.queued,
      ),
    ]);

    final manager = createManager();
    await manager.attachStore(store);
    await _until(
      () =>
          manager.tasks.single.status ==
          DownloadTaskStatus.pausedWaitingReconnect,
    );
    expect(manager.tasks.single.needsHandleRefresh, isTrue);
    expect(driver.requestedHandles, isEmpty);

    driver.failListing = false;
    manager.retryTask(manager.tasks.single);
    await _until(() => manager.completedCount == 1);
    expect(driver.requestedHandles, everyElement(88));
    manager.dispose();
  });
}
