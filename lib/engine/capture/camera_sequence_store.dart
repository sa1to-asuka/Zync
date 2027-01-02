import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';

import '../../protocol/camera_driver.dart';
import '../../protocol/nikon_driver.dart';

final _sequenceSessions = Expando<String>();
int _nextSequenceSession = 0;

String? cameraSequenceIdentity(CameraDriver driver) {
  if (driver is NikonDriver && driver.isConnected) {
    final serial = driver.deviceInfo.serialNumber.trim();
    if (serial.isNotEmpty) return '${driver.cameraModel}:$serial';
    if (driver.sequenceSessionIdentity case final session?) {
      return _sequenceSessions[session] ??= 'session:${_nextSequenceSession++}';
    }
  }
  return null;
}

enum CameraSequenceKind {
  manual,
  interval,
  focus,
  exposure,
  burst,
  pixelShift,
  cadence,
  excluded,
}

String cameraSequenceFrameKey(CameraFileItem file) =>
    jsonEncode([file.storageId, file.fileName, file.captureDate, file.size]);

class CameraSequence {
  const CameraSequence(this.id, this.kind, this.frames, {this.cover});

  final String id;
  final CameraSequenceKind kind;
  final List<String> frames;
  final String? cover;

  factory CameraSequence.fromJson(Map<String, dynamic> json) => CameraSequence(
    json['id'] as String,
    CameraSequenceKind.values.byName(json['kind'] as String),
    List<String>.unmodifiable((json['frames'] as List).cast<String>()),
    cover: json['cover'] as String?,
  );

  Map<String, dynamic> toJson() => {
    'id': id,
    'kind': kind.name,
    'frames': frames,
    'cover': cover,
  };
}

/// Stores explicit batches, verified cadence matches, and manual edits.
class CameraSequenceStore extends ChangeNotifier {
  CameraSequenceStore({Future<Directory> Function()? directory})
    : _directory = directory ?? getApplicationSupportDirectory;

  static final instance = CameraSequenceStore();

  final Future<Directory> Function() _directory;
  final _records = <String, List<CameraSequence>>{};
  final _loading = <String, Future<void>>{};
  Future<void> _writes = Future<void>.value();
  int _counter = 0;

  List<CameraSequence> sequences(String camera) =>
      List.unmodifiable(_records[camera] ?? const []);

  Future<File> _file(String camera) async {
    final directory = await _directory();
    final digest = sha256.convert(utf8.encode(camera));
    return File('${directory.path}/camera-sequences-$digest.json');
  }

  Future<void> load(String camera) {
    if (_records.containsKey(camera)) return Future.value();
    if (camera.startsWith('session:')) {
      _records[camera] = [];
      return Future.value();
    }
    return _loading
        .putIfAbsent(camera, () async {
          final records = <CameraSequence>[];
          try {
            final file = await _file(camera);
            if (await file.exists()) {
              for (final row in jsonDecode(await file.readAsString()) as List) {
                try {
                  records.add(CameraSequence.fromJson((row as Map).cast()));
                } catch (_) {
                  // Malformed records cannot establish membership.
                }
              }
            }
          } on Exception catch (error) {
            debugPrint('Camera sequence index: $error');
          }
          _records[camera] = records;
          notifyListeners();
        })
        .whenComplete(() => _loading.remove(camera));
  }

  /// Includes batches captured in previous sessions when the camera is offline.
  Future<List<CameraSequence>> exportedCandidates() async {
    await _writes;
    final records = <String, CameraSequence>{
      for (final batches in _records.values)
        for (final batch in batches) batch.id: batch,
    };
    final loaded = <String>{};
    for (final camera in _records.keys.toList()) {
      if (!camera.startsWith('session:')) {
        loaded.add((await _file(camera)).uri.pathSegments.last);
      }
    }
    try {
      final directory = await _directory();
      if (await directory.exists()) {
        await for (final entry in directory.list()) {
          if (entry is! File) continue;
          final name = entry.uri.pathSegments.last;
          if (!name.startsWith('camera-sequences-') ||
              !name.endsWith('.json') ||
              loaded.contains(name))
            continue;
          try {
            for (final json in jsonDecode(await entry.readAsString()) as List) {
              final batch = CameraSequence.fromJson((json as Map).cast());
              records.putIfAbsent(batch.id, () => batch);
            }
          } on Exception {
            // A damaged index does not establish sequence membership.
          }
        }
      }
    } on Exception {
      // The loaded records and original metadata remain available.
    }
    return records.values.toList();
  }

