import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:video_player/video_player.dart';
// ignore: depend_on_referenced_packages
import 'package:video_player_platform_interface/video_player_platform_interface.dart';
import 'package:zync/engine/capture/camera_sequence_store.dart';
import 'package:zync/engine/transfer/export_history_manager.dart';
import 'package:zync/protocol/camera_driver.dart';
import 'package:zync/ui/root_scaffold.dart';
import 'package:zync/ui/screens/connect_screen.dart';
import 'package:zync/ui/screens/gallery_screen.dart';
import 'package:zync/ui/screens/gallery/sequence_workspace.dart';

import 'helpers/pump_app.dart';

class _TestVideoPlatform extends VideoPlayerPlatform {
  _TestVideoPlatform(this.durations);

  final List<Duration> durations;
  final sources = <DataSource>[];
  final disposed = <int>[];
  final played = <int>[];

  @override
  Future<void> init() async {}

  @override
  Future<int?> createWithOptions(VideoCreationOptions options) async {
    sources.add(options.dataSource);
    return sources.length - 1;
  }

  @override
  Stream<VideoEvent> videoEventsFor(int playerId) => Stream.value(
    VideoEvent(
      eventType: VideoEventType.initialized,
      duration: durations[playerId],
      size: const Size(1920, 1080),
    ),
  );

  @override
  Future<void> dispose(int playerId) async => disposed.add(playerId);

  @override
  Future<void> play(int playerId) async => played.add(playerId);

  @override
  Future<void> pause(int playerId) async {}

  @override
  Future<void> setLooping(int playerId, bool looping) async {}

  @override
  Future<void> setVolume(int playerId, double volume) async {}

  @override
  Future<void> setPlaybackSpeed(int playerId, double speed) async {}

  @override
  Future<Duration> getPosition(int playerId) async =>
      const Duration(seconds: 1);

  @override
  Widget buildViewWithOptions(VideoViewOptions options) => const SizedBox();
}

Future<void> _until(WidgetTester tester, Finder finder) async {
  for (var i = 0; i < 60 && finder.evaluate().isEmpty; i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 15)),
    );
    await tester.pump(const Duration(milliseconds: 20));
  }
  expect(finder, findsOneWidget);
}

