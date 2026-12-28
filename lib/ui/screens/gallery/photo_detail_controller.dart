import 'dart:async';
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' show Offset, Rect, Size;

import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';

import '../../../protocol/camera_native_bridge.dart';

typedef InspectionBytesLoader = Future<Uint8List?> Function(
  void Function(double progress) onProgress,
  bool Function() isActive,
);

enum PhotoDetailStatus { idle, loading, ready, failed }

class PhotoTile {
  const PhotoTile({
    required this.rect,
    required this.sample,
    required this.bytes,
  });

  final Rect rect;
  final int sample;
  final Uint8List bytes;
}

/// Per-photo state for pixel inspection. The original is kept in a temporary
/// file and decoded only by visible regions; it is never retained as pixels.
class PhotoDetailController extends ChangeNotifier {
  PhotoDetailController({
    required this.identity,
    required this.loadBytes,
    Future<Directory> Function()? tempDirectoryProvider,
  }) : _tempDirectoryProvider = tempDirectoryProvider ?? getTemporaryDirectory;

  Object? identity;
  final InspectionBytesLoader loadBytes;
  final Future<Directory> Function() _tempDirectoryProvider;

  PhotoDetailStatus status = PhotoDetailStatus.idle;
  double progress = 0;
  Size? imageSize;
  File? _source;
  Directory? _workspace;
  int _generation = 0;
  bool _disposed = false;
  bool _fitOnReady = false;
  int _tileSize = 768;
  int _maxTiles = 8;
  int _sample = 1;
  final Map<String, PhotoTile> _tiles = <String, PhotoTile>{};
  final Set<String> _loadingTiles = <String>{};
  final List<_QueuedTile> _tileQueue = <_QueuedTile>[];
  _QueuedTile? _activeTile;
  Set<String> _wantedKeys = <String>{};
  Map<String, PhotoTile> _displayedTiles = <String, PhotoTile>{};
  Future<void>? _inspectionTail;

  List<PhotoTile> get tiles =>
      List<PhotoTile>.unmodifiable(_displayedTiles.values);
  bool get ready => status == PhotoDetailStatus.ready && _source != null;
  bool get loading => status == PhotoDetailStatus.loading;
  bool get failed => status == PhotoDetailStatus.failed;
  void Function(Size size)? onFitToPixels;

  void reset(Object? nextIdentity) {
    if (identity == nextIdentity) return;
    identity = nextIdentity;
    _generation++;
    _tiles.clear();
    _displayedTiles.clear();
    _loadingTiles.clear();
    _tileQueue.clear();
    _wantedKeys = <String>{};
    _sample = 1;
    imageSize = null;
    _source = null;
    status = PhotoDetailStatus.idle;
    progress = 0;
    final old = _workspace;
    _workspace = null;
    if (old != null) unawaited(_deleteWorkspace(old));
    _notify();
  }

  Future<bool> inspect({bool fitToPixels = false}) async {
    if (ready) {
      if (fitToPixels) onFitToPixels?.call(imageSize!);
      return true;
    }
    final running = _inspectionTail;
    if (status == PhotoDetailStatus.loading && running != null) {
      _fitOnReady = _fitOnReady || fitToPixels;
      await running;
      return ready;
    }
    final previous = running;
    _fitOnReady = fitToPixels;
    final generation = ++_generation;
    _tiles.clear();
    _displayedTiles.clear();
    _loadingTiles.clear();
    _tileQueue.clear();
    _wantedKeys = <String>{};
    final oldWorkspace = _workspace;
    _workspace = null;
    if (oldWorkspace != null) unawaited(_deleteWorkspace(oldWorkspace));
    _source = null;
    imageSize = null;
    status = PhotoDetailStatus.loading;
    progress = 0;
    _notify();
    final future = () async {
      if (previous != null) {
        try {
          await previous;
        } catch (_) {}
      }
      if (!_isCurrent(generation)) return;
      await _prepare(generation);
    }();
    _inspectionTail = future;
    await future;
    if (identical(_inspectionTail, future)) _inspectionTail = null;
    return ready && generation == _generation;
  }

