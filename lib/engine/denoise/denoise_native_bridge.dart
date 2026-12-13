import 'dart:typed_data';

import 'package:flutter/services.dart';

class DenoiseResult {
  final String outputPath;
  final Uint8List bytes;
  final int width;
  final int height;
  final bool usedVulkan;
  final bool fallback;
  final String modelId;
  final String error;

  DenoiseResult({
    this.outputPath = '',
    Uint8List? bytes,
    this.width = 0,
    this.height = 0,
    this.usedVulkan = false,
    this.fallback = false,
    this.modelId = '',
    this.error = '',
  }) : bytes = bytes ?? Uint8List(0);

  bool get success =>
      (bytes.isNotEmpty || outputPath.isNotEmpty) && error.isEmpty;

  factory DenoiseResult.fromMap(Map<dynamic, dynamic>? map) => DenoiseResult(
    outputPath: map?['outputPath'] as String? ?? '',
    bytes: map?['bytes'] as Uint8List? ?? Uint8List(0),
    width: (map?['width'] as num?)?.toInt() ?? 0,
    height: (map?['height'] as num?)?.toInt() ?? 0,
    usedVulkan: map?['usedVulkan'] as bool? ?? false,
    fallback: map?['isFallback'] as bool? ?? false,
    modelId: map?['modelId'] as String? ?? '',
    error: map?['error'] as String? ?? '',
  );
}

class DenoiseNativeBridge {
  DenoiseNativeBridge._();
  static const _channel = MethodChannel('com.zync.app/denoise');
  static const _events = EventChannel('com.zync.app/denoise_events');

  static Stream<Map<dynamic, dynamic>> get progress => _events
      .receiveBroadcastStream()
      .where((e) => e is Map)
      .map((e) => e as Map<dynamic, dynamic>);

  static Future<bool> isAvailable() async {
    try {
      return await _channel.invokeMethod<bool>('isAvailable') ?? false;
    } catch (_) {
      return false;
    }
  }

  static Future<Map<dynamic, dynamic>> analyzeNoise({
    required Uint8List bytes,
    required String inputType,
    int iso = 0,
  }) async {
    try {
      return await _channel.invokeMethod<Map<dynamic, dynamic>>(
            'analyzeNoise',
            {'bytes': bytes, 'inputType': inputType, 'iso': iso},
          ) ??
          const {};
    } catch (e) {
      return {'error': e.toString()};
    }
  }

  static Future<DenoiseResult> runPreview({
    required Uint8List bytes,
    required String inputType,
    required double strength,
    int maxEdge = 1600,
  }) async {
    try {
      final map = await _channel.invokeMethod<Map<dynamic, dynamic>>(
        'runPreview',
        {
          'bytes': bytes,
          'inputType': inputType,
          'strength': strength,
          'maxEdge': maxEdge,
        },
      );
      return DenoiseResult.fromMap(map);
    } catch (e) {
      return DenoiseResult(error: e.toString());
    }
  }

  static Future<DenoiseResult> runFull({
    required Uint8List bytes,
    required String inputType,
    required double strength,
    int? width,
    int? height,
  }) async {
    try {
      final map = await _channel.invokeMethod<Map<dynamic, dynamic>>(
        'runFull',
        {
          'bytes': bytes,
          'inputType': inputType,
          'strength': strength,
          if (width != null) 'width': width,
          if (height != null) 'height': height,
        },
      );
      return DenoiseResult.fromMap(map);
    } catch (e) {
      return DenoiseResult(error: e.toString());
    }
  }

  static Future<void> cancel() async {
    try {
      await _channel.invokeMethod<void>('cancel');
    } catch (_) {}
  }

  static Future<Uint8List?> encodeJpeg(
    Uint8List rgba,
    int width,
    int height,
    int quality,
  ) => _channel.invokeMethod<Uint8List>('encodeJpeg', {
    'rgba': rgba,
    'width': width,
    'height': height,
    'quality': quality,
  });
}
