import 'dart:async';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:zync/engine/transfer/camera_reads.dart';

import 'download_integrity_test.dart' show FakeDriver;

Uint8List _bytes(int value) => Uint8List.fromList(<int>[value]);

void main() {
  late FakeDriver driver;
  late CameraReads reads;

  setUp(() {
    driver = FakeDriver(payload: Uint8List(0));
    reads = CameraReads.of(driver);
  });

  test('相同 key 的并请求只执行一次物理读取', () async {
    final gate = Completer<Uint8List>();
    var loads = 0;
    Future<Uint8List> load() {
      loads++;
      return gate.future;
    }

    final first = reads.run('same', load);
    final second = reads.run('same', load);
    expect(loads, 1);
    gate.complete(_bytes(7));
    expect(await first, _bytes(7));
    expect(await second, _bytes(7));
  });

  test('前台请求合并到同 key 后台任务并提升队列优先级', () async {
    final block = Completer<Uint8List>();
    reads.run('block', () => block.future);
    final order = <String>[];
    final promotedLoad = Completer<Uint8List>();
    final ordinaryBackground = Completer<Uint8List>();

    final background = reads.run('promoted', () {
      order.add('promoted');
      return promotedLoad.future;
    }, priority: CameraReadPriority.background);
    final promoted = reads.run('promoted', () {
      fail('同 key 不应再次调用 load');
    });
    final laterBackground = reads.run('later', () {
      order.add('later');
      return ordinaryBackground.future;
    }, priority: CameraReadPriority.background);

    block.complete(_bytes(1));
    await pumpEventQueue();
    expect(order, <String>['promoted']);
    promotedLoad.complete(_bytes(2));
    await background;
    await promoted;
    await pumpEventQueue();
    expect(order, <String>['promoted', 'later']);
    ordinaryBackground.complete(_bytes(3));
    expect(await laterBackground, _bytes(3));
  });

  test('排队中的失活请求会立即取消，不阻塞后面的前台请求', () async {
    final block = Completer<Uint8List>();
    reads.run('block', () => block.future);
    var backgroundActive = false;
    final canceled = reads.run(
      'background',
      () => Completer<Uint8List>().future,
      priority: CameraReadPriority.background,
      isActive: () => backgroundActive,
    );
    final canceledExpectation = expectLater(
      canceled,
      throwsA(isA<CameraReadCancelled>()),
    );
    final next = reads.run('next', () async => _bytes(9));

    block.complete(_bytes(1));
    await canceledExpectation;
    expect(await next, _bytes(9));
    expect(backgroundActive, isFalse);
  });

  test('已经开始读取但调用方失活时仍向该调用方返回取消', () async {
    final gate = Completer<Uint8List>();
    var active = true;
    final request = reads.run(
      'started',
      () => gate.future,
      isActive: () => active,
    );
    final expectation = expectLater(
      request,
      throwsA(isA<CameraReadCancelled>()),
    );
    active = false;
    gate.complete(_bytes(4));
    await expectation;
  });
}
