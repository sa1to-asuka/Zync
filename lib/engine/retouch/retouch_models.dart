import 'dart:convert';
import 'dart:ui' show Offset, Rect;

/// 端侧 AI 模型标识符（按需下载至私有目录，绝不打包进 APK）。
enum RetouchModelId {
  modnet(
    'modnet',
    'MODNet 人像抠图',
    '24.7',
    'Apache-2.0',
    'onnx-community/modnet-webnn',
    'onnx/model.onnx',
  ),
  lamaFast(
    'lama_fast',
    'LaMa AI 去路人',
    '174.3',
    'Apache-2.0',
    'T8RIN/imagetoolbox-models',
    'onnx/inpaint/lama/LaMa_512_FAST.onnx',
  ),
  birefnetTiny(
    'birefnet_tiny',
    'BiRefNet 高精抠图',
    '109.2',
    'MIT',
    'onnx-community/BiRefNet_lite-ONNX',
    'onnx/model_fp16.onnx',
  );

  final String id;
  final String displayName;
  final String approxSizeMb;
  final String license;
  final String repoSlug;
  final String repoRelPath;

  const RetouchModelId(
    this.id,
    this.displayName,
    this.approxSizeMb,
    this.license,
    this.repoSlug,
    this.repoRelPath,
  );

  static RetouchModelId? fromId(String id) {
    for (final m in values) {
      if (m.id == id) return m;
    }
    return null;
  }
}

/// 端侧模型多镜像下载配置（国内阿里云 ModelScope 优先 -> hf-mirror -> huggingface）。
class RetouchModelCatalog {
  RetouchModelCatalog._();

  static const String modelScopeBase = 'https://www.modelscope.cn/models/';
  static const String hfMirrorBase = 'https://hf-mirror.com/';
  static const String huggingFaceBase = 'https://huggingface.co/';

  static List<String> mirrorUrlsFor(RetouchModelId model) {
    if (model == RetouchModelId.lamaFast) {
      return [
        '$hfMirrorBase${model.repoSlug}/resolve/main/${model.repoRelPath}',
        '$huggingFaceBase${model.repoSlug}/resolve/main/${model.repoRelPath}',
      ];
    }
    return [
      '$modelScopeBase${model.repoSlug}/resolve/master/${model.repoRelPath}',
      '$hfMirrorBase${model.repoSlug}/resolve/main/${model.repoRelPath}',
      '$huggingFaceBase${model.repoSlug}/resolve/main/${model.repoRelPath}',
    ];
  }
}

/// 模型本地状态。
class RetouchModelStatus {
  final String id;
  final bool downloaded;
  final int sizeBytes;
  final int expectedBytes;
  final String license;
  final String path;

  const RetouchModelStatus({
    required this.id,
    required this.downloaded,
    required this.sizeBytes,
    required this.expectedBytes,
    required this.license,
    required this.path,
  });

  factory RetouchModelStatus.fromMap(Map<dynamic, dynamic> map) =>
      RetouchModelStatus(
        id: map['id'] as String? ?? '',
        downloaded: map['downloaded'] as bool? ?? false,
        sizeBytes: (map['sizeBytes'] as num?)?.toInt() ?? 0,
        expectedBytes: (map['expectedBytes'] as num?)?.toInt() ?? 0,
        license: map['license'] as String? ?? '',
        path: map['path'] as String? ?? '',
      );
}

/// 模型下载事件（含瞬时下载速度 speedBytesPerSec）。
class RetouchDownloadEvent {
  final String modelId;
  final String status; // connecting / downloading / completed / cancelled / error
  final double progress;
  final int downloadedBytes;
  final int totalBytes;
  final int speedBytesPerSec;
  final String mirror;
  final String error;

  const RetouchDownloadEvent({
    required this.modelId,
    required this.status,
    required this.progress,
    required this.downloadedBytes,
    required this.totalBytes,
    this.speedBytesPerSec = 0,
    this.mirror = '',
    this.error = '',
  });

  bool get isActive => status == 'connecting' || status == 'downloading';

  String get speedLabel {
    if (speedBytesPerSec <= 0) return '';
    if (speedBytesPerSec >= 1024 * 1024) {
      return '${(speedBytesPerSec / (1024 * 1024)).toStringAsFixed(1)} MB/s';
    }
    return '${(speedBytesPerSec / 1024).round()} KB/s';
  }

