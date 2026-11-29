import 'dart:async';

import 'package:flutter/services.dart';

import 'retouch_models.dart';

/// 端侧精修、ML Kit 468 点人脸网格、ONNX 消除与抠图原生通道桥。
///
/// 原生未就绪或桌面/无头测试环境自动降级为安全空返回，不抛出未捕获插件异常。
class RetouchNativeBridge {
  RetouchNativeBridge._();

  static const MethodChannel _channel = MethodChannel('com.zync.app/retouch');
  static const EventChannel _events = EventChannel('com.zync.app/retouch_events');

  static Stream<RetouchDownloadEvent>? _downloadStream;

  static Stream<RetouchDownloadEvent> get downloadEvents {
    _downloadStream ??= _events
        .receiveBroadcastStream()
        .where((e) => e is Map)
        .map((e) => RetouchDownloadEvent.fromMap(e as Map<dynamic, dynamic>));
    return _downloadStream!;
  }

  static Future<bool> isAvailable() async {
    try {
      return await _channel.invokeMethod<bool>('isAvailable') ?? false;
    } catch (_) {
      return false;
    }
  }

  static Future<Map<String, RetouchModelStatus>> getModelsStatus() async {
    try {
      final raw = await _channel.invokeMethod<Map<dynamic, dynamic>>(
        'getModelsStatus',
      );
      if (raw == null) return const {};
      final out = <String, RetouchModelStatus>{};
      raw.forEach((key, val) {
        if (key is String && val is Map) {
          out[key] = RetouchModelStatus.fromMap(val);
        }
      });
      return out;
    } catch (_) {
      return const {};
    }
  }

  static Future<void> downloadModel(String modelId) async {
    await _channel.invokeMethod<Map<dynamic, dynamic>>(
      'downloadModel',
      {'modelId': modelId},
    );
  }

  static Future<void> cancelDownload(String modelId) async {
    try {
      await _channel.invokeMethod<bool>('cancelDownload', {'modelId': modelId});
    } catch (_) {}
  }

  static Future<void> importModel(String modelId, String sourcePath) async {
    await _channel.invokeMethod<Map<dynamic, dynamic>>(
      'importModel',
      {'modelId': modelId, 'sourcePath': sourcePath},
    );
  }

  static Future<bool> deleteModel(String modelId) async {
    try {
      return await _channel.invokeMethod<bool>(
            'deleteModel',
            {'modelId': modelId},
          ) ??
          false;
    } catch (_) {
      return false;
    }
  }

  static Future<RetouchFaceMeshResult> detectFaceMesh(
    Uint8List imageBytes,
  ) async {
    try {
      final raw = await _channel.invokeMethod<Map<dynamic, dynamic>>(
        'detectFaceMesh',
        {'imageBytes': imageBytes},
      ).timeout(const Duration(seconds: 15));
      return RetouchFaceMeshResult.fromMap(raw);
    } catch (e) {
      return RetouchFaceMeshResult(error: e.toString());
    }
  }

  static Future<String?> runMatting({
    required String modelId,
    required Uint8List imageBytes,
    String? outMaskPath,
  }) async {
    final res = await _channel.invokeMethod<Map<dynamic, dynamic>>(
      'runMatting',
      {
        'modelId': modelId,
        'imageBytes': imageBytes,
        if (outMaskPath != null) 'outMaskPath': outMaskPath,
      },
    ).timeout(const Duration(seconds: 60));
    return res?['maskPath'] as String?;
  }

  static Future<Uint8List?> applyRetouch({
    required Uint8List imageBytes,
    required RetouchState state,
    RetouchFaceMeshResult? faceMesh,
    int jpegQuality = 95,
  }) async {
    if (!state.isActive) return imageBytes;
    try {
      return await _channel.invokeMethod<Uint8List>(
        'applyRetouch',
        {
          'imageBytes': imageBytes,
          'state': state.toMap(),
          'faceMesh': faceMesh?.toMap(),
          'jpegQuality': jpegQuality,
        },
      ).timeout(const Duration(seconds: 45));
    } catch (_) {
      return null;
    }
  }
}