void main() {
  const native = MethodChannel('com.zync.app/native_camera');
  const paths = MethodChannel('plugins.flutter.io/path_provider');
  final messenger =
      TestWidgetsFlutterBinding.ensureInitialized().defaultBinaryMessenger;
  final jpeg = img.encodeJpg(
    img.Image(width: 24, height: 16)..clear(img.ColorRgb8(70, 120, 180)),
  );
  late Directory directory;
  late List<Map<String, Object>> rows;
  late Map<String, String> files;

  void addMedia(String name, String uri, {int? size, int seconds = 0}) {
    final file = File('${directory.path}/fixtures/$name')
      ..writeAsBytesSync(jpeg);
    files[uri] = file.path;
    final modified = DateTime(
      2027,
      1,
      2,
      12,
      0,
      seconds,
    ).millisecondsSinceEpoch;
    rows.add({
      'name': name,
      'uri': uri,
      'size': size ?? jpeg.length,
      'taken': modified,
      'modified': modified,
    });
  }

  setUp(() async {
    directory = Directory.systemTemp.createTempSync('zync_export_regression_');
    Directory(directory.path + '/fixtures').createSync();
    rows = [];
    files = {};
    messenger.setMockMethodCallHandler(paths, (_) async => directory.path);
    messenger.setMockMethodCallHandler(native, (call) async {
      return switch (call.method) {
        'listSavedMedia' => rows,
        'materializeMedia' => files[call.arguments['uri']],
        'savedThumbnail' => jpeg,
        _ => null,
      };
    });
    await TestWidgetsFlutterBinding.instance.runAsync(
      () => CameraSequenceStore.instance.exportedCandidates(),
    );
  });

  tearDown(() {
    messenger.setMockMethodCallHandler(paths, null);
    messenger.setMockMethodCallHandler(native, null);
    try {
      directory.deleteSync(recursive: true);
    } on FileSystemException {
      // Windows can still have a thumbnail decode handle at teardown.
    }
  });

  testWidgets('video draft and final export share staged originals', (
    tester,
  ) async {
    const video = MethodChannel('com.zync.app/video_editor');
    final originalPlatform = VideoPlayerPlatform.instance;
    VideoPlayerPlatform.instance = _TestVideoPlatform([
      const Duration(seconds: 1),
    ]);
    addTearDown(() {
      VideoPlayerPlatform.instance = originalPlatform;
      messenger.setMockMethodCallHandler(video, null);
    });
    final encodes = <Map<Object?, Object?>>[];
    var localReads = 0;
    var saves = 0;
    final source = File('${directory.path}/fixtures/FRAME.JPG')
      ..writeAsBytesSync(jpeg);
    messenger.setMockMethodCallHandler(video, (call) async {
      if (call.method == 'supportsPhotoSequence') return true;
      if (call.method == 'exportPhotoSequence') {
        final args = Map<Object?, Object?>.from(call.arguments as Map);
        encodes.add(args);
        expect(
          (args['paths'] as List).every(
            (path) => File(path as String).existsSync(),
          ),
          isTrue,
        );
        File(args['outputPath'] as String).writeAsBytesSync([1, 2, 3]);
      }
      return null;
    });
    messenger.setMockMethodCallHandler(native, (call) async {
      if (call.method == 'saveMediaToGallery') {
        saves++;
        return 'content://media/external/video/media/123';
      }
      return null;
    });
    final history = ExportHistoryManager();
    await pumpZyncApp(
      tester,
      SequenceWorkspace(
        kind: CameraSequenceKind.burst,
        frames: [
          for (var index = 0; index < 2; index++)
            SequenceSource(
              display: CameraFileItem(
                handle: index,
                storageId: 1,
                format: 0x3801,
                fileName: 'DSC_$index.JPG',
                size: jpeg.length,
                captureDate: '20270101T120000',
              ),
              localFile: (_) async {
                localReads++;
                return source;
              },
              thumbnail: () async => jpeg,
            ),
        ],
        historyManager: history,
        openFrame: (_) {},
      ),
      surfaceSize: const Size(440, 1140),
    );
    await tester.tap(find.text('生成预览'));
    await _until(tester, find.byType(VideoPlayer));
    expect(encodes.single['height'], 360);
    expect(encodes.single['width'], 640);
    expect(saves, 0);

    final export = find.widgetWithText(FilledButton, '导出');
    await tester.ensureVisible(export);
    await tester.tap(export);
    await _until(tester, find.text('已导出到相册'));
    expect(encodes.last['height'], 1080);
    expect(encodes.last['width'], 1920);
    expect(
      (encodes.first['paths'] as List).cast<String>().every(
        (path) => path.endsWith('.png'),
      ),
      isTrue,
    );
    expect(
      (encodes.last['paths'] as List).cast<String>().every(
        (path) => path.endsWith('.jpg'),
      ),
      isTrue,
    );
    for (final field in ['fps', 'framesPerPhoto', 'crop']) {
      expect(encodes.last[field], encodes.first[field]);
    }
    expect(localReads, 2);
    expect(saves, 1);
    expect(
      history.items.any(
        (item) =>
            item.mediaUri == 'content://media/external/video/media/123' &&
            item.isVideo,
      ),
      isTrue,
    );
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('workbench opens photos and plays videos by URI', (tester) async {
    const videoUri = 'content://media/external/video/media/91001';
    addMedia('RECENT.JPG', 'content://media/external/images/media/91002');
    addMedia('RECENT.MP4', videoUri);
    addMedia(
      '.trashed-1800000-RECENT.MP4',
      'content://media/external/video/media/91003',
    );
    addMedia(
      'EMPTY.MP4',
      'content://media/external/video/media/91004',
      size: 0,
    );
    final original = VideoPlayerPlatform.instance;
    final player = _TestVideoPlatform([const Duration(seconds: 9)]);
    VideoPlayerPlatform.instance = player;
    addTearDown(() => VideoPlayerPlatform.instance = original);

    await tester.runAsync(() => ExportHistoryManager().refresh());
    expect(
      ExportHistoryManager().items.map((item) => item.fileName),
      unorderedEquals(['RECENT.JPG', 'RECENT.MP4']),
    );

    await pumpZyncApp(
      tester,
      const RootScaffold(),
      locale: const Locale('en'),
      surfaceSize: const Size(1100, 820),
    );
    Finder thumbnail(String name) => find.descendant(
      of: find.byType(ConnectScreen),
      matching: find.byWidgetPredicate(
        (widget) =>
            widget is ExportedMediaImage && widget.item.fileName == name,
      ),
    );
    await _until(tester, thumbnail('RECENT.JPG'));
    await tester.ensureVisible(thumbnail('RECENT.JPG'));
    await tester.tap(thumbnail('RECENT.JPG').hitTestable());
    await tester.pumpAndSettle();
    final photo = find.byType(FullScreenLocalImageViewer);
    expect(photo, findsOneWidget);
    expect(
      tester.widget<FullScreenLocalImageViewer>(photo).items.single.fileName,
      'RECENT.JPG',
    );
    tester.state<NavigatorState>(find.byType(Navigator)).pop();
    await tester.pumpAndSettle();

    await tester.tap(thumbnail('RECENT.MP4').hitTestable());
    await tester.pumpAndSettle();
    expect(find.byType(FullScreenExportedVideoViewer), findsOneWidget);
    expect(find.byType(VideoPlayer), findsOneWidget);
    expect(find.text('00:09'), findsOneWidget);
    expect(player.sources.single.sourceType, DataSourceType.contentUri);
    expect(player.sources.single.uri, videoUri);
    expect(player.played, [0]);
    await tester.pumpWidget(const SizedBox());
    await tester.pump();
  });

  testWidgets('zero-duration playback falls back and can retry', (
    tester,
  ) async {
    const uri = 'content://media/external/video/media/92001';
    addMedia('RETRY.MP4', uri);
    final original = VideoPlayerPlatform.instance;
    final player = _TestVideoPlatform([
      Duration.zero,
      Duration.zero,
      const Duration(seconds: 8),
    ]);
    VideoPlayerPlatform.instance = player;
    addTearDown(() => VideoPlayerPlatform.instance = original);
    await tester.runAsync(() => ExportHistoryManager().refresh());
    final item = ExportHistoryManager().items.single;

    await pumpZyncApp(
      tester,
      FullScreenExportedVideoViewer(item: item),
      locale: const Locale('en'),
    );
    await _until(tester, find.text('Retry'));
    expect(find.byType(VideoPlayer), findsNothing);
    expect(find.byType(Slider), findsNothing);
    expect(player.sources.map((source) => source.sourceType), [
      DataSourceType.contentUri,
      DataSourceType.file,
    ]);
    expect(player.disposed, [0, 1]);

    await tester.tap(find.text('Retry'));
    await tester.pumpAndSettle();
    expect(find.text('00:08'), findsOneWidget);
    expect(player.played, [2]);
    await tester.pumpWidget(const SizedBox());
    await tester.pump();
  });

  testWidgets('expanded drawer opens all three frames and composition', (
    tester,
  ) async {
    final frames = [
      for (var i = 1; i <= 3; i++)
        CameraFileItem(
          handle: i,
          storageId: 1,
          format: 0x3801,
          fileName: 'BURST_000$i.JPG',
          size: jpeg.length,
          captureDate: '20270102T12000$i',
        ),
    ];
    await tester.runAsync(() async {
      for (final frame in frames) {
        final uri = 'content://media/external/images/media/9300${frame.handle}';
        addMedia(frame.fileName, uri, seconds: frame.handle);
        await ExportHistoryManager().recordSource(
          ExportHistoryManager.sourceKey(
            frame.storageId,
            frame.fileName,
            frame.size,
            frame.captureDate,
          ),
          uri,
        );
      }
      await CameraSequenceStore.instance.record(
        'test-burst-camera',
        CameraSequenceKind.burst,
        frames,
      );
      await ExportHistoryManager().refresh();
    });
    await pumpZyncApp(
      tester,
      const RootScaffold(),
      locale: const Locale('en'),
      surfaceSize: const Size(400, 960),
    );
    await tester.tap(find.text('View').hitTestable().first);
    final expand = find.byTooltip('Expand photo group').hitTestable();
    await _until(tester, expand);
    final tiles = [
      for (final frame in frames)
        find.byKey(ValueKey('exported_${frame.fileName}')),
    ];
    expect(tiles.expand((tile) => tile.evaluate()), hasLength(1));

    await tester.tap(expand);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 420));
    final compose = find.byTooltip('Compose sequence').hitTestable();
    expect(compose, findsOneWidget);
    for (var i = 0; i < tiles.length; i++) {
      final tile = tiles[i];
      expect(tile, findsOneWidget);
      await tester.tapAt(tester.getRect(tile).center);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 420));
      final route = find.byType(FullScreenLocalImageViewer);
      expect(route, findsOneWidget, reason: frames[i].fileName);
      final viewer = tester.widget<FullScreenLocalImageViewer>(route);
      expect(viewer.items, hasLength(3));
      expect(viewer.items[viewer.initialIndex].fileName, frames[i].fileName);
      tester.state<NavigatorState>(find.byType(Navigator)).pop();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 420));
    }

    await tester.tap(compose);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 420));
    expect(find.byType(SequenceWorkspace), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    await tester.pump();
  });
}