  factory RetouchDownloadEvent.fromMap(Map<dynamic, dynamic> map) =>
      RetouchDownloadEvent(
        modelId: map['modelId'] as String? ?? '',
        status: map['status'] as String? ?? '',
        progress: (map['progress'] as num?)?.toDouble() ?? 0.0,
        downloadedBytes: (map['downloadedBytes'] as num?)?.toInt() ?? 0,
        totalBytes: (map['totalBytes'] as num?)?.toInt() ?? 0,
        speedBytesPerSec: (map['speedBytesPerSec'] as num?)?.toInt() ?? 0,
        mirror: map['mirror'] as String? ?? '',
        error: map['error'] as String? ?? '',
      );
}

/// ML Kit 468 点单张人脸关键区摘要（全部坐标归一化至 `[0..1]`）。
class RetouchDetectedFace {
  final List<double> bbox; // [x0, y0, x1, y1]
  final List<double> center; // [cx, cy]
  final List<double> leftEye; // [cx, cy, r]
  final List<double> rightEye; // [cx, cy, r]
  final List<double> underEyeLeft;
  final List<double> underEyeRight;
  final List<double> faceContour;
  final List<double> browPolyLeft;
  final List<double> browPolyRight;
  final List<double> eyePolyLeft;
  final List<double> eyePolyRight;
  final List<double> nasolabialLeft;
  final List<double> nasolabialRight;
  final List<double> outerLipPoly;
  final List<double> teethPoly;
  final List<double> jawLeft;
  final List<double> jawRight;
  final List<double> chinTip; // [x, y]
  final List<double> foreheadTop; // [x, y]
  final List<double> noseWingLeft; // [x, y]
  final List<double> noseWingRight; // [x, y]
  final List<double> noseBridge; // [x, y]

  const RetouchDetectedFace({
    required this.bbox,
    required this.center,
    this.leftEye = const [],
    this.rightEye = const [],
    this.underEyeLeft = const [],
    this.underEyeRight = const [],
    this.faceContour = const [],
    this.browPolyLeft = const [],
    this.browPolyRight = const [],
    this.eyePolyLeft = const [],
    this.eyePolyRight = const [],
    this.nasolabialLeft = const [],
    this.nasolabialRight = const [],
    this.outerLipPoly = const [],
    this.teethPoly = const [],
    this.jawLeft = const [],
    this.jawRight = const [],
    this.chinTip = const [],
    this.foreheadTop = const [],
    this.noseWingLeft = const [],
    this.noseWingRight = const [],
    this.noseBridge = const [],
  });

  Rect? get bounds {
    if (bbox.length != 4 || bbox.any((value) => !value.isFinite)) return null;
    final rect = Rect.fromLTRB(bbox[0], bbox[1], bbox[2], bbox[3]);
    return rect.isEmpty ? null : rect;
  }

  Map<String, dynamic> toMap() => {
    'bbox': bbox,
    'center': center,
    'leftEye': leftEye,
    'rightEye': rightEye,
    'underEyeLeft': underEyeLeft,
    'underEyeRight': underEyeRight,
    'faceContour': faceContour,
    'browPolyLeft': browPolyLeft,
    'browPolyRight': browPolyRight,
    'eyePolyLeft': eyePolyLeft,
    'eyePolyRight': eyePolyRight,
    'nasolabialLeft': nasolabialLeft,
    'nasolabialRight': nasolabialRight,
    'outerLipPoly': outerLipPoly,
    'teethPoly': teethPoly,
    'jawLeft': jawLeft,
    'jawRight': jawRight,
    'chinTip': chinTip,
    'foreheadTop': foreheadTop,
    'noseWingLeft': noseWingLeft,
    'noseWingRight': noseWingRight,
    'noseBridge': noseBridge,
  };

  factory RetouchDetectedFace.fromMap(Map<dynamic, dynamic> map) {
    List<double> numList(String k) =>
        (map[k] as List<dynamic>?)
            ?.map((e) => (e as num).toDouble())
            .toList() ??
        const [];
    return RetouchDetectedFace(
      bbox: numList('bbox'),
      center: numList('center'),
      leftEye: numList('leftEye'),
      rightEye: numList('rightEye'),
      underEyeLeft: numList('underEyeLeft'),
      underEyeRight: numList('underEyeRight'),
      faceContour: numList('faceContour'),
      browPolyLeft: numList('browPolyLeft'),
      browPolyRight: numList('browPolyRight'),
      eyePolyLeft: numList('eyePolyLeft'),
      eyePolyRight: numList('eyePolyRight'),
      nasolabialLeft: numList('nasolabialLeft'),
      nasolabialRight: numList('nasolabialRight'),
      outerLipPoly: numList('outerLipPoly'),
      teethPoly: numList('teethPoly'),
      jawLeft: numList('jawLeft'),
      jawRight: numList('jawRight'),
      chinTip: numList('chinTip'),
      foreheadTop: numList('foreheadTop'),
      noseWingLeft: numList('noseWingLeft'),
      noseWingRight: numList('noseWingRight'),
      noseBridge: numList('noseBridge'),
    );
  }
}

