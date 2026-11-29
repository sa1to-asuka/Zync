import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';

import 'retouch_models.dart';
import 'retouch_native_bridge.dart';

/// 端侧 AI 模型全局状态管理器：
/// - 点击「按需下载」毫秒级切入 connecting 状态，不卡 UI；
/// - 统一监听原生下载进度、速度与状态并广播给面板和弹窗；
/// - 非 Android 或测试环境安全降级。
class RetouchModelManager extends ChangeNotifier {
  RetouchModelManager._();

  static final RetouchModelManager instance = RetouchModelManager._();

  Map<String, RetouchModelStatus> _models = const {};
  final Map<String, RetouchDownloadEvent> _downloads = {};
  StreamSubscription<RetouchDownloadEvent>? _sub;
  bool _initialized = false;
  void Function(String modelId, String message)? onErrorToast;

  Map<String, RetouchModelStatus> get models => _models;
  Map<String, RetouchDownloadEvent> get downloads => _downloads;

  bool isReady(String modelId) => _models[modelId]?.downloaded ?? false;

  RetouchDownloadEvent? downloadFor(String modelId) => _downloads[modelId];

  bool isDownloading(String modelId) => _downloads[modelId]?.isActive ?? false;

  Future<void> ensureInitialized() async {
    if (!Platform.isAndroid) return;
    if (!_initialized) {
      final ok = await RetouchNativeBridge.isAvailable();
      if (!ok) return;
      _initialized = true;
      _sub ??= RetouchNativeBridge.downloadEvents.listen(_handleEvent);
    }
    await refresh();
  }

  Future<void> refresh() async {
    if (!Platform.isAndroid) return;
    final status = await RetouchNativeBridge.getModelsStatus();
    if (status.isNotEmpty) {
      _models = status;
      notifyListeners();
    }
  }

  void _handleEvent(RetouchDownloadEvent ev) {
    _downloads[ev.modelId] = ev;
    if (ev.status == 'completed' ||
        ev.status == 'cancelled' ||
        ev.status == 'error') {
      if (ev.status == 'error' && ev.error.isNotEmpty) {
        onErrorToast?.call(ev.modelId, ev.error);
      }
      refresh();
    }
    notifyListeners();
  }

  Future<void> startDownload(String modelId) async {
    await ensureInitialized();
    final spec = RetouchModelId.fromId(modelId);
    _downloads[modelId] = RetouchDownloadEvent(
      modelId: modelId,
      status: 'connecting',
      progress: 0.0,
      downloadedBytes: 0,
      totalBytes: _models[modelId]?.expectedBytes ??
          ((double.tryParse(spec?.approxSizeMb ?? '0') ?? 0) * 1024 * 1024)
              .round(),
    );
    notifyListeners();
    try {
      await RetouchNativeBridge.downloadModel(modelId);
    } catch (e) {
      _downloads[modelId] = RetouchDownloadEvent(
        modelId: modelId,
        status: 'error',
        progress: 0.0,
        downloadedBytes: 0,
        totalBytes: 0,
        error: '$e',
      );
      onErrorToast?.call(modelId, '$e');
      notifyListeners();
    }
  }

  Future<void> cancelDownload(String modelId) async {
    await RetouchNativeBridge.cancelDownload(modelId);
    _downloads.remove(modelId);
    notifyListeners();
  }

  Future<void> importModel(String modelId, String sourcePath) async {
    await RetouchNativeBridge.importModel(modelId, sourcePath);
    await refresh();
  }

  Future<void> deleteModel(String modelId) async {
    await RetouchNativeBridge.deleteModel(modelId);
    _downloads.remove(modelId);
    await refresh();
  }
}
