import 'dart:async';
import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';

import 'photo_edit_engine.dart';
import '../denoise/denoise_native_bridge.dart';

/// 编辑历史栈：提供撤销 / 重做，限制最大步数避免内存膨胀。
class PhotoEditController extends ChangeNotifier {
  PhotoEditController({PhotoEditTransform initial = const PhotoEditTransform()})
    : _current = initial {
    _history.add(initial);
  }

  static const int maxHistory = 30;
  PhotoEditWorker? _worker;
  Uint8List? _sourceBytes;
  int? _pixelWidth, _pixelHeight;
  bool modelReady = false;
  bool _modelPreviewReady = false;
  bool denoiseRunning = false;
  double denoiseProgress = 0;
  String denoiseStage = 'idle';
  int _denoiseJob = 0;
  int _loadJob = 0;
  StreamSubscription<Map<dynamic, dynamic>>? _progressSubscription;
  Future<void>? _denoiseTask;
  ui.Image? previewImage;
  ui.Image? originalPreview;
  int sourceWidth = 0, sourceHeight = 0;
  int _paintedRevision = -1;
  bool get previewPending => _paintedRevision != _revision;
  String? renderError;
  bool loading = false,
      _disposed = false,
      _rendering = false,
      _omitCrop = false;
  int _revision = 0;
  Timer? _timer;

  void setCropOverlay(bool omit) {
    if (_omitCrop == omit) return;
    _omitCrop = omit;
    _schedulePreview();
  }

  Future<void> load(
    Uint8List bytes, {
    bool preserveEdits = false,
    int? pixelWidth,
    int? pixelHeight,
  }) async {
    final loadJob = ++_loadJob;
    if (denoiseRunning) await cancelModel();
    final previousTask = _denoiseTask;
    if (previousTask != null) await previousTask;
    if (_disposed || loadJob != _loadJob) return;
    _denoiseTask = null;
    _pixelWidth = pixelWidth;
    _pixelHeight = pixelHeight;
    _sourceBytes = bytes;
    modelReady = false;
    _modelPreviewReady = false;
    final old = _worker;
    final worker = PhotoEditWorker();
    _worker = worker;
    old?.dispose();
    _revision++;
    loading = true;
    renderError = null;
    notifyListeners();
    try {
      final info = await worker.open(
        bytes,
        width: pixelWidth,
        height: pixelHeight,
      );
      if (_disposed || _worker != worker) return;
      sourceWidth = info['width'] as int;
      sourceHeight = info['height'] as int;
      final codec = await ui.instantiateImageCodec(
        info['previewBytes'] as Uint8List,
      );
      final ui.Image original;
      try {
        original = (await codec.getNextFrame()).image;
      } finally {
        codec.dispose();
      }
      if (_disposed || _worker != worker) {
        original.dispose();
        return;
      }
      originalPreview?.dispose();
      originalPreview = original;
      loading = false;
      if (value.isIdentity || (value.hasDenoise && !modelReady)) {
        final old = previewImage;
        previewImage = original.clone();
        _paintedRevision = _revision;
        notifyListeners();
        old?.dispose();
        return;
      }
      await _renderPreview();
    } catch (e) {
      if (!_disposed && _worker == worker) {
        loading = false;
        renderError = e.toString();
        notifyListeners();
      }
    }
  }

  void _schedulePreview() {
    if (_worker == null || loading || _disposed) return;
    _revision++;

    if (_timer?.isActive != true)
      _timer = Timer(const Duration(milliseconds: 50), _renderPreview);
  }

  Future<void> _renderPreview() async {
    if (_rendering || _disposed || loading || _worker == null) return;
    _rendering = true;
    final revision = _revision, worker = _worker;

    try {
      final transform = modelReady
          ? _current
          : _current.copyWith(denoiseStrength: 0);
      final result = await worker!.render(transform, omitCrop: _omitCrop);

      if (_disposed || revision != _revision || worker != _worker) return;
      final codec = await ui.instantiateImageCodec(
        result['bytes'] as Uint8List,
      );
      try {
        final frame = await codec.getNextFrame();
        if (_disposed || revision != _revision || worker != _worker) {
          frame.image.dispose();
          return;
        }
        final previous = previewImage;
        previewImage = frame.image;
        if (modelReady) _modelPreviewReady = true;
        if (!value.hasDenoise || modelReady) renderError = null;
        _paintedRevision = revision;
        notifyListeners();
        previous?.dispose();
      } finally {
        codec.dispose();
      }
    } catch (e) {
      if (!_disposed && revision == _revision && worker == _worker) {
        renderError = e.toString();
        notifyListeners();
      }
    } finally {
      _rendering = false;
      if (!_disposed && (revision != _revision || worker != _worker)) {
        _timer?.cancel();
        _renderPreview();
      }
    }
  }