/// 单张照片的 468 点人脸网格检测结果。
class RetouchFaceMeshResult {
  final List<RetouchDetectedFace> faces;
  final String error;

  const RetouchFaceMeshResult({
    this.faces = const [],
    this.error = '',
  });

  bool get hasFaces => faces.isNotEmpty;

  /// Select by normalized position, since the detector can reorder faces after a rescan.
  RetouchFaceMeshResult forPortraitTarget(Rect? target) {
    if (target == null) return this;
    double score(Rect candidate) {
      final overlap = candidate.intersect(target);
      if (overlap.isEmpty) return 0;
      final intersection = overlap.width * overlap.height;
      return intersection /
          (candidate.width * candidate.height + target.width * target.height - intersection);
    }

    final matches = [
      for (final face in faces)
        if (face.bounds case final bounds?) (face: face, score: score(bounds)),
    ]..sort((a, b) => b.score.compareTo(a.score));
    if (matches.isEmpty || matches.first.score < .35 ||
        (matches.length > 1 && matches.first.score - matches[1].score < .12)) {
      return RetouchFaceMeshResult(error: error);
    }
    return RetouchFaceMeshResult(faces: [matches.first.face], error: error);
  }

  Map<String, dynamic> toMap() => {
        'faces': [for (final f in faces) f.toMap()],
      };

  factory RetouchFaceMeshResult.fromMap(Map<dynamic, dynamic>? map) {
    if (map == null) return const RetouchFaceMeshResult();
    final rawFaces = map['faces'] as List<dynamic>? ?? const [];
    return RetouchFaceMeshResult(
      faces: [
        for (final f in rawFaces)
          if (f is Map) RetouchDetectedFace.fromMap(f),
      ],
      error: map['error'] as String? ?? '',
    );
  }
}

/// 液化工具模式。
enum LiquifyToolMode { push, pinch, bloat }

/// 液化单次手势操作（坐标归一化至 `[0..1]`）。
class LiquifyStroke {
  final LiquifyToolMode mode;
  final double startX;
  final double startY;
  final double endX;
  final double endY;
  final double radiusNorm;
  final double strength;

  const LiquifyStroke({
    required this.mode,
    required this.startX,
    required this.startY,
    required this.endX,
    required this.endY,
    required this.radiusNorm,
    required this.strength,
  });

  Map<String, dynamic> toMap() => {
        'mode': mode.name,
        'startX': startX,
        'startY': startY,
        'endX': endX,
        'endY': endY,
        'radiusNorm': radiusNorm,
        'strength': strength,
      };

  factory LiquifyStroke.fromMap(Map<String, dynamic> map) => LiquifyStroke(
        mode: LiquifyToolMode.values.firstWhere(
          (e) => e.name == map['mode'],
          orElse: () => LiquifyToolMode.push,
        ),
        startX: (map['startX'] as num?)?.toDouble() ?? 0.5,
        startY: (map['startY'] as num?)?.toDouble() ?? 0.5,
        endX: (map['endX'] as num?)?.toDouble() ?? 0.5,
        endY: (map['endY'] as num?)?.toDouble() ?? 0.5,
        radiusNorm: (map['radiusNorm'] as num?)?.toDouble() ?? 0.12,
        strength: (map['strength'] as num?)?.toDouble() ?? 0.5,
      );

  @override
  bool operator ==(Object other) =>
      other is LiquifyStroke &&
      other.mode == mode &&
      other.startX == startX &&
      other.startY == startY &&
      other.endX == endX &&
      other.endY == endY &&
      other.radiusNorm == radiusNorm &&
      other.strength == strength;

  @override
  int get hashCode =>
      Object.hash(mode, startX, startY, endX, endY, radiusNorm, strength);
}