  Future<void> record(
    String camera,
    CameraSequenceKind kind,
    Iterable<CameraFileItem> frames,
  ) async {
    final files = frames
        .where((file) => !file.isVideo && !file.isFolder)
        .toList();
    if (files.isEmpty ||
        files.any((file) => file.storageId != files.first.storageId)) {
      return;
    }
    final keys = files.map(cameraSequenceFrameKey).toSet();
    if (keys.length < 2) return;
    await load(camera);
    final records = _records[camera]!;
    CameraSequence? extended;
    if (kind == CameraSequenceKind.burst) {
      final matches = records
          .where((record) => record.frames.any(keys.contains))
          .toList();
      if (matches.length == 1 &&
          matches.single.kind == kind &&
          matches.single.frames.length < keys.length &&
          matches.single.frames.every(keys.contains)) {
        extended = matches.single;
      }
    }
    if (kind != CameraSequenceKind.manual &&
        records.any(
          (record) =>
              record != extended &&
              (kind == CameraSequenceKind.cadence ||
                  record.kind != CameraSequenceKind.cadence) &&
              record.frames.any(keys.contains),
        )) {
      return;
    }
    for (var i = records.length - 1; i >= 0; i--) {
      final record = records[i];
      if (!record.frames.any(keys.contains)) continue;
      final remaining = record.frames
          .where((key) => !keys.contains(key))
          .toList();
      if (remaining.length < 2) {
        records.removeAt(i);
      } else {
        records[i] = CameraSequence(
          record.id,
          record.kind,
          remaining,
          cover: record.cover,
        );
      }
    }
    records.add(
      CameraSequence(
        extended?.id ??
            '${DateTime.now().microsecondsSinceEpoch}-${_counter++}',
        kind,
        List.unmodifiable(keys),
        cover: extended?.cover,
      ),
    );
    await _save(camera);
  }

  Future<void> edit(
    String camera,
    String id, {
    String? removeFrame,
    String? cover,
  }) async {
    await load(camera);
    final records = _records[camera]!;
    final index = records.indexWhere((record) => record.id == id);
    if (index == -1) return;
    final record = records[index];
    if (removeFrame == null && cover == null) {
      records[index] = CameraSequence(
        '${record.id}-excluded',
        CameraSequenceKind.excluded,
        record.frames,
      );
    } else {
      final frames = record.frames
          .where((frame) => frame != removeFrame)
          .toList();
      if (frames.length < 2) {
        records[index] = CameraSequence(
          '${record.id}-excluded',
          CameraSequenceKind.excluded,
          record.frames,
        );
      } else {
        if (removeFrame != null && record.frames.contains(removeFrame)) {
          records.add(
            CameraSequence(
              '${record.id}-excluded-${_counter++}',
              CameraSequenceKind.excluded,
              [removeFrame],
            ),
          );
        }
        records[index] = CameraSequence(
          record.id,
          record.kind,
          frames,
          cover: cover ?? record.cover,
        );
      }
    }
    await _save(camera);
  }

  Future<void> _save(String camera) {
    notifyListeners();
    if (camera.startsWith('session:')) return Future.value();
    final content = jsonEncode(_records[camera]);
    final operation = _writes.then((_) async {
      final file = await _file(camera);
      final pending = File('${file.path}.tmp');
      await pending.writeAsString(content, flush: true);
      await pending.rename(file.path);
    });
    _writes = operation.then<void>(
      (_) {},
      onError: (Object error) {
        debugPrint('Camera sequence index: $error');
      },
    );
    return operation;
  }
}