  Future<Uint8List> renderFull({
    String format = 'png',
    Uint8List? sourceBytes,
  }) async {
    if (_worker == null || loading) throw StateError('工作图尚未加载');
    final transform = _current, worker = _worker;
    if (transform.hasDenoise && !modelReady) await runModel();
    if (_disposed || worker != _worker || transform != _current)
      throw StateError('Export cancelled: photo or edits changed');
    if (transform.hasDenoise && !modelReady)
      throw StateError(renderError ?? 'SCUNet model is not ready');
    final result = await worker!.render(
      transform,
      preview: false,
      format: format,
      sourceBytes: sourceBytes,
    );
    if (_disposed || worker != _worker || transform != _current)
      throw StateError('Export cancelled: photo or edits changed');
    return result['bytes'] as Uint8List;
  }

  /// Pass pixels directly to Canvas; avoid a full PNG encode/decode round trip.
  Future<ui.Image> renderFullImage() async {
    if (_worker == null || loading) throw StateError('Image is not loaded');
    final transform = _current, worker = _worker;
    if (transform.hasDenoise && !modelReady) await runModel();
    if (_disposed || worker != _worker || transform != _current)
      throw StateError('Export cancelled: photo or edits changed');
    if (transform.hasDenoise && !modelReady)
      throw StateError(renderError ?? 'SCUNet model is not ready');
    final result = await worker!.render(
      transform,
      preview: false,
      format: 'rgba',
    );
    if (_disposed || worker != _worker || transform != _current)
      throw StateError('Export cancelled: photo or edits changed');
    final buffer = await ui.ImmutableBuffer.fromUint8List(
      result['bytes'] as Uint8List,
    );
    final descriptor = ui.ImageDescriptor.raw(
      buffer,
      width: result['width'] as int,
      height: result['height'] as int,
      pixelFormat: ui.PixelFormat.rgba8888,
    );
    final codec = await descriptor.instantiateCodec();
    try {
      return (await codec.getNextFrame()).image;
    } finally {
      codec.dispose();
      descriptor.dispose();
      buffer.dispose();
    }
  }

  Future<Map<String, dynamic>> compareRegion(
    double x,
    double y, {
    int edge = 512,
  }) async {
    if (_worker == null || loading) throw StateError('Image is not loaded');
    if (value.hasDenoise && !modelReady)
      throw StateError('SCUNet model is not ready');
    return _worker!.compareRegion(value, x, y, edge);
  }

  Future<void> prepareComparison(
    Future<Uint8List> Function(Uint8List) applyEffects,
  ) async {
    final worker = _worker, transform = value;
    if (worker == null || loading) throw StateError('Image is not loaded');
    final pair = await worker.compareFrames(transform);
    final before = await applyEffects(pair['before'] as Uint8List);
    final after = await applyEffects(pair['after'] as Uint8List);
    if (_disposed || worker != _worker || transform != value)
      throw StateError('Comparison changed');
    await worker.installCompare(transform, before, after);
  }

  Future<void> clearComparison() async {
    await _worker?.clearComparison();
  }

  Future<ui.Image> renderBeforePreview() async {
    if (_worker == null || loading) throw StateError('Image is not loaded');
    final result = await _worker!.render(value.copyWith(denoiseStrength: 0));
    final codec = await ui.instantiateImageCodec(result['bytes'] as Uint8List);
    try {
      return (await codec.getNextFrame()).image;
    } finally {
      codec.dispose();
    }
  }

  Future<void> runModel() {
    if (_denoiseTask != null) return _denoiseTask!;
    final task = _runModel();
    _denoiseTask = task;
    return task.whenComplete(() {
      if (_denoiseTask == task) _denoiseTask = null;
    });
  }

  Future<void> _runModel() async {
    final worker = _worker;
    final bytes = _sourceBytes;
    if (worker == null || bytes == null || modelReady || _disposed) return;
    final job = ++_denoiseJob;
    denoiseRunning = true;
    denoiseProgress = 0;
    denoiseStage = 'model';
    renderError = null;
    notifyListeners();
    _progressSubscription ??= DenoiseNativeBridge.progress.listen((event) {
      if (!_disposed && denoiseRunning) {
        denoiseProgress = (event['progress'] as num?)?.toDouble() ?? 0;
        denoiseStage = event['stage'] as String? ?? 'inference';
        notifyListeners();
      }
    }, onError: (Object _) {});
    String? outputPath;
    try {
      final result = await DenoiseNativeBridge.runFull(
        bytes: bytes,
        inputType: 'rgb',
        strength: 100,
        width: _pixelWidth,
        height: _pixelHeight,
      );
      outputPath = result.outputPath;
      if (_disposed || job != _denoiseJob || worker != _worker) return;
      if (!result.success) throw StateError(result.error);
      await worker.installDenoised(
        result.outputPath,
        result.width,
        result.height,
      );
      if (_disposed || job != _denoiseJob || worker != _worker) return;
      modelReady = true;
      _schedulePreview();
    } catch (e) {
      if (!_disposed && job == _denoiseJob) {
        renderError = e.toString();
      }
    } finally {
      if (outputPath != null && outputPath.isNotEmpty) {
        final file = File(outputPath);
        if (await file.exists()) await file.delete();
      }
      if (!_disposed && job == _denoiseJob) {
        denoiseRunning = false;
        denoiseStage = modelReady ? 'completed' : 'failed';
        notifyListeners();
      }
    }
  }