/// 消除引擎类型。
enum EraseEngine { fastTelea, aiLama }

/// 消除选区绘制方式（画笔涂抹 / 套索圈选）。
enum EraseSelectionMode { brush, lasso }

/// 单笔消除涂抹记录（点序列按 `[x0, y0, x1, y1, ...]` 归一化保存）。
class EraseStrokeOp {
  final String id;
  final EraseEngine engine;
  final List<double> points;
  final double brushRadiusNorm;
  final bool isLasso;

  const EraseStrokeOp({
    required this.id,
    required this.engine,
    required this.points,
    required this.brushRadiusNorm,
    this.isLasso = false,
  });

  List<Offset> toOffsets() {
    final out = <Offset>[];
    for (var i = 0; i + 1 < points.length; i += 2) {
      out.add(Offset(points[i], points[i + 1]));
    }
    return out;
  }

  Map<String, dynamic> toMap() => {
        'id': id,
        'engine': engine.name,
        'points': points,
        'brushRadiusNorm': brushRadiusNorm,
        'isLasso': isLasso,
      };

  factory EraseStrokeOp.fromMap(Map<String, dynamic> map) => EraseStrokeOp(
        id: map['id'] as String? ?? '',
        engine: EraseEngine.values.firstWhere(
          (e) => e.name == map['engine'],
          orElse: () => EraseEngine.fastTelea,
        ),
        points: (map['points'] as List<dynamic>?)
                ?.map((e) => (e as num).toDouble())
                .toList() ??
            const [],
        brushRadiusNorm: (map['brushRadiusNorm'] as num?)?.toDouble() ?? 0.03,
        isLasso: map['isLasso'] as bool? ?? false,
      );

  @override
  bool operator ==(Object other) {
    if (other is! EraseStrokeOp) return false;
    if (other.id != id ||
        other.engine != engine ||
        other.brushRadiusNorm != brushRadiusNorm ||
        other.isLasso != isLasso ||
        other.points.length != points.length) {
      return false;
    }
    for (var i = 0; i < points.length; i++) {
      if (other.points[i] != points[i]) return false;
    }
    return true;
  }

  @override
  int get hashCode => Object.hash(
      id, engine, brushRadiusNorm, isLasso, Object.hashAll(points));
}

/// A correction to the face mask, separate from the pixel-healing brush.
class SkinMaskStroke {
  SkinMaskStroke({
    required Iterable<Offset> points,
    required this.radius,
    required this.restores,
    this.geometry = '',
  }) : points = List.unmodifiable(points);

  final List<Offset> points;
  final double radius;
  final bool restores;
  final String geometry;

  Map<String, Object> toMap() => {
    'points': [for (final p in points) ...[p.dx, p.dy]],
    'radius': radius,
    'restores': restores,
    'geometry': geometry,
  };

  factory SkinMaskStroke.fromMap(Map<String, dynamic> map) {
    final values = map['points'] as List? ?? const [];
    return SkinMaskStroke(
      points: [
        for (var i = 0; i + 1 < values.length; i += 2)
          if (values[i] is num && values[i + 1] is num)
            Offset((values[i] as num).toDouble(), (values[i + 1] as num).toDouble()),
      ],
      radius: (map['radius'] as num?)?.toDouble() ?? .03,
      restores: map['restores'] == true,
      geometry: map['geometry'] as String? ?? '',
    );
  }

  @override
  bool operator ==(Object other) {
    if (other is! SkinMaskStroke || radius != other.radius ||
        restores != other.restores || geometry != other.geometry ||
        points.length != other.points.length) {
      return false;
    }
    for (var i = 0; i < points.length; i++) {
      if (points[i] != other.points[i]) return false;
    }
    return true;
  }

  @override
  int get hashCode => Object.hash(radius, restores, geometry, Object.hashAll(points));
}

/// 主体抠图背景模式。
enum MatteBgMode { bokeh, solidWhite, solidGray, solidBlue, transparent }

/// 精修与消除子面板工具切换。
enum RetouchSubTool { portrait, erase, liquify, matte }

/// 人像精修滑杆分类分组。
enum PortraitRetouchCategory { skin, feature, sculpt }

/// 一键人像预设方案（保留原图像素，仅驱动 14 项无损滑杆）。
enum RetouchPortraitPreset {
  reset,
  naturalTexture,
  coolPorcelain,
  sculptedCamera,
  menClean,
}

