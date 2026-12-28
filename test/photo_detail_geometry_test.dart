import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zync/ui/screens/gallery/photo_detail_controller.dart';
import 'package:zync/ui/screens/gallery_screen.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const nativeChannel = MethodChannel('com.zync.app/native_camera');

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(nativeChannel, null);
  });

  test('原片 100% 按屏幕物理像素计算，而不是逻辑像素', () {
    final zoom = photoPixelZoom(
      const Size(6000, 4000),
      const Size(400, 800),
      3,
    );
    expect(zoom, closeTo(5, 0.0001));

    final vertical = photoPixelZoom(
      const Size(4000, 6000),
      const Size(400, 800),
      2,
    );
    expect(vertical, closeTo(5, 0.0001));

    final small = photoPixelZoom(const Size(400, 600), const Size(400, 800), 3);
    expect(small, closeTo(1 / 3, 0.0001));
  });

  test('可见区域按固定网格复用分块，拖动不会反复解码同一区域', () async {
    final root = await Directory.systemTemp.createTemp('zync_detail_tiles_');
    addTearDown(() async {
      try {
        if (await root.exists()) await root.delete(recursive: true);
      } on FileSystemException {
        // The controller also removes its workspace when disposed.
      }
    });
    final decodedRects = <List<Object?>>[];
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(nativeChannel, (call) async {
          switch (call.method) {
            case 'photoSize':
              return <int>[1000, 1000];
            case 'photoMemory':
              return 128;
            case 'photoRegion':
              decodedRects.add(
                (call.arguments['rect'] as List<Object?>).toList(),
              );
              return Uint8List.fromList(<int>[1, 2, 3]);
          }
          return null;
        });
    final controller = PhotoDetailController(
      identity: 'photo',
      loadBytes: (onProgress, isActive) async => Uint8List.fromList(<int>[1]),
      tempDirectoryProvider: () async => root,
    );
    addTearDown(controller.dispose);

    expect(await controller.inspect(), isTrue);
    controller.ensureVisible(const Rect.fromLTWH(5, 5, 10, 10), 1);
    await _until(() => controller.tiles.length == 1);
    controller.ensureVisible(const Rect.fromLTWH(25, 25, 10, 10), 1);
    await pumpEventQueue();
    expect(decodedRects, hasLength(1));

    controller.ensureVisible(const Rect.fromLTWH(520, 20, 10, 10), 1);
    await _until(() => controller.tiles.any((tile) => tile.rect.left == 512));
    controller.ensureVisible(const Rect.fromLTWH(525, 25, 10, 10), 1);
    await pumpEventQueue();

    expect(decodedRects, hasLength(2));
    expect(controller.tiles.map((tile) => tile.rect), <Rect>[
      const Rect.fromLTWH(512, 0, 488, 512),
    ]);
  });

  test('放大时保持原始采样，缩小时才按物理像素下采样', () async {
    final root = await Directory.systemTemp.createTemp('zync_detail_sample_');
    addTearDown(() async {
      try {
        if (await root.exists()) await root.delete(recursive: true);
      } on FileSystemException {
        // The controller also removes its workspace when disposed.
      }
    });
    final samples = <int>[];
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(nativeChannel, (call) async {
          switch (call.method) {
            case 'photoSize':
              return <int>[4000, 3000];
            case 'photoMemory':
              return 128;
            case 'photoRegion':
              samples.add(call.arguments['sample'] as int);
              return Uint8List.fromList(<int>[1, 2, 3]);
          }
          return null;
        });

    Future<int> sampleFor(double physicalPixelsPerSourcePixel) async {
      final controller = PhotoDetailController(
        identity: 'sample-${samples.length}',
        loadBytes: (onProgress, isActive) async => Uint8List.fromList(<int>[1]),
        tempDirectoryProvider: () async => root,
      );
      expect(await controller.inspect(), isTrue);
      final before = samples.length;
      controller.ensureVisible(
        const Rect.fromLTWH(200, 200, 20, 20),
        physicalPixelsPerSourcePixel,
      );
      await _until(() => samples.length > before);
      final sample = samples.last;
      controller.dispose();
      return sample;
    }

    expect(await sampleFor(3), 1);
    expect(await sampleFor(0.2), 8);
  });

  test('高清分块整批替换，平移和缩放切换时保留上一批画面', () async {
    final root = await Directory.systemTemp.createTemp('zync_detail_batch_');
    addTearDown(() async {
      try {
        await root.delete(recursive: true);
      } on FileSystemException {
        // The controller also removes its workspace when disposed.
      }
    });
    final loads = <Completer<Uint8List>>[];
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(nativeChannel, (call) async {
          switch (call.method) {
            case 'photoSize':
              return <int>[2048, 1024];
            case 'photoMemory':
              return 128;
            case 'photoRegion':
              final load = Completer<Uint8List>();
              loads.add(load);
              return load.future;
          }
          return null;
        });
    final controller = PhotoDetailController(
      identity: 'photo',
      loadBytes: (onProgress, isActive) async => Uint8List.fromList([1]),
      tempDirectoryProvider: () async => root,
    );
    addTearDown(controller.dispose);

    expect(await controller.inspect(), isTrue);
    final bytes = Uint8List.fromList([1]);
    const firstViewport = Rect.fromLTWH(400, 20, 300, 80);
    controller.ensureVisible(firstViewport, 1.2);
    await _until(() => loads.length == 1);
    loads[0].complete(bytes);
    await _until(() => loads.length == 2);
    expect(controller.tiles, isEmpty);
    loads[1].complete(bytes);
    await _until(() => controller.tiles.length == 2);
    final firstBatch = controller.tiles;

    const pannedViewport = Rect.fromLTWH(700, 20, 400, 80);
    controller.ensureVisible(pannedViewport, 1.2);
    await _until(() => loads.length == 3);
    expect(controller.tiles, orderedEquals(firstBatch));
    loads[2].complete(bytes);
    await _until(() => controller.tiles.any((tile) => tile.rect.left == 1024));
    final pannedBatch = controller.tiles;

    controller.ensureVisible(pannedViewport, 0.97);
    await pumpEventQueue();
    expect(loads, hasLength(3), reason: '采样阈值附近的小幅手势不应重新解码');
    controller.ensureVisible(pannedViewport, 0.75);
    await _until(() => loads.length == 4);
    loads[3].complete(bytes);
    await _until(() => loads.length == 5);
    expect(controller.tiles, orderedEquals(pannedBatch));
    loads[4].complete(bytes);
    await _until(() => controller.tiles.every((tile) => tile.sample == 2));
    expect(controller.tiles, hasLength(2));
  });

  test('原图下载失败时结束加载状态，允许界面显示重试', () async {
    final root = await Directory.systemTemp.createTemp('zync_detail_fail_');
    addTearDown(() async {
      try {
        if (await root.exists()) await root.delete(recursive: true);
      } on FileSystemException {
        // The controller also removes its workspace when disposed.
      }
    });
    final controller = PhotoDetailController(
      identity: 'photo',
      loadBytes: (onProgress, isActive) async => null,
      tempDirectoryProvider: () async => root,
    );
    addTearDown(controller.dispose);

    expect(await controller.inspect(), isFalse);
    expect(controller.status, PhotoDetailStatus.failed);
    expect(controller.loading, isFalse);
  });

  test('快速切换细节请求时串行执行并丢弃过期任务', () async {
    final root = await Directory.systemTemp.createTemp('zync_detail_test_');
    addTearDown(() async {
      try {
        await root.delete(recursive: true);
      } catch (_) {}
    });
    final loads = <Completer<Uint8List>>[];
    final controller = PhotoDetailController(
      identity: 'photo',
      loadBytes: (onProgress, isActive) {
        final load = Completer<Uint8List>();
        loads.add(load);
        return load.future;
      },
      tempDirectoryProvider: () async => root,
    );
    addTearDown(controller.dispose);

    final first = controller.inspect();
    await _until(() => loads.length == 1);
    controller.cancel();
    expect(controller.status, PhotoDetailStatus.idle);

    final second = controller.inspect();
    await pumpEventQueue();
    expect(loads, hasLength(1), reason: '旧任务未结束前不应并发启动新任务');

    loads.first.complete(Uint8List(0));
    await first;
    await _until(() => loads.length == 2);
    controller.cancel();
    loads.last.complete(Uint8List(0));
    await second;

    expect(controller.status, PhotoDetailStatus.idle);
    expect(controller.tiles, isEmpty);
  });
}

Future<void> _until(bool Function() condition) async {
  final deadline = DateTime.now().add(const Duration(seconds: 2));
  while (!condition()) {
    if (DateTime.now().isAfter(deadline)) {
      fail('condition was not reached before timeout');
    }
    await Future<void>.delayed(Duration.zero);
  }
}