  Future<void> _prepare(int generation) async {
    Directory? workspace;
    try {
      workspace = await (await _tempDirectoryProvider()).createTemp(
        'zync_detail_',
      );
      if (!_isCurrent(generation)) {
        await _deleteWorkspace(workspace);
        return;
      }
      final bytes = await loadBytes((value) {
        if (!_isCurrent(generation) || value == progress) return;
        progress = value.clamp(0.0, 1.0);
        _notify();
      }, () => _isCurrent(generation));
      if (!_isCurrent(generation)) return;
      if (bytes == null || bytes.isEmpty) {
        status = PhotoDetailStatus.failed;
        _notify();
        return;
      }

      final imageFile = File('${workspace.path}/source.bin');
      await imageFile.writeAsBytes(bytes, flush: true);
      if (!_isCurrent(generation)) return;

      final dimensions = await CameraNativeBridge.photoDimensions(
        imageFile.path,
      );
      if (dimensions == null || !_isCurrent(generation)) {
        throw StateError('cannot read image dimensions');
      }
      final memory = await CameraNativeBridge.photoMemoryMegabytes();
      if (!_isCurrent(generation)) return;

      _source = imageFile;
      _workspace = workspace;
      workspace = null;
      _tileSize = memory < 192 ? 512 : 896;
      final tileBytes = _tileSize * _tileSize * 4;
      final budgetBytes = (memory.clamp(48, 512) * 1024 * 1024 * 0.12).floor();
      _maxTiles = (budgetBytes ~/ tileBytes).clamp(4, 24);
      imageSize = Size(dimensions[0].toDouble(), dimensions[1].toDouble());
      status = PhotoDetailStatus.ready;
      progress = 1;
      _notify();
      if (_fitOnReady) {
        _fitOnReady = false;
        onFitToPixels?.call(imageSize!);
      }
    } catch (_) {
      if (_isCurrent(generation)) {
        status = PhotoDetailStatus.failed;
        _notify();
      }
    } finally {
      if (workspace != null) await _deleteWorkspace(workspace);
    }
  }

  void cancel() {
    if (status != PhotoDetailStatus.loading) return;
    _generation++;
    _tiles.clear();
    _displayedTiles.clear();
    _loadingTiles.clear();
    _tileQueue.clear();
    _wantedKeys = <String>{};
    _source = null;
    imageSize = null;
    status = PhotoDetailStatus.idle;
    progress = 0;
    _notify();
  }

  /// [sourceRect] is in oriented source pixels. [physicalPixelsPerSourcePixel]
  /// controls only the decoder sample size; coordinates remain lossless.
  void ensureVisible(Rect sourceRect, double physicalPixelsPerSourcePixel) {
    if (!ready || imageSize == null) return;
    final image = imageSize!;
    final visible = sourceRect.intersect(Offset.zero & image);
    if (visible.isEmpty) return;
    // Choose the initial sample from the number of screen pixels per source
    // pixel. At 100% and above, start with full-resolution tiles.
    var sample = 1;
    while (sample < 8 && physicalPixelsPerSourcePixel * sample < 1.0) {
      sample *= 2;
    }
    // Keep the current level through minor changes near a sample boundary.
    if (sample < _sample && physicalPixelsPerSourcePixel * _sample < 1.08) {
      sample = _sample;
    }
    if (sample > _sample && physicalPixelsPerSourcePixel * _sample > 0.92) {
      sample = _sample;
    }
    // On a large viewport the finer grid may not fit the tile budget.
    // Decode a complete coarser level to avoid permanent low-detail patches.
    var wanted = _requestsFor(visible, image, sample);
    while (wanted.length > _maxTiles) {
      sample *= 2;
      wanted = _requestsFor(visible, image, sample);
    }
    if (sample != _sample) {
      _generation++;
      _sample = sample;
      _tiles.clear();
      _loadingTiles.clear();
      _tileQueue.clear();
      _wantedKeys = <String>{};
    }
    final center = visible.center;
    wanted.sort((a, b) {
      final da = (a.rect.center - center).distanceSquared;
      final db = (b.rect.center - center).distanceSquared;
      return da.compareTo(db);
    });
    final keys = wanted.map((request) => request.key).toSet();
    _tiles.removeWhere((key, _) => !keys.contains(key));
    _tileQueue.removeWhere(
      (queued) =>
          queued.generation != _generation ||
          !keys.contains(queued.request.key),
    );
    _loadingTiles.removeWhere(
      (key) =>
          !keys.contains(key) &&
          !(_activeTile?.generation == _generation &&
              _activeTile?.request.key == key),
    );
    _wantedKeys = keys;
    for (final key in keys) {
      final displayed = _displayedTiles[key];
      if (displayed != null) _tiles[key] = displayed;
    }
    for (final request in wanted) {
      if (_tiles.containsKey(request.key) || !_loadingTiles.add(request.key)) {
        continue;
      }
      _tileQueue.add(_QueuedTile(_generation, request));
    }
    _pumpTileQueue();
    _publishCompleteTiles();
  }