/// 不可变精修状态快照（不持有位图，仅存参数与外部 mask 文件路径）。
class RetouchState {
  final double portraitIntensity;
  final Rect? portraitTarget;
  final List<SkinMaskStroke> skinMaskStrokes;

  // 美肤匀净
  final double skinSmooth;
  final double blemishFade;
  final double skinWhiten;
  final double skinRosy;
  final double shineReduction;
  final double denoise;

  // 五官精雕
  final double darkCircle;
  final double nasolabial;
  final double eyeBrighten;
  final double teethWhiten;
  final double lipEnhance;

  // 骨相美型
  final double faceSlim;
  final double chinShrink;
  final double eyeEnlarge;
  final double noseSlim;

  // 消除与液化
  final List<EraseStrokeOp> eraseOps;
  final List<LiquifyStroke> liquifyStrokes;

  // 抠图与景深
  final String? matteMaskPath;
  final String? matteModelId;
  final double bokehStrength;
  final double subjectExposure;
  final double bgExposure;
  final MatteBgMode bgMode;

  const RetouchState({
    this.portraitIntensity = 1.0,
    this.portraitTarget,
    this.skinMaskStrokes = const [],
    this.skinSmooth = 0.0,
    this.blemishFade = 0.0,
    this.skinWhiten = 0.0,
    this.skinRosy = 0.0,
    this.shineReduction = 0.0,
    this.denoise = 0.0,
    this.darkCircle = 0.0,
    this.nasolabial = 0.0,
    this.eyeBrighten = 0.0,
    this.teethWhiten = 0.0,
    this.lipEnhance = 0.0,
    this.faceSlim = 0.0,
    this.chinShrink = 0.0,
    this.eyeEnlarge = 0.0,
    this.noseSlim = 0.0,
    this.eraseOps = const [],
    this.liquifyStrokes = const [],
    this.matteMaskPath,
    this.matteModelId,
    this.bokehStrength = 0.0,
    this.subjectExposure = 0.0,
    this.bgExposure = 0.0,
    this.bgMode = MatteBgMode.bokeh,
  });

  static const RetouchState empty = RetouchState();

  bool get hasMatteEffects =>
      matteMaskPath != null &&
      matteMaskPath!.isNotEmpty &&
      (bokehStrength > 0.01 ||
          subjectExposure.abs() > 0.01 ||
          bgExposure.abs() > 0.01 ||
          bgMode != MatteBgMode.bokeh);

  bool get isPortraitActive =>
      skinSmooth > 0.01 ||
      blemishFade > 0.01 ||
      skinWhiten > 0.01 ||
      skinRosy > 0.01 ||
      shineReduction > 0.01 ||
      denoise > 0.01 ||
      darkCircle > 0.01 ||
      nasolabial > 0.01 ||
      eyeBrighten > 0.01 ||
      teethWhiten > 0.01 ||
      lipEnhance > 0.01 ||
      faceSlim > 0.01 ||
      chinShrink > 0.01 ||
      eyeEnlarge > 0.01 ||
      noseSlim > 0.01;

  bool get isActive =>
      (portraitIntensity > 0.01 && isPortraitActive) ||
      eraseOps.isNotEmpty ||
      liquifyStrokes.isNotEmpty ||
      hasMatteEffects;

