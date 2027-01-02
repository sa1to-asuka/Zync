import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:zync/engine/capture/camera_sequence_store.dart';
import 'package:zync/engine/capture/camera_sequence_detection.dart';
import 'package:zync/core/utils/raw_range_preview.dart';
import 'package:zync/engine/capture/sequence_photo_stack.dart';
import 'package:zync/protocol/camera_driver.dart';

CameraFileItem photo(int number, {int storage = 1, int? handle, int? size}) =>
    CameraFileItem(
      handle: handle ?? number,
      storageId: storage,
      format: 0x3801,
      size: size ?? 1400,
      fileName: 'DSC_$number.JPG',
      captureDate: '20261228T220000',
    );

void main() {
  late Directory directory;
  late CameraSequenceStore index;

  setUp(() async {
    directory = await Directory.systemTemp.createTemp('zync_sequence_test');
    index = CameraSequenceStore(directory: () async => directory);
  });

  tearDown(() async {
    index.dispose();
    await directory.delete(recursive: true);
  });

  test('same-second similar filenames do not create a batch', () async {
    await index.load('camera-1');
    expect(index.sequences('camera-1'), isEmpty);
    expect(
      cameraSequenceFrameKey(photo(1)),
      isNot(cameraSequenceFrameKey(photo(2))),
    );
    expect(
      cameraSequenceFrameKey(photo(1)),
      isNot(cameraSequenceFrameKey(photo(1, storage: 2))),
    );
    expect(
      cameraSequenceFrameKey(photo(1)),
      isNot(cameraSequenceFrameKey(photo(1, size: 1401))),
    );
    expect(
      cameraSequenceFrameKey(photo(1)),
      cameraSequenceFrameKey(photo(1, handle: 99)),
    );
    await index.record('camera-1', CameraSequenceKind.interval, [
      photo(1),
      photo(1, handle: 99),
    ]);
    await index.record('camera-1', CameraSequenceKind.focus, [
      photo(1),
      photo(2, storage: 2),
    ]);
    expect(index.sequences('camera-1'), isEmpty);
  });

  test('marked rapid bursts cross seconds and split when cadence pauses', () {
    final frames = List.generate(28, (index) => photo(100 + index));
    final start = DateTime.utc(2027, 1, 1, 0, 0, 0, 950);
    final times = <String, String>{
      for (final (index, frame) in frames.indexed)
        cameraSequenceFrameKey(frame): start
            .add(Duration(milliseconds: 90 * index + (index >= 24 ? 270 : 0)))
            .toIso8601String(),
    };
    final recorded = nikonRecordedBursts(
      frames.reversed.toList(),
      times,
      times.keys.toSet(),
    );
    expect(recorded, [frames.take(24).toList(), frames.skip(24).toList()]);
  });

  test(
    'an incrementally discovered burst keeps its id and chosen cover',
    () async {
      await index.record('camera-1', CameraSequenceKind.burst, [
        photo(1),
        photo(2),
      ]);
      final id = index.sequences('camera-1').single.id;
      final cover = cameraSequenceFrameKey(photo(2));
      await index.edit('camera-1', id, cover: cover);

      await index.record('camera-1', CameraSequenceKind.burst, [
        photo(1),
        photo(2),
        photo(3),
      ]);
      final extended = index.sequences('camera-1').single;
      expect(extended.id, id);
      expect(extended.cover, cover);
      expect(
        extended.frames,
        [photo(1), photo(2), photo(3)].map(cameraSequenceFrameKey),
      );

      await index.edit(
        'camera-1',
        id,
        removeFrame: cameraSequenceFrameKey(photo(3)),
      );
      await index.record('camera-1', CameraSequenceKind.burst, [
        photo(1),
        photo(2),
        photo(3),
        photo(4),
      ]);
      expect(
        index.sequences('camera-1').first.frames,
        [photo(1), photo(2)].map(cameraSequenceFrameKey),
      );
    },
  );

  test('explicit batches persist and manual corrections win', () async {
    await index.record('camera-1', CameraSequenceKind.focus, [
      photo(1),
      photo(2),
      photo(3),
    ]);
    final original = index.sequences('camera-1').single;
    await index.edit(
      'camera-1',
      original.id,
      cover: cameraSequenceFrameKey(photo(2)),
    );
    await index.record('camera-1', CameraSequenceKind.manual, [
      photo(3),
      photo(4),
    ]);
    await index.record('camera-1', CameraSequenceKind.interval, [
      photo(4),
      photo(5),
    ]);
    final reopened = CameraSequenceStore(directory: () async => directory);
    addTearDown(reopened.dispose);
    await reopened.load('camera-1');
    expect(reopened.sequences('camera-1').map((record) => record.kind), [
      CameraSequenceKind.focus,
      CameraSequenceKind.manual,
    ]);
    expect(reopened.sequences('camera-1').first.frames, [
      cameraSequenceFrameKey(photo(1)),
      cameraSequenceFrameKey(photo(2)),
    ]);
    expect(
      reopened.sequences('camera-1').first.cover,
      cameraSequenceFrameKey(photo(2)),
    );
    await reopened.edit(
      'camera-1',
      original.id,
      removeFrame: cameraSequenceFrameKey(photo(1)),
    );
    expect(
      reopened
          .sequences('camera-1')
          .where((row) => row.kind != CameraSequenceKind.excluded)
          .single
          .kind,
      CameraSequenceKind.manual,
    );
    await reopened.load('camera-2');
    expect(reopened.sequences('camera-2'), isEmpty);
  });

  test(
    'EXIF subsecond timestamp is separate from the displayed capture date',
    () async {
      final tiff = Uint8List(64);
      final data = ByteData.sublistView(tiff);
      data.setUint16(0, 0x4949, Endian.little);
      data.setUint16(2, 42, Endian.little);
      data.setUint32(4, 8, Endian.little);
      data.setUint16(8, 2, Endian.little);
      data.setUint16(10, 0x9003, Endian.little);
      data.setUint16(12, 2, Endian.little);
      data.setUint32(14, 20, Endian.little);
      data.setUint32(18, 40, Endian.little);
      data.setUint16(22, 0x9291, Endian.little);
      data.setUint16(24, 2, Endian.little);
      data.setUint32(26, 4, Endian.little);
      tiff.setRange(30, 33, '025'.codeUnits);
      tiff.setRange(40, 59, '2026:12:28 22:00:00'.codeUnits);
      final exif = await CameraExif.fromBytes(tiff);
      expect(exif?.date, '2026:12:28 22:00:00');
      expect(exif?.preciseCaptureDate, '2026:12:28 22:00:00.025');
    },
  );

  test('cadence requires positive regular gaps with clear boundaries', () {
    CameraFileItem shot(int id, String clock) => CameraFileItem(
      handle: id,
      storageId: 1,
      format: 0x3801,
      size: 2000,
      fileName: 'DSC_$id.JPG',
      captureDate: '20261228T$clock',
    );
    final ordered = [
      shot(20, '220000'),
      shot(21, '220009'),
      shot(22, '220010'),
      shot(23, '220011'),
      shot(24, '220012'),
      shot(25, '220013'),
      shot(26, '220020'),
    ];
    final match = cameraCadenceCandidates(ordered.reversed.toList(), {});
    expect(match.single.map((file) => file.handle), [21, 22, 23, 24, 25]);
    expect(
      cameraCadenceCandidates(ordered.reversed.toList(), {
        cameraSequenceFrameKey(ordered[3]),
      }),
      isEmpty,
    );
    expect(
      cameraCadenceCandidates([
        for (var i = 25; i >= 20; i--) shot(i, '220000'),
      ], {}),
      isEmpty,
    );
    expect(
      cameraCadenceCandidates([
        shot(4, '220000.600'),
        shot(3, '220000.400'),
        shot(2, '220000.200'),
        shot(1, '220000.000'),
      ], {}).single.length,
      4,
    );
  });

  test('matching intervals still require detailed matching thumbnails', () {
    final a = img.Image(width: 48, height: 32);
    final b = img.Image(width: 48, height: 32);
    final flat = img.Image(width: 48, height: 32);
    for (var y = 0; y < 32; y++) {
      for (var x = 0; x < 48; x++) {
        final value = (x ~/ 6 + y ~/ 6).isEven ? 30 : 195;
        a.setPixelRgb(x, y, value, value, value);
        b.setPixelRgb(x, y, 225 - value, 225 - value, 225 - value);
        flat.setPixelRgb(x, y, 95, 95, 95);
      }
    }
    final matching = img.encodePng(a);
    final other = img.encodePng(b);
    final blank = img.encodePng(flat);
    expect(
      cameraMatchingBurstRuns((
        photos: [matching, matching, other, other, blank],
        strict: true,
      )),
      [
        [0, 1],
        [2, 3],
      ],
    );
    expect(cameraThumbnailsMatch(List.filled(4, matching)), isTrue);
    expect(
      cameraThumbnailsMatch([matching, matching, other, matching]),
      isFalse,
    );
    expect(cameraThumbnailsMatch(List.filled(4, blank)), isFalse);
  });

  test('short JPG+RAW bursts are eligible across the second boundary', () {
    CameraFileItem shot(int id, String time, {int storage = 1}) =>
        CameraFileItem(
          handle: id,
          storageId: storage,
          format: 0x3801,
          size: 2000,
          fileName: 'DSC_$id.JPG',
          captureDate: '20261231T$time',
        );
    final first = shot(8, '182200');
    final second = shot(9, '182201');
    final unrelated = shot(10, '182204');
    expect(cameraBurstNeedsPreciseTime(first, second), isTrue);
    expect(cameraShortBurstCandidates([unrelated, second, first], {}), isEmpty);
    expect(
      cameraShortBurstCandidates(
        [unrelated, second, first],
        {},
        preciseTimes: {
          cameraSequenceFrameKey(first): '20261231T182200.980',
          cameraSequenceFrameKey(second): '20261231T182201.120',
        },
      ).single,
      [first, second],
    );
    final sameSecond = shot(9, '182200');
    final longBurst = [
      for (var i = 0; i < 14; i++)
        shot(30 + i, '1822${(i ~/ 2).toString().padLeft(2, '0')}'),
    ];
    expect(
      cameraShortBurstCandidates(
        longBurst.reversed.toList(),
        {},
        sustained: true,
      ).single,
      longBurst,
    );
    final uneven = [
      for (final (i, time) in [
        '182200.0',
        '182200.3',
        '182200.9',
        '182201.1',
        '182201.8',
      ].indexed)
        shot(50 + i, time),
    ];
    expect(
      cameraShortBurstCandidates(
        uneven.reversed.toList(),
        {},
        sustained: true,
      ).single,
      uneven,
    );
    final paddedFirst = shot(8, '182200.0');
    final paddedSecond = shot(9, '182200.0');
    expect(cameraBurstNeedsPreciseTime(paddedFirst, paddedSecond), isTrue);
    expect(cameraShortBurstCandidates([paddedSecond, paddedFirst], {}).single, [
      paddedFirst,
      paddedSecond,
    ]);
    expect(cameraShortBurstCandidates([sameSecond, first], {}).single, [
      first,
      sameSecond,
    ]);
    expect(
      cameraShortBurstCandidates([shot(9, '182200', storage: 2), first], {}),
      isEmpty,
    );
    expect(
      cameraShortBurstCandidates(
        [sameSecond, first],
        {cameraSequenceFrameKey(first)},
      ),
      isEmpty,
    );
  });

  test('stack aligns offset photos and crops invalid border pixels', () {
    final random = Random(7);
    final signal = img.Image(width: 112, height: 86);
    for (var y = 0; y < signal.height; y++) {
      for (var x = 0; x < signal.width; x++) {
        final value = random.nextInt(256);
        signal.setPixelRgb(x, y, value, value, value);
      }
    }
    final first = img.copyCrop(signal, x: 1, y: 1, width: 100, height: 80);
    final second = img.copyCrop(signal, x: 5, y: 3, width: 100, height: 80);
    final paths = [
      for (final (index, frame) in [first, second].indexed)
        File('${directory.path}/$index.png')
          ..writeAsBytesSync(img.encodePng(frame)),
    ].map((file) => file.path).toList();
    final result = stackSequencePhotos((
      paths: paths,
      mode: PhotoStackMode.stars,
    ));
    expect(result, isNotNull);
    expect((result!.width, result.height, result.used), (96, 78, 2));
  });
  test(
    'physical burst markers preserve a long run and split across pauses',
    () {
      CameraFileItem frame(int number, String time) => CameraFileItem(
        handle: number,
        storageId: 1,
        format: 0x3801,
        fileName: 'DSC_$number.JPG',
        size: 10000,
        captureDate: time,
      );
      final burst = [
        for (var i = 0; i < 12; i++)
          frame(670 + i, '20261231T18220${i ~/ 5}.${i % 5 * 2}'),
      ];
      final single = frame(682, '20261231T182202.4');
      final next = [
        frame(683, '20261231T182204.8'),
        frame(684, '20261231T182205.0'),
      ];
      final items = [...burst, single, ...next];
      expect(
        nikonRecordedBursts(items.reversed.toList(), const {}, {
          for (final item in [...burst, ...next]) cameraSequenceFrameKey(item),
        }),
        [burst, next],
      );
    },
  );

  test('star trails combine highlights in a sequence of 128 frames', () {
    final image = img.Image(width: 60, height: 40);
    final dark = File('${directory.path}/dark.png')
      ..writeAsBytesSync(img.encodePng(image));
    image.setPixelRgb(10, 12, 255, 255, 255);
    final bright = File('${directory.path}/bright.png')
      ..writeAsBytesSync(img.encodePng(image));
    final result = stackSequencePhotos((
      paths: [for (var i = 0; i < 127; i++) dark.path, bright.path],
      mode: PhotoStackMode.trails,
    ))!;
    expect((result.width, result.height, result.used), (60, 40, 128));
    final output = img.decodeJpg(result.bytes)!;
    expect(output.getPixel(10, 12).luminance, greaterThan(230));
    expect(output.getPixel(40, 30).luminance, lessThan(5));
  });
}