  List<_TileRequest> _requestsFor(Rect visible, Size image, int sample) {
    final grid = _tileSize * sample;
    return [
      for (
        var y = (visible.top.floor() ~/ grid) * grid;
        y < visible.bottom;
        y += grid
      )
        for (
          var x = (visible.left.floor() ~/ grid) * grid;
          x < visible.right;
          x += grid
        )
          _TileRequest(
            Rect.fromLTRB(
              x.toDouble(),
              y.toDouble(),
              math.min(image.width, (x + grid).toDouble()),
              math.min(image.height, (y + grid).toDouble()),
            ),
            sample,
          ),
    ];
  }

  void _pumpTileQueue() {
    if (_activeTile != null || _tileQueue.isEmpty) return;
    final queued = _tileQueue.removeAt(0);
    if (!_isCurrent(queued.generation) ||
        !_wantedKeys.contains(queued.request.key)) {
      _loadingTiles.remove(queued.request.key);
      scheduleMicrotask(_pumpTileQueue);
      return;
    }
    _activeTile = queued;
    unawaited(
      _loadTile(queued.generation, queued.request).whenComplete(() {
        _activeTile = null;
        _pumpTileQueue();
      }),
    );
  }

  Future<void> _loadTile(int generation, _TileRequest request) async {
    Uint8List? bytes;
    try {
      bytes = await CameraNativeBridge.decodePhotoRegion(_source!.path, <int>[
        request.rect.left.round(),
        request.rect.top.round(),
        request.rect.right.round(),
        request.rect.bottom.round(),
      ], sample: request.sample);
    } catch (_) {
      bytes = null;
    }
    if (!_isCurrent(generation)) return;
    _loadingTiles.remove(request.key);
    if (bytes == null || bytes.isEmpty || !_wantedKeys.contains(request.key)) {
      return;
    }
    _tiles[request.key] = PhotoTile(
      rect: request.rect,
      sample: request.sample,
      bytes: bytes,
    );
    _publishCompleteTiles();
  }

  void _publishCompleteTiles() {
    if (_tiles.length != _wantedKeys.length ||
        mapEquals(_displayedTiles, _tiles)) {
      return;
    }
    _displayedTiles = Map.of(_tiles);
    _notify();
  }

  bool _isCurrent(int generation) => !_disposed && generation == _generation;

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  static Future<void> _deleteWorkspace(Directory directory) async {
    try {
      if (await directory.exists()) await directory.delete(recursive: true);
    } catch (_) {}
  }

  @override
  void dispose() {
    _disposed = true;
    _generation++;
    _tileQueue.clear();
    _loadingTiles.clear();
    _wantedKeys = <String>{};
    final directory = _workspace;
    if (directory != null) unawaited(_deleteWorkspace(directory));
    super.dispose();
  }
}

class _TileRequest {
  const _TileRequest(this.rect, this.sample);
  final Rect rect;
  final int sample;
  String get key =>
      '${rect.left.round()}:${rect.top.round()}:'
      '${rect.right.round()}:${rect.bottom.round()}:$sample';
}

class _QueuedTile {
  const _QueuedTile(this.generation, this.request);

  final int generation;
  final _TileRequest request;
}