  /// 应用一键人像预设（仅更新人像参数，保留消除/液化/抠图结果）。
  RetouchState applyPortraitPreset(RetouchPortraitPreset preset) {
    return switch (preset) {
      RetouchPortraitPreset.reset => copyWith(
          blemishFade: 0,
          skinSmooth: 0,
          skinWhiten: 0,
          skinRosy: 0,
          shineReduction: 0,
          denoise: 0,
          darkCircle: 0,
          nasolabial: 0,
          eyeBrighten: 0,
          teethWhiten: 0,
          lipEnhance: 0,
          faceSlim: 0,
          chinShrink: 0,
          eyeEnlarge: 0,
          noseSlim: 0,
        ),
      RetouchPortraitPreset.naturalTexture => copyWith(
          blemishFade: 0.36,
          skinSmooth: 0.35,
          skinWhiten: 0.12,
          skinRosy: 0.18,
          shineReduction: 0.30,
          denoise: 0.20,
          darkCircle: 0.45,
          nasolabial: 0.25,
          eyeBrighten: 0.30,
          teethWhiten: 0.25,
          lipEnhance: 0.20,
          faceSlim: 0,
          chinShrink: 0,
          eyeEnlarge: 0,
          noseSlim: 0,
        ),
      RetouchPortraitPreset.coolPorcelain => copyWith(
          blemishFade: 0.4,
          skinSmooth: 0.55,
          skinWhiten: 0.48,
          skinRosy: 0.28,
          shineReduction: 0.40,
          denoise: 0.25,
          darkCircle: 0.60,
          nasolabial: 0.35,
          eyeBrighten: 0.45,
          teethWhiten: 0.40,
          lipEnhance: 0.35,
          faceSlim: 0.32,
          chinShrink: 0.22,
          eyeEnlarge: 0.20,
          noseSlim: 0.18,
        ),
      RetouchPortraitPreset.sculptedCamera => copyWith(
          blemishFade: 0.28,
          skinSmooth: 0.45,
          skinWhiten: 0.24,
          skinRosy: 0.25,
          shineReduction: 0.45,
          denoise: 0.20,
          darkCircle: 0.55,
          nasolabial: 0.40,
          eyeBrighten: 0.50,
          teethWhiten: 0.35,
          lipEnhance: 0.30,
          faceSlim: 0.52,
          chinShrink: 0.38,
          eyeEnlarge: 0.32,
          noseSlim: 0.36,
        ),
      RetouchPortraitPreset.menClean => copyWith(
          blemishFade: 0.32,
          skinSmooth: 0.22,
          skinWhiten: 0.05,
          skinRosy: 0.05,
          shineReduction: 0.55,
          denoise: 0.30,
          darkCircle: 0.40,
          nasolabial: 0.15,
          eyeBrighten: 0.28,
          teethWhiten: 0.25,
          lipEnhance: 0.05,
          faceSlim: 0.15,
          chinShrink: 0.08,
          eyeEnlarge: 0.0,
          noseSlim: 0.08,
        ),
    };
  }

  RetouchState copyWith({
    double? portraitIntensity,
    Rect? portraitTarget,
    bool clearPortraitTarget = false,
    List<SkinMaskStroke>? skinMaskStrokes,
    double? blemishFade,
    double? skinSmooth,
    double? skinWhiten,
    double? skinRosy,
    double? shineReduction,
    double? denoise,
    double? darkCircle,
    double? nasolabial,
    double? eyeBrighten,
    double? teethWhiten,
    double? lipEnhance,
    double? faceSlim,
    double? chinShrink,
    double? eyeEnlarge,
    double? noseSlim,
    List<EraseStrokeOp>? eraseOps,
    List<LiquifyStroke>? liquifyStrokes,
    String? matteMaskPath,
    bool clearMatteMask = false,
    String? matteModelId,
    double? bokehStrength,
    double? subjectExposure,
    double? bgExposure,
    MatteBgMode? bgMode,
  }) =>
      RetouchState(
        portraitIntensity: portraitIntensity ?? this.portraitIntensity,
        portraitTarget: clearPortraitTarget ? null : (portraitTarget ?? this.portraitTarget),
        skinMaskStrokes: skinMaskStrokes ?? this.skinMaskStrokes,
        blemishFade: blemishFade ?? this.blemishFade,
        skinSmooth: skinSmooth ?? this.skinSmooth,
        skinWhiten: skinWhiten ?? this.skinWhiten,
        skinRosy: skinRosy ?? this.skinRosy,
        shineReduction: shineReduction ?? this.shineReduction,
        denoise: denoise ?? this.denoise,
        darkCircle: darkCircle ?? this.darkCircle,
        nasolabial: nasolabial ?? this.nasolabial,
        eyeBrighten: eyeBrighten ?? this.eyeBrighten,
        teethWhiten: teethWhiten ?? this.teethWhiten,
        lipEnhance: lipEnhance ?? this.lipEnhance,
        faceSlim: faceSlim ?? this.faceSlim,
        chinShrink: chinShrink ?? this.chinShrink,
        eyeEnlarge: eyeEnlarge ?? this.eyeEnlarge,
        noseSlim: noseSlim ?? this.noseSlim,
        eraseOps: eraseOps ?? this.eraseOps,
        liquifyStrokes: liquifyStrokes ?? this.liquifyStrokes,
        matteMaskPath:
            clearMatteMask ? null : (matteMaskPath ?? this.matteMaskPath),
        matteModelId:
            clearMatteMask ? null : (matteModelId ?? this.matteModelId),
        bokehStrength: bokehStrength ?? this.bokehStrength,
        subjectExposure: subjectExposure ?? this.subjectExposure,
        bgExposure: bgExposure ?? this.bgExposure,
        bgMode: bgMode ?? this.bgMode,
      );