  Future<void> cancelModel() async {
    _denoiseJob++;
    denoiseRunning = false;
    denoiseStage = 'idle';
    if (!_disposed) setDenoiseEnabled(false);
    await DenoiseNativeBridge.cancel();
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _denoiseJob++;
    _progressSubscription?.cancel();
    if (denoiseRunning) DenoiseNativeBridge.cancel();
    _sourceBytes = null;
    _timer?.cancel();
    _worker?.dispose();
    previewImage?.dispose();
    originalPreview?.dispose();
    super.dispose();
  }

  final List<PhotoEditTransform> _history = [];
  int _cursor = 0;
  PhotoEditTransform _current;

  PhotoEditTransform get value => _current;
  bool get canUndo => _cursor > 0;
  bool get canRedo => _cursor < _history.length - 1;
  bool get isDirty => !_current.isIdentity;

  bool get denoiseEnabled => _current.hasDenoise;
  bool get denoisePending =>
      denoiseEnabled &&
      (!modelReady || !_modelPreviewReady || denoiseRunning || loading);

  Future<({ui.Image before, ui.Image after})> comparisonImages() async {
    final worker = _worker, transform = value;
    if (worker == null || loading || denoisePending)
      throw StateError('Comparison is loading');
    final pair = await worker.comparisonPixels(transform);
    Future<ui.Image> decode(dynamic pixels) async {
      final bytes = (pixels as TransferableTypedData)
          .materialize()
          .asUint8List();
      final buffer = await ui.ImmutableBuffer.fromUint8List(bytes);
      final descriptor = ui.ImageDescriptor.raw(
        buffer,
        width: pair['width'] as int,
        height: pair['height'] as int,
        pixelFormat: ui.PixelFormat.rgba8888,
      );
      final codec = await descriptor.instantiateCodec();
      try {
        return (await codec.getNextFrame()).image;
      } finally {
        codec.dispose();
        descriptor.dispose();
        buffer.dispose();
      }
    }

    final before = await decode(pair['before']);
    ui.Image? after;
    try {
      after = await decode(pair['after']);
      if (_disposed ||
          worker != _worker ||
          transform != value ||
          denoisePending)
        throw StateError('Comparison changed');
      return (before: before, after: after);
    } catch (_) {
      before.dispose();
      after?.dispose();
      rethrow;
    }
  }

  void setDenoiseEnabled(bool enabled, {double strength = 100.0}) {
    update(
      _current.copyWith(
        denoiseStrength: enabled ? strength.clamp(1.0, 100.0) : 0.0,
      ),
    );
  }

  void setDenoiseStrength(double strength) {
    update(_current.copyWith(denoiseStrength: strength.clamp(0.0, 100.0)));
  }

  void runDenoisePreview() {
    if (!_current.hasDenoise)
      setDenoiseEnabled(true);
    else
      _schedulePreview();
  }

  void cancelDenoise() {
    if (denoiseRunning) {
      cancelModel();
    } else {
      setDenoiseEnabled(false);
    }
  }

  Future<void> analyzeDenoise(
    Uint8List? bytes, {
    String inputType = 'jpeg',
  }) async {
    final worker = _worker;
    if (worker == null || loading || _disposed || _current.hasDenoise) return;
    final revision = _revision;
    const recommended = 100.0;
    if (!_disposed &&
        worker == _worker &&
        revision == _revision &&
        !_current.hasDenoise) {
      setDenoiseEnabled(true, strength: recommended);
      await runModel();
    }
  }

  void rotateBy(double degrees) {
    var angle = (_current.rotationDegrees + degrees) % 360;
    if (angle > 180) angle -= 360;
    update(_current.copyWith(rotationDegrees: angle));
  }

  PhotoEditTransform? _gestureStart;
  bool get inGesture => _gestureStart != null;
  void beginGesture() {
    _gestureStart ??= _current;
  }

  void endGesture() {
    final start = _gestureStart;
    _gestureStart = null;
    if (start == null || start == _current) return;
    final next = _current;
    _current = start;
    update(next);
  }

  /// 提交一次变换；与当前值相同时忽略，避免污染历史。
  void update(PhotoEditTransform next) {
    if (next == _current) return;
    _current = next;
    if (_gestureStart != null) {
      _schedulePreview();
      notifyListeners();
      return;
    }
    if (_cursor < _history.length - 1) {
      _history.removeRange(_cursor + 1, _history.length);
    }
    _history.add(next);
    if (_history.length > maxHistory) {
      _history.removeAt(0);
    } else {
      _cursor++;
    }
    _cursor = _history.length - 1;
    _schedulePreview();
    notifyListeners();
  }

  void undo() {
    if (!canUndo) return;
    _cursor--;
    _current = _history[_cursor];

    _schedulePreview();
    notifyListeners();
  }

  void redo() {
    if (!canRedo) return;
    _cursor++;
    _current = _history[_cursor];

    _schedulePreview();
    notifyListeners();
  }

  void reset() {
    _gestureStart = null;
    _history
      ..clear()
      ..add(const PhotoEditTransform());
    _cursor = 0;
    _current = _history.first;
    _schedulePreview();
    notifyListeners();
  }
}