  Map<String, dynamic> toMap() => {
        'portraitIntensity': portraitIntensity,
        if (portraitTarget case final target?)
          'portraitTarget': [target.left, target.top, target.right, target.bottom],
        'skinMaskStrokes': [for (final stroke in skinMaskStrokes) stroke.toMap()],
        'blemishFade': blemishFade,
        'skinSmooth': skinSmooth,
        'skinWhiten': skinWhiten,
        'skinRosy': skinRosy,
        'shineReduction': shineReduction,
        'denoise': denoise,
        'darkCircle': darkCircle,
        'nasolabial': nasolabial,
        'eyeBrighten': eyeBrighten,
        'teethWhiten': teethWhiten,
        'lipEnhance': lipEnhance,
        'faceSlim': faceSlim,
        'chinShrink': chinShrink,
        'eyeEnlarge': eyeEnlarge,
        'noseSlim': noseSlim,
        'eraseOps': [for (final op in eraseOps) op.toMap()],
        'liquifyStrokes': [for (final s in liquifyStrokes) s.toMap()],
        'matteMaskPath': matteMaskPath,
        'matteModelId': matteModelId,
        'bokehStrength': bokehStrength,
        'subjectExposure': subjectExposure,
        'bgExposure': bgExposure,
        'bgMode': bgMode.name,
      };

  RetouchState forSkinGeometry(String geometry) {
    final active = skinMaskStrokes.where((stroke) => stroke.geometry == geometry).toList();
    return active.length == skinMaskStrokes.length
        ? this
        : copyWith(skinMaskStrokes: active);
  }

  String toJsonString() => jsonEncode(toMap());

  factory RetouchState.fromMap(Map<String, dynamic> map) => RetouchState(
        portraitIntensity: (map['portraitIntensity'] as num?)?.toDouble() ?? 1.0,
        portraitTarget: switch (map['portraitTarget']) {
          [num left, num top, num right, num bottom] => Rect.fromLTRB(
              left.toDouble(), top.toDouble(), right.toDouble(), bottom.toDouble(),
            ),
          _ => null,
        },
        skinMaskStrokes: [
          for (final item in map['skinMaskStrokes'] as List? ?? const [])
            if (item is Map<String, dynamic>) SkinMaskStroke.fromMap(item),
        ],
        blemishFade: (map['blemishFade'] as num?)?.toDouble() ?? 0.0,
        skinSmooth: (map['skinSmooth'] as num?)?.toDouble() ?? 0.0,
        skinWhiten: (map['skinWhiten'] as num?)?.toDouble() ?? 0.0,
        skinRosy: (map['skinRosy'] as num?)?.toDouble() ?? 0.0,
        shineReduction: (map['shineReduction'] as num?)?.toDouble() ?? 0.0,
        denoise: (map['denoise'] as num?)?.toDouble() ?? 0.0,
        darkCircle: (map['darkCircle'] as num?)?.toDouble() ?? 0.0,
        nasolabial: (map['nasolabial'] as num?)?.toDouble() ?? 0.0,
        eyeBrighten: (map['eyeBrighten'] as num?)?.toDouble() ?? 0.0,
        teethWhiten: (map['teethWhiten'] as num?)?.toDouble() ?? 0.0,
        lipEnhance: (map['lipEnhance'] as num?)?.toDouble() ?? 0.0,
        faceSlim: (map['faceSlim'] as num?)?.toDouble() ?? 0.0,
        chinShrink: (map['chinShrink'] as num?)?.toDouble() ?? 0.0,
        eyeEnlarge: (map['eyeEnlarge'] as num?)?.toDouble() ?? 0.0,
        noseSlim: (map['noseSlim'] as num?)?.toDouble() ?? 0.0,
        eraseOps: (map['eraseOps'] as List<dynamic>?)
                ?.whereType<Map<String, dynamic>>()
                .map(EraseStrokeOp.fromMap)
                .toList() ??
            const [],
        liquifyStrokes: (map['liquifyStrokes'] as List<dynamic>?)
                ?.whereType<Map<String, dynamic>>()
                .map(LiquifyStroke.fromMap)
                .toList() ??
            const [],
        matteMaskPath: map['matteMaskPath'] as String?,
        matteModelId: map['matteModelId'] as String?,
        bokehStrength: (map['bokehStrength'] as num?)?.toDouble() ?? 0.0,
        subjectExposure: (map['subjectExposure'] as num?)?.toDouble() ?? 0.0,
        bgExposure: (map['bgExposure'] as num?)?.toDouble() ?? 0.0,
        bgMode: MatteBgMode.values.firstWhere(
          (e) => e.name == map['bgMode'],
          orElse: () => MatteBgMode.bokeh,
        ),
      );

  @override
  bool operator ==(Object other) {
    if (other is! RetouchState) return false;
    if (other.portraitIntensity != portraitIntensity ||
        other.portraitTarget != portraitTarget ||
        other.skinMaskStrokes.length != skinMaskStrokes.length ||
        other.blemishFade != blemishFade ||
        other.skinSmooth != skinSmooth ||
        other.skinWhiten != skinWhiten ||
        other.skinRosy != skinRosy ||
        other.shineReduction != shineReduction ||
        other.denoise != denoise ||
        other.darkCircle != darkCircle ||
        other.nasolabial != nasolabial ||
        other.eyeBrighten != eyeBrighten ||
        other.teethWhiten != teethWhiten ||
        other.lipEnhance != lipEnhance ||
        other.faceSlim != faceSlim ||
        other.chinShrink != chinShrink ||
        other.eyeEnlarge != eyeEnlarge ||
        other.noseSlim != noseSlim ||
        other.matteMaskPath != matteMaskPath ||
        other.matteModelId != matteModelId ||
        other.bokehStrength != bokehStrength ||
        other.subjectExposure != subjectExposure ||
        other.bgExposure != bgExposure ||
        other.bgMode != bgMode ||
        other.eraseOps.length != eraseOps.length ||
        other.liquifyStrokes.length != liquifyStrokes.length) {
      return false;
    }
    for (var i = 0; i < skinMaskStrokes.length; i++) {
      if (other.skinMaskStrokes[i] != skinMaskStrokes[i]) return false;
    }
    for (var i = 0; i < eraseOps.length; i++) {
      if (other.eraseOps[i] != eraseOps[i]) return false;
    }
    for (var i = 0; i < liquifyStrokes.length; i++) {
      if (other.liquifyStrokes[i] != liquifyStrokes[i]) return false;
    }
    return true;
  }

  @override
  int get hashCode => Object.hashAll([
        portraitIntensity,
        portraitTarget,
        Object.hashAll(skinMaskStrokes),
        blemishFade,
        skinSmooth,
        skinWhiten,
        skinRosy,
        shineReduction,
        denoise,
        darkCircle,
        nasolabial,
        eyeBrighten,
        teethWhiten,
        lipEnhance,
        faceSlim,
        chinShrink,
        eyeEnlarge,
        noseSlim,
        matteMaskPath,
        matteModelId,
        bokehStrength,
        subjectExposure,
        bgExposure,
        bgMode,
        ...eraseOps,
        ...liquifyStrokes,
      ]);
}

/// 轻量精修撤销/重做历史栈（上限 30 步）。
class RetouchHistory {
  static const int maxSteps = 30;
  final List<RetouchState> _stack = <RetouchState>[RetouchState.empty];
  int _cursor = 0;
  RetouchState? _preview;

  RetouchState get current => _preview ?? _stack[_cursor];
  bool get canUndo => _cursor > 0;
  bool get canRedo => _cursor < _stack.length - 1;

  void commit(RetouchState next) {
    _preview = null;
    if (next == current) return;
    if (_cursor < _stack.length - 1) {
      _stack.removeRange(_cursor + 1, _stack.length);
    }
    _stack.add(next);
    if (_stack.length > maxSteps) {
      _stack.removeAt(0);
    }
    _cursor = _stack.length - 1;
  }

  void updatePreview(RetouchState next) {
    _preview = next;
  }

  bool commitPreview() {
    final preview = _preview;
    if (preview == null) return false;
    final changed = preview != _stack[_cursor];
    commit(preview);
    return changed;
  }

  RetouchState undo() {
    _preview = null;
    if (canUndo) _cursor--;
    return current;
  }

  RetouchState redo() {
    _preview = null;
    if (canRedo) _cursor++;
    return current;
  }

  void clear() {
    _preview = null;
    _stack
      ..clear()
      ..add(RetouchState.empty);
    _cursor = 0;
  }
}
