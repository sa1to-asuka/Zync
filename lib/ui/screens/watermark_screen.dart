import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:image/image.dart' as img;
import 'package:path_provider/path_provider.dart';

import '../../core/settings/app_settings.dart';
import '../../core/utils/capture_date.dart';
import '../../core/utils/app_log_manager.dart';
import '../../core/utils/exif_helper.dart';
import '../../engine/ai/ai_color_grader.dart';
import '../../engine/ai/ai_provider_config.dart';
import '../../engine/ai/ai_recipe_catalog.dart';
import '../../engine/editor/builtin_grade_presets.dart';
import '../../engine/editor/color_grade_preset.dart';
import '../../engine/editor/photo_edit_controller.dart';
import '../../engine/editor/pro_photo_models.dart';
import '../../engine/editor/raw_processor_bridge.dart';
import '../../engine/filter/photo_filter.dart';
import '../../engine/retouch/retouch_model_manager.dart';
import '../../engine/retouch/retouch_models.dart';
import '../../engine/retouch/retouch_native_bridge.dart';
import '../../engine/spektrafilm/spektrafilm_models.dart';
import '../../engine/spektrafilm/spektrafilm_native.dart';
import '../../engine/spektrafilm/spektrafilm_renderer.dart';
import '../../engine/transfer/export_history_manager.dart';
import '../../engine/watermark/watermark_font_manager.dart';
import '../../engine/watermark/watermark_overlay_layer.dart';
import '../../engine/watermark/watermark_painter.dart';
import '../../engine/watermark/watermark_preset_store.dart';
import '../../engine/watermark/watermark_renderer.dart';
import '../../engine/watermark/watermark_template.dart';
import '../../l10n/l10n.dart';
import '../../l10n/portrait_l10n.dart';
import '../../protocol/camera_native_bridge.dart';
import '../../protocol/nikon_ble_lss.dart';
import '../design/design.dart';
import '../widgets/adaptive_layout.dart';
import '../widgets/ai_svg_icons.dart';
import '../widgets/grade_thumbnail.dart';
import '../widgets/lightroom_histogram.dart';
import '../widgets/photo_edit_preview.dart';
import '../widgets/photo_edit_tools.dart';
import '../widgets/denoise_compare_view.dart';
import '../widgets/watermark_font_store_sheet.dart';
import '../widgets/watermark_layer_editor.dart';
import '../widgets/watermark_style_controls.dart';
import '../widgets/watermark_template_card.dart';
import 'watermark/ai_grade_sheet.dart';

part 'watermark/watermark_art_text_panel.dart';
part 'watermark/watermark_grade_panel.dart';
part 'watermark/watermark_retouch_panel.dart';
part 'watermark/watermark_sheets.dart';
part 'watermark/watermark_spektrafilm_panel.dart';

/// 摄影画廊级水印工坊与胶片调色工作室
class WatermarkScreen extends StatefulWidget {
  final Uint8List? initialImageBytes;
  final PhotoMetadata? initialMetadata;

  const WatermarkScreen({
    super.key,
    this.initialImageBytes,
    this.initialMetadata,
  });

  @override
  State<WatermarkScreen> createState() => WatermarkScreenState();
}

class WatermarkScreenState extends State<WatermarkScreen>
    with TickerProviderStateMixin {
  void _updateState(VoidCallback fn) {
    if (mounted) setState(fn);
  }

  bool _inspectorExpanded = true;

  double _panelHeight(BuildContext context) => math.min(
    MediaQuery.orientationOf(context) == Orientation.landscape
        ? (_tabController.index >= 2 ? 204.0 : 210.0)
        : (_tabController.index >= 2 ? 270.0 : 330.0),
    MediaQuery.sizeOf(context).height * .48,
  );

  ui.Image? get _decodedImage => _editController.previewImage;

  final PhotoEditController _editController = PhotoEditController();
  PhotoEditTool _editTool = PhotoEditTool.rotate;
  double get _editCropAspect => _editController.value.cropAspect;

  bool _isLoadingImage = false;
  bool _isAnalyzingDenoise = false;
  String? _rawSourcePath;
  bool _rawFullLoaded = false;
  int _imageLoadRevision = 0;
  Future<void>? _fullDenoiseSourceTask;

  WatermarkTemplate _selectedTemplate = WatermarkTemplate.none;
  PhotoFilterType _selectedFilter = PhotoFilterType.original;
  double _filterIntensity = 1.0;
  PhotoEditAdjustments _adjustments = const PhotoEditAdjustments();
  ColorGrade _proGrade = const ColorGrade();
  HistogramZone? _activeHistogramZone;
  bool _isComparingOriginal = false;
  List<int>? _sampledR;
  List<int>? _sampledG;
  List<int>? _sampledB;
  List<int>? _sourceSampledR;
  List<int>? _sourceSampledG;
  List<int>? _sourceSampledB;
  double _spacingScale = 1.0;
  bool _showDetails = true;

  bool _cardDark = false;
  bool _textDark = true;
  String _fontChoice = 'default';
  bool _isExporting = false;
  int _exportRevision = 0;
  bool _isSavingToGallery = false;

  ui.Image? _logoImage;
  int _logoScaleIndex = 1;
  int _logoOpacityIndex = 0;

  static const List<double> _logoScales = [0.10, 0.16, 0.24];
  static const List<double> _logoOpacities = [1.0, 0.7, 0.4];

  Color _accentColor = ZSwatch.nikonGold;
  Color? _cardColorOverride;
  Color? _textColorOverride;
  double _cornerRadiusFactor = 1.0;
  bool _showModel = true;
  bool _showLens = true;
  bool _showExposure = true;
  bool _showDate = true;
  bool _showBrandLogo = true;
  bool _showGps = true;
  double _watermarkOpacity = 1.0;
  WatermarkTextAlign _customTextAlign = WatermarkTextAlign.left;
  WatermarkLogoCorner _logoCorner = WatermarkLogoCorner.bottomRight;

  int _templateSubTab = 0;
  bool _showHistogramHud = false;
  String _filterCategory = 'builtin';

  String? _currentPresetId = 'custom';
  List<ColorGradePreset> _userPresets = const [];
  final Set<String> _collapsedGradeGroups = <String>{};

  SpektrafilmSettings _spektrafilm = const SpektrafilmSettings();
  List<SpektraStockInfo> _spektraStocks = const [];
  List<SpektraPaperInfo> _spektraPapers = const [];
  bool _spektraCatalogUnavailable = false;
  SpektrafilmPreviewController? _filmPreview;
  bool _filmNoticeShown = false;
  bool _filmErrorShown = false;
  int _filmSampleRevision = 0;

  late final AnimationController _presetAnimController;
  PhotoEditAdjustments? _presetAnimFrom;
  PhotoEditAdjustments? _presetAnimTo;

  // 精修消除工作室状态（人像频域磨皮 / ML Kit 468人脸网格 / 魔法消除 / 手推液化 / 抠图虚化）
  final RetouchHistory _retouchHistory = RetouchHistory();
  bool _draggingPortraitSlider = false;
  bool _portraitShowBefore = false;
  Timer? _portraitTargetOutlineTimer;
  Rect? _portraitTargetOutline;
  bool _editingSkinMask = false;
  bool _restoringSkinMask = false;
  bool _buildingSkinMask = false;
  double _skinMaskBrushRadius = .035;
  int _skinMaskRevision = 0;
  ui.Image? _skinMaskOverlay;
  List<Offset> _activeSkinMaskStroke = const [];
  String get _skinGeometry => jsonEncode(
    _editController.value.copyWith(denoiseStrength: 0).toJson(),
  );
  RetouchState get _retouchState => _retouchHistory.current;
  bool get _showSourceComparison => _isComparingOriginal ||
      ((_portraitShowBefore || _editingSkinMask) && _tabController.index == 3 &&
          _retouchSubTool == RetouchSubTool.portrait);
  RetouchSubTool _retouchSubTool = RetouchSubTool.portrait;
  EraseEngine _retouchEraseEngine = EraseEngine.fastTelea;
  double _retouchEraseBrushNorm = 0.035;
  LiquifyToolMode _retouchLiquifyMode = LiquifyToolMode.push;
  double _retouchLiquifyRadiusNorm = 0.14;
  double _retouchLiquifyStrength = 0.55;
  RetouchModelId _retouchMatteModel = RetouchModelId.modnet;
  RetouchFaceMeshResult? _retouchFaceMesh;
  bool _retouchDetectingFaces = false;
  bool _retouchFaceScannedForImage = false;
  Future<void>? _retouchFaceTask;
  ui.Image? _retouchInputImage;
  bool _retouchRunningMatte = false;
  bool _retouchRenderingPreview = false;
  bool _retouchRenderInFlight = false;
  ui.Image? _retouchedPreviewImage;
  int _retouchRenderSeq = 0;
  Timer? _retouchDebounce;
  Uint8List? _retouchSourceBytes;
  int? _retouchSourceImageIdentity;
  PortraitRetouchCategory _portraitCategory = PortraitRetouchCategory.skin;
  RetouchPortraitPreset? _activePortraitPreset;
  EraseSelectionMode _eraseSelectionMode = EraseSelectionMode.brush;
  List<EraseStrokeOp> _pendingAiEraseOps = const [];
  List<Offset> _activeEraseStroke = const [];
  Offset? _liquifyDragStart;
  Offset? _liquifyDragCurrent;
  double _retouchScale = 1.0;
  Offset _retouchPan = Offset.zero;
  int _retouchPointerCount = 0;
  bool _isPinchingRetouch = false;
  double _scaleGestureStartScale = 1.0;
  double _scaleBaseAtPinchStart = 1.0;
  Offset _scaleGestureStartPan = Offset.zero;
  Offset _scaleGestureStartFocal = Offset.zero;
  Offset? _retouchActivePointerNorm;

  List<String> get _customLines => [
    AppSettings.instance.watermarkCustomLine1.trim(),
    AppSettings.instance.watermarkCustomLine2.trim(),
  ].where((e) => e.isNotEmpty).toList();

  String? get _watermarkFontFamily {
    switch (_fontChoice) {
      case 'serif':
        return 'serif';
      case 'mono':
        return 'monospace';
      case 'condensed':
        return 'sans-serif-condensed';
      default:
        return null;
    }
  }

  PhotoMetadata _metadata = const PhotoMetadata();

  late final TabController _tabController;
  final ScrollController _wmScrollController = ScrollController();
  final ScrollController _filterScrollController = ScrollController();
  final PageController _wmPageController = PageController();
  final PageController _filterPageController = PageController();
  int _wmCurrentPage = 0;
  int _tabletWatermarkSection = 0;
  List<WatermarkTextLayer> _textLayers = const [];
  String? _selectedTextLayerId;
  List<WatermarkCustomPreset> _customWatermarkPresets = const [];

  @override
  void initState() {
    super.initState();
    _syncStyleFromSettings();
    _tabController = TabController(length: 6, vsync: this);
    _editController.addListener(_onEditChanged);
    _tabController.addListener(_onTabChanged);
    _presetAnimController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 250),
    )..addListener(_onPresetAnimTick);
    _filmPreview = SpektrafilmPreviewController()
      ..addListener(_onFilmPreviewChanged);
    _initRetouchListeners();
    _loadUserPresets();
    AiSettingsStore.instance.ensureInitialized();
    WatermarkFontManager.instance.ensureInitialized();
    WatermarkPresetStore.load().then((presets) {
      if (mounted) setState(() => _customWatermarkPresets = presets);
    });

    if (widget.initialImageBytes != null) {
      loadImageBytes(
        widget.initialImageBytes!,
        metadata: widget.initialMetadata,
      );
    }
  }

  @override
  void dispose() {
    _retouchDebounce?.cancel();
    _portraitTargetOutlineTimer?.cancel();
    _skinMaskOverlay?.dispose();
    RetouchModelManager.instance.onErrorToast = null;
    _retouchedPreviewImage?.dispose();
    _cleanupTempMatteFile(_retouchState.matteMaskPath);
    _editController.removeListener(_onEditChanged);
    _tabController.removeListener(_onTabChanged);
    _tabController.dispose();
    _editController.dispose();
    _presetAnimController.dispose();
    _filmPreview?.dispose();
    _wmScrollController.dispose();
    _filterScrollController.dispose();
    _wmPageController.dispose();
    _filterPageController.dispose();
    super.dispose();
  }

  void _onEditChanged() {
    if (!mounted) return;
    final image = _decodedImage;
    if (!identical(image, _retouchInputImage)) {
      _retouchInputImage = image;
      _retouchSourceBytes = null;
      _retouchSourceImageIdentity = null;
      _retouchFaceMesh = null;
      _skinMaskRevision++;
      _skinMaskOverlay?.dispose();
      _skinMaskOverlay = null;
      _buildingSkinMask = false;
      _activeSkinMaskStroke = const [];
      _retouchFaceTask = null;
      _retouchDetectingFaces = false;
      _retouchFaceScannedForImage = false;
      _retouchedPreviewImage?.dispose();
      _retouchedPreviewImage = null;
      if (_retouchState.isActive) {
        _scheduleRetouchPreview(immediate: true);
      } else if (_tabController.index == 3 &&
          _retouchSubTool == RetouchSubTool.portrait) {
        unawaited(_ensureRetouchFaceScan());
      }
    }
    _syncFilmPreview();
    setState(() {});
  }

  Future<void> _initRetouchListeners() async {
    if (!Platform.isAndroid) return;
    RetouchModelManager.instance.onErrorToast = (_, err) {
      if (!mounted) return;
      showZToast(
        context,
        context.l10n.retouchModelFailedToast(err),
        tone: ZStatusTone.danger,
      );
    };
    await RetouchModelManager.instance.ensureInitialized();
  }

  Future<void> _refreshRetouchModels() async {
    if (!Platform.isAndroid) return;
    await RetouchModelManager.instance.refresh();
  }

  Future<void> _importRetouchModel(String modelId) async {
    final path = await CameraNativeBridge.pickFile();
    if (path == null || path.isEmpty || !mounted) return;
    try {
      await RetouchModelManager.instance.importModel(modelId, path);
    } catch (e) {
      if (!mounted) return;
      showZToast(
        context,
        context.l10n.retouchModelFailedToast('$e'),
        tone: ZStatusTone.danger,
      );
    }
  }

  Future<Uint8List?> _ensureRetouchSourceBytes() async {
    final img = _decodedImage;
    if (img == null) return null;
    final id = identityHashCode(img);
    if (_retouchSourceBytes != null && _retouchSourceImageIdentity == id) {
      return _retouchSourceBytes;
    }
    final retained = img.clone();
    final ByteData? bd;
    try {
      bd = await retained.toByteData(format: ui.ImageByteFormat.png);
    } finally {
      retained.dispose();
    }
    if (bd == null || !mounted || !identical(img, _decodedImage)) return null;
    final bytes = bd.buffer.asUint8List(bd.offsetInBytes, bd.lengthInBytes);
    _retouchSourceBytes = bytes;
    _retouchSourceImageIdentity = id;
    return bytes;
  }

  Future<void> _ensureRetouchFaceScan({bool force = false}) {
    final pending = _retouchFaceTask;
    if (pending != null) return pending;
    final image = _decodedImage;
    if (!Platform.isAndroid ||
        image == null ||
        (_retouchFaceScannedForImage && !force)) {
      return Future.value();
    }
    final imageRevision = _imageLoadRevision;
    setState(() {
      _retouchDetectingFaces = true;
      _retouchFaceMesh = null;
      _retouchFaceScannedForImage = false;
    });
    final task = _scanRetouchFaces(image, imageRevision);
    _retouchFaceTask = task;
    return task.whenComplete(() {
      if (!identical(_retouchFaceTask, task)) return;
      _retouchFaceTask = null;
      if (mounted) {
        setState(() => _retouchDetectingFaces = false);
        if (force && _retouchState.isPortraitActive) {
          _scheduleRetouchPreview(immediate: true);
        }
      }
    });
  }

  Future<void> _scanRetouchFaces(ui.Image image, int imageRevision) async {
    bool current() =>
        mounted &&
        imageRevision == _imageLoadRevision &&
        identical(image, _decodedImage);
    final bytes = await _ensureRetouchSourceBytes();
    if (bytes == null || !current()) return;
    final mesh = await RetouchNativeBridge.detectFaceMesh(bytes);
    if (!current()) return;
    setState(() {
      _retouchFaceMesh = mesh;
      _retouchFaceScannedForImage = true;
    });
    if (_editingSkinMask) {
      unawaited(_refreshSkinMask());
    } else {
      _scheduleRetouchPreview(immediate: true);
    }
  }

  void _closeSkinMask() {
    _editingSkinMask = false;
    _skinMaskRevision++;
    _activeSkinMaskStroke = const [];
    _skinMaskOverlay?.dispose();
    _skinMaskOverlay = null;
    _buildingSkinMask = false;
  }

  void _toggleSkinMask() {
    setState(() {
      _portraitShowBefore = false;
      if (_editingSkinMask) {
        _closeSkinMask();
      } else {
        _editingSkinMask = true;
      }
    });
    if (_editingSkinMask) unawaited(_refreshSkinMask());
  }

  Future<void> _refreshSkinMask() async {
    final revision = ++_skinMaskRevision;
    final source = _decodedImage;
    final mesh = _retouchFaceMesh;
    if (!_editingSkinMask || source == null || mesh == null) return;
    bool current() => mounted && _editingSkinMask &&
        revision == _skinMaskRevision && identical(source, _decodedImage);
    final state = _retouchState.forSkinGeometry(_skinGeometry);
    final scale = math.min(1.0, 1024 / math.max(source.width, source.height));
    final width = math.max(1, (source.width * scale).round());
    final height = math.max(1, (source.height * scale).round());
    setState(() => _buildingSkinMask = true);
    try {
      final mask = await RetouchNativeBridge.previewSkinMask(
        width: width, height: height, state: state, faceMesh: mesh,
      );
      if (!current()) return;
      if (mask == null) {
        setState(() {
          _skinMaskOverlay?.dispose();
          _skinMaskOverlay = null;
        });
        return;
      }
      final pixels = Uint8List(mask.length * 4);
      for (var i = 0; i < mask.length; i++) {
        final alpha = mask[i] * 115 ~/ 255;
        pixels[i * 4] = 36 * alpha ~/ 255;
        pixels[i * 4 + 1] = 159 * alpha ~/ 255;
        pixels[i * 4 + 2] = 239 * alpha ~/ 255;
        pixels[i * 4 + 3] = alpha;
      }
      final buffer = await ui.ImmutableBuffer.fromUint8List(pixels);
      final descriptor = ui.ImageDescriptor.raw(
        buffer, width: width, height: height, pixelFormat: ui.PixelFormat.rgba8888,
      );
      try {
        final codec = await descriptor.instantiateCodec();
        try {
          final image = (await codec.getNextFrame()).image;
          if (!current()) {
            image.dispose();
            return;
          }
          setState(() {
            _skinMaskOverlay?.dispose();
            _skinMaskOverlay = image;
          });
        } finally {
          codec.dispose();
        }
      } finally {
        descriptor.dispose();
        buffer.dispose();
      }
    } finally {
      if (current()) setState(() => _buildingSkinMask = false);
    }
  }

  void _commitSkinMask(Iterable<Offset> points) {
    if (!_editingSkinMask || _skinMaskOverlay == null || points.isEmpty) return;
    final strokes = _retouchState.skinMaskStrokes;
    if (strokes.length >= 128) {
      setState(() {});
      showZToast(context, PortraitText(context).maskLimit);
      return;
    }
    _updateRetouchState(
      _retouchState.copyWith(skinMaskStrokes: [
        ...strokes,
        SkinMaskStroke(
          points: points, radius: _skinMaskBrushRadius,
          restores: _restoringSkinMask, geometry: _skinGeometry,
        ),
      ]),
      immediate: true,
    );
  }

  void _updateRetouchState(
    RetouchState next, {
    bool commitHistory = true,
    bool immediate = false,
  }) {
    final previous = _retouchState;
    if (_draggingPortraitSlider) {
      _retouchHistory.updatePreview(next);
    } else if (commitHistory) {
      _retouchHistory.commit(next);
    }
    setState(() => _portraitShowBefore = false);
    if (_editingSkinMask && (previous.portraitTarget != next.portraitTarget ||
        !identical(previous.skinMaskStrokes, next.skinMaskStrokes))) {
      unawaited(_refreshSkinMask());
    }
    if (!_editingSkinMask) _scheduleRetouchPreview(immediate: immediate);
  }

  void _startPortraitSlider() {
    _draggingPortraitSlider = true;
  }

  void _finishPortraitSlider() {
    if (!_draggingPortraitSlider) return;
    _draggingPortraitSlider = false;
    if (_retouchHistory.commitPreview()) {
      setState(() {});
      _scheduleRetouchPreview(immediate: true);
    }
  }

  void _selectPortraitTarget(Rect? target) {
    _finishPortraitSlider();
    _portraitTargetOutlineTimer?.cancel();
    _portraitTargetOutline = target;
    if (target != null) {
      _portraitTargetOutlineTimer = Timer(const Duration(milliseconds: 1300), () {
        if (mounted) setState(() => _portraitTargetOutline = null);
      });
    }
    _updateRetouchState(
      _retouchState.copyWith(portraitTarget: target, clearPortraitTarget: target == null),
      immediate: true,
    );
  }

  void _undoRetouch() {
    _finishPortraitSlider();
    if (!_retouchHistory.canUndo) return;
    _retouchHistory.undo();
    if (_editingSkinMask) unawaited(_refreshSkinMask());
    setState(() {
      _activePortraitPreset = null;
      _portraitShowBefore = false;
    });
    if (!_editingSkinMask) _scheduleRetouchPreview(immediate: true);
  }

  void _redoRetouch() {
    _finishPortraitSlider();
    if (!_retouchHistory.canRedo) return;
    _retouchHistory.redo();
    if (_editingSkinMask) unawaited(_refreshSkinMask());
    setState(() {
      _activePortraitPreset = null;
      _portraitShowBefore = false;
    });
    if (!_editingSkinMask) _scheduleRetouchPreview(immediate: true);
  }

  void _applyPendingAiErase() {
    if (_pendingAiEraseOps.isEmpty) return;
    final opsToCommit = List<EraseStrokeOp>.from(_pendingAiEraseOps);
    _pendingAiEraseOps = const [];
    _updateRetouchState(
      _retouchState.copyWith(
        eraseOps: [..._retouchState.eraseOps, ...opsToCommit],
      ),
      immediate: true,
    );
  }

  void _resetRetouchViewport() {
    if (_retouchScale == 1.0 && _retouchPan == Offset.zero) return;
    setState(() {
      _retouchScale = 1.0;
      _retouchPan = Offset.zero;
    });
  }

  void _resetRetouch() {
    _cleanupTempMatteFile(_retouchState.matteMaskPath);
    _retouchHistory.clear();
    _closeSkinMask();
    _draggingPortraitSlider = false;
    _portraitShowBefore = false;
    _portraitTargetOutlineTimer?.cancel();
    _portraitTargetOutline = null;
    _pendingAiEraseOps = const [];
    _activePortraitPreset = null;
    _activeEraseStroke = const [];
    _liquifyDragStart = null;
    _liquifyDragCurrent = null;
    _retouchActivePointerNorm = null;
    _retouchScale = 1.0;
    _retouchPan = Offset.zero;
    _retouchedPreviewImage?.dispose();
    _retouchedPreviewImage = null;
    _scheduleRetouchPreview(immediate: true);
  }

  void _cleanupTempMatteFile(String? path) {
    if (path == null || path.isEmpty) return;
    try {
      final f = File(path);
      if (f.existsSync()) f.deleteSync();
    } catch (_) {}
  }

  void _scheduleRetouchPreview({bool immediate = false}) {
    _retouchDebounce?.cancel();
    _retouchDebounce = null;
    _retouchRenderSeq++;
    if (!_retouchState.isActive) {
      _retouchedPreviewImage?.dispose();
      _retouchedPreviewImage = null;
      _retouchRenderingPreview = false;
      _syncFilmPreview();
      setState(() {});
      return;
    }
    if (immediate) {
      unawaited(_renderRetouchPreviewNow());
    } else {
      _retouchDebounce = Timer(const Duration(milliseconds: 90), () {
        _retouchDebounce = null;
        unawaited(_renderRetouchPreviewNow());
      });
    }
  }

  Future<void> _renderRetouchPreviewNow() async {
    if (_retouchRenderInFlight || _decodedImage == null) return;
    final stateSnapshot = _retouchState.forSkinGeometry(_skinGeometry);
    if (!stateSnapshot.isActive) return;
    final seq = _retouchRenderSeq;
    bool current() => mounted && seq == _retouchRenderSeq;
    _retouchRenderInFlight = true;
    setState(() => _retouchRenderingPreview = true);
    try {
      if (stateSnapshot.isPortraitActive) await _ensureRetouchFaceScan();
      if (!current()) return;
      final srcBytes = await _ensureRetouchSourceBytes();
      if (srcBytes == null || !current()) return;
      final outBytes = await RetouchNativeBridge.applyRetouch(
        imageBytes: srcBytes,
        state: stateSnapshot,
        faceMesh: _retouchFaceMesh,
        lossless: true,
      );
      if (!current() || outBytes == null || outBytes.isEmpty) return;
      if (identical(outBytes, srcBytes)) {
        _retouchedPreviewImage?.dispose();
        _retouchedPreviewImage = null;
      } else {
        final decoded = await WatermarkRenderer.decodeImageFromBytes(outBytes);
        if (!current()) {
          decoded.dispose();
          return;
        }
        _retouchedPreviewImage?.dispose();
        _retouchedPreviewImage = decoded;
      }
      _syncFilmPreview();
    } finally {
      _retouchRenderInFlight = false;
      if (mounted) {
        if (seq != _retouchRenderSeq &&
            _decodedImage != null &&
            _retouchState.isActive &&
            _retouchDebounce == null) {
          unawaited(_renderRetouchPreviewNow());
        } else {
          setState(() => _retouchRenderingPreview = false);
        }
      }
    }
  }

  Future<void> _runRetouchMatting() async {
    if (_retouchRunningMatte || _decodedImage == null) return;
    setState(() => _retouchRunningMatte = true);
    try {
      final srcBytes = await _ensureRetouchSourceBytes();
      if (srcBytes == null || !mounted) return;
      final maskPath = await RetouchNativeBridge.runMatting(
        modelId: _retouchMatteModel.id,
        imageBytes: srcBytes,
      );
      if (!mounted || maskPath == null || maskPath.isEmpty) return;
      final prevMask = _retouchState.matteMaskPath;
      if (prevMask != null && prevMask != maskPath) {
        _cleanupTempMatteFile(prevMask);
      }
      final next = _retouchState.copyWith(
        matteMaskPath: maskPath,
        matteModelId: _retouchMatteModel.id,
        bokehStrength: _retouchState.bokehStrength <= 0.01
            ? 0.45
            : _retouchState.bokehStrength,
      );
      _updateRetouchState(next, immediate: true);
    } catch (e) {
      if (mounted) {
        showZToast(
          context,
          context.l10n.retouchModelFailedToast('$e'),
          tone: ZStatusTone.danger,
        );
      }
    } finally {
      if (mounted) setState(() => _retouchRunningMatte = false);
    }
  }

  bool get _isFilmActive => _spektrafilm.isActive;

  String? get _activeFilmStockName {
    final id = _spektrafilm.stockId;
    if (id == null || id.isEmpty) return null;
    for (final stock in _spektraStocks) {
      if (stock.id == id) return stock.name;
    }
    return null;
  }

  bool get _filmPreviewActive => _isFilmActive && !_showSourceComparison;

  ui.Image? get _baseOrRetouchedImage {
    if (_showSourceComparison) return _decodedImage;
    if (_retouchState.isActive && _retouchedPreviewImage != null) {
      return _retouchedPreviewImage;
    }
    return _decodedImage;
  }

  ui.Image? get _previewDisplayImage {
    final base = _baseOrRetouchedImage;
    if (!_filmPreviewActive) return base;
    return _filmPreview?.image ?? base;
  }

  bool _spektraCatalogRequested = false;

  void _ensureSpektraCatalog() {
    if (_spektraCatalogRequested) return;
    _spektraCatalogRequested = true;
    _loadSpektraCatalog();
  }

  Future<void> _loadSpektraCatalog() async {
    await SpektrafilmNative.loadCatalog();
    if (!mounted) return;
    setState(() {
      _spektraStocks = SpektrafilmNative.stocks;
      _spektraPapers = SpektrafilmNative.papers;
      _spektraCatalogUnavailable = SpektrafilmNative.unavailable;
    });
  }

  Future<void> _loadUserPresets() async {
    final presets = await ColorGradePresetStore.load();
    if (!mounted) return;
    setState(() => _userPresets = presets);
  }

  void _onFilmPreviewChanged() {
    if (!mounted) return;
    final controller = _filmPreview;
    final image = controller?.image;
    if (_isFilmActive && image != null) {
      _refreshFilmSamples(image);
      _filmErrorShown = false;
    }
    if (controller?.lastError != null && !_filmErrorShown) {
      _filmErrorShown = true;
      showZToast(
        context,
        context.l10n.spektraPreviewFailed,
        tone: ZStatusTone.danger,
      );
    }
    setState(() {});
  }

  Future<void> _refreshFilmSamples(ui.Image image) async {
    final revision = ++_filmSampleRevision;
    final sample = await sampleGradePixelsFromImage(image);
    if (!mounted || revision != _filmSampleRevision || sample == null) return;
    setState(() {
      _sampledR = sample.r;
      _sampledG = sample.g;
      _sampledB = sample.b;
    });
  }

  /// 把当前源图与胶片参数提交给预览控制器；关闭时恢复原始直方图采样。
  void _syncFilmPreview() {
    final controller = _filmPreview;
    if (controller == null) return;
    if (!_isFilmActive) {
      controller.update(null, _spektrafilm);
      if (!identical(_sampledR, _sourceSampledR)) {
        _updateState(() {
          _sampledR = _sourceSampledR;
          _sampledG = _sourceSampledG;
          _sampledB = _sourceSampledB;
        });
      }
      return;
    }
    controller.update(_baseOrRetouchedImage, _spektrafilm);
    final image = controller.image;
    if (image != null) _refreshFilmSamples(image);
  }

  /// 新照片不应继承上一张的胶片与精修效果；保留面板位置，但清空底片、介质与精修状态。
  void _resetFilmForNewImage() {
    _filmSampleRevision++;
    _retouchRenderSeq++;
    _retouchDebounce?.cancel();
    _cleanupTempMatteFile(_retouchState.matteMaskPath);
    _retouchHistory.clear();
    _closeSkinMask();
    _draggingPortraitSlider = false;
    _portraitShowBefore = false;
    _portraitTargetOutlineTimer?.cancel();
    _portraitTargetOutline = null;
    _retouchDebounce = null;
    _retouchFaceTask = null;
    _retouchDetectingFaces = false;
    _retouchRenderingPreview = false;
    _retouchedPreviewImage?.dispose();
    _retouchedPreviewImage = null;
    _retouchSourceBytes = null;
    _retouchSourceImageIdentity = null;
    _retouchFaceMesh = null;
    _retouchFaceScannedForImage = false;
    _pendingAiEraseOps = const [];
    _activePortraitPreset = null;
    _activeEraseStroke = const [];
    _liquifyDragStart = null;
    _liquifyDragCurrent = null;
    _retouchActivePointerNorm = null;
    _retouchScale = 1.0;
    _retouchPan = Offset.zero;
    _updateState(() {
      _spektrafilm = const SpektrafilmSettings();
      _isComparingOriginal = false;
      _filmErrorShown = false;
      _filmNoticeShown = false;
    });
    _filmPreview?.update(null, _spektrafilm);
  }

  void _setSpektrafilm(SpektrafilmSettings next, {bool announce = false}) {
    if (next == _spektrafilm) return;
    _updateState(() => _spektrafilm = next);
    _syncFilmPreview();
    if (announce && next.isActive && mounted) {
      final matches = _spektraStocks
          .where((item) => item.id == next.stockId)
          .toList();
      if (matches.isNotEmpty) {
        showZToast(
          context,
          context.l10n.wmPresetAppliedToast(matches.first.name),
        );
      }
    }
  }

  void _activateFilmStock(String stockId) {
    _filmNoticeShown = false;
    final stock = _spektraStocks.where((item) => item.id == stockId);
    // Reversal stocks have no target paper. Do not carry a previous
    // negative's print profile across a stock change.
    final target = stock.firstOrNull?.targetPrint;
    final paperId =
        target != null &&
            target.isNotEmpty &&
            _spektraPapers.any((paper) => paper.id == target)
        ? target
        : kSpektraDirectScanPaperId;
    _setSpektrafilm(
      _spektrafilm.withStock(stockId, paperId: paperId),
      announce: true,
    );
  }

  void _disableSpektrafilm({bool notify = false}) {
    if (_spektrafilm.stockId == null) return;
    _setSpektrafilm(_spektrafilm.withoutStock());
    if (notify && mounted && !_filmNoticeShown) {
      _filmNoticeShown = true;
      showZToast(context, context.l10n.wmPresetFilmDisabledToast);
    }
  }

  void _applyGradePreset(ColorGradePreset preset) {
    _disableSpektrafilm(notify: true);
    _presetAnimFrom = _adjustments;
    _presetAnimTo = preset.grade.base;
    _presetAnimController
      ..stop()
      ..duration = ZMotion.of(context, ZMotion.medium)
      ..forward(from: 0);
    _updateState(() {
      _proGrade = preset.grade;
      _selectedFilter = PhotoFilterType.original;
      _filterIntensity = 0;
      _currentPresetId = preset.id;
    });
    showZToast(context, context.l10n.wmPresetAppliedToast(preset.name));
  }

  void _onPresetAnimTick() {
    final from = _presetAnimFrom;
    final to = _presetAnimTo;
    if (from == null || to == null || !mounted) return;
    final t = Curves.easeOutCubic.transform(_presetAnimController.value);
    setState(() => _adjustments = PhotoEditAdjustments.lerp(from, to, t));
    if (_presetAnimController.isCompleted) {
      _presetAnimFrom = null;
      _presetAnimTo = null;
    }
  }

  void _syncStyleFromSettings() {
    final s = AppSettings.instance;
    _spacingScale = s.watermarkSpacingScale;
    _showDetails = s.watermarkShowDetails;
    _fontChoice = s.watermarkFontChoice;
    _accentColor = ZSwatch.fromArgb32(s.watermarkAccentColorValue);
    _cardColorOverride = s.watermarkCardColorValue == null
        ? null
        : ZSwatch.fromArgb32(s.watermarkCardColorValue!);
    _textColorOverride = s.watermarkTextColorValue == null
        ? null
        : ZSwatch.fromArgb32(s.watermarkTextColorValue!);
    _cornerRadiusFactor = s.watermarkCornerRadiusFactor;
    _showModel = s.watermarkShowModel;
    _showLens = s.watermarkShowLens;
    _showExposure = s.watermarkShowExposure;
    _showDate = s.watermarkShowDate;
    _showBrandLogo = s.watermarkShowBrandLogo;
    _showGps = s.watermarkShowGps;
    _watermarkOpacity = s.watermarkOpacity;
    _logoScaleIndex = _nearestIndex(_logoScales, s.watermarkLogoScale);
    _logoOpacityIndex = _nearestIndex(_logoOpacities, s.watermarkLogoOpacity);
    _customTextAlign = WatermarkTextAlign.values.firstWhere(
      (e) => e.name == s.watermarkTextAlign,
      orElse: () => WatermarkTextAlign.left,
    );
    _logoCorner = WatermarkLogoCorner.values.firstWhere(
      (e) => e.name == s.watermarkLogoCorner,
      orElse: () => WatermarkLogoCorner.bottomRight,
    );
    if (mounted) setState(() {});
  }

  static int _nearestIndex(List<double> values, double target) {
    var best = 0;
    var distance = double.infinity;
    for (var i = 0; i < values.length; i++) {
      final d = (values[i] - target).abs();
      if (d < distance) {
        distance = d;
        best = i;
      }
    }
    return best;
  }

  void _onTabChanged() {
    if (_tabController.index != 3) {
      if (_editingSkinMask) {
        _closeSkinMask();
        _scheduleRetouchPreview(immediate: true);
      }
      _finishPortraitSlider();
      _portraitShowBefore = false;
    }
    if (_tabController.index == 2) _ensureSpektraCatalog();
    if (_tabController.index == 3) {
      _refreshRetouchModels();
      if (_retouchSubTool == RetouchSubTool.portrait) {
        _ensureRetouchFaceScan();
      }
    } else {
      _retouchScale = 1.0;
      _retouchPan = Offset.zero;
      _retouchActivePointerNorm = null;
    }
    _editController.setCropOverlay(
      _tabController.index == 5 &&
          (_editTool == PhotoEditTool.crop ||
              _editTool == PhotoEditTool.distort),
    );
    if (mounted) setState(() {});
  }

  Future<void> loadImageBytes(
    Uint8List bytes, {
    PhotoMetadata? metadata,
    String? rawPath,
  }) async {
    // 每次载入图片都原子地重置 RAW 源路径，避免用上一张 NEF 导出新图。
    _rawSourcePath = rawPath;
    _rawFullLoaded = false;
    _imageLoadRevision++;
    _editController.reset();
    _resetFilmForNewImage();
    setState(() => _isLoadingImage = true);
    GradeThumbnailCache.clear();
    try {
      await _editController.load(bytes);
      if (!mounted) return;
      final decoded = _decodedImage;
      if (decoded == null) {
        throw StateError(
          _editController.renderError ?? context.l10n.wmDecodeImageFailed,
        );
      }
      final parsed = await ExifHelper.parseBytes(bytes);
      RawProbeResult? rawProbe;
      if (rawPath != null && rawPath.isNotEmpty) {
        final probe = await RawProcessorBridge.probe(rawPath);
        if (probe.supported) rawProbe = probe;
      }
      if (!mounted) return;
      final PhotoMetadata meta;
      if (metadata != null) {
        meta = PhotoMetadata(
          cameraMake: parsed.cameraMake.isNotEmpty
              ? parsed.cameraMake
              : metadata.cameraMake,
          cameraModel: parsed.cameraModel.isNotEmpty
              ? parsed.cameraModel
              : metadata.cameraModel,
          lensModel: parsed.lensModel.isNotEmpty
              ? parsed.lensModel
              : metadata.lensModel,
          shutterSpeed: parsed.shutterSpeed.isNotEmpty
              ? parsed.shutterSpeed
              : metadata.shutterSpeed,
          aperture: parsed.aperture.isNotEmpty
              ? parsed.aperture
              : metadata.aperture,
          iso: parsed.iso.isNotEmpty ? parsed.iso : metadata.iso,
          focalLength: parsed.focalLength.isNotEmpty
              ? parsed.focalLength
              : metadata.focalLength,
          capturedDate: parsed.capturedDate.isNotEmpty
              ? formatCaptureDate(parsed.capturedDate)
              : formatCaptureDate(metadata.capturedDate),
          latitude:
              parsed.latitude ??
              metadata.latitude ??
              NikonBleLss.sessionLatitude,
          longitude:
              parsed.longitude ??
              metadata.longitude ??
              NikonBleLss.sessionLongitude,
          altitude:
              parsed.altitude ??
              metadata.altitude ??
              NikonBleLss.sessionAltitude,
        );
      } else {
        meta = parsed.hasGps
            ? parsed
            : parsed.copyWith(
                latitude: NikonBleLss.sessionLatitude,
                longitude: NikonBleLss.sessionLongitude,
                altitude: NikonBleLss.sessionAltitude,
              );
      }

      // 固定 48×48 采样，供预设缩略图渲染（非方图也不会失效）。
      final sample = await sampleGradePixelsFromImage(decoded);
      final rList = sample?.r;
      final gList = sample?.g;
      final bList = sample?.b;

      if (!mounted) return;
      final resolvedMeta = rawProbe == null
          ? meta
          : ExifHelper.applyRawProbe(meta, rawProbe);
      setState(() {
        _metadata = resolvedMeta;
        _sampledR = rList;
        _sampledG = gList;
        _sampledB = bList;
        _sourceSampledR = rList;
        _sourceSampledG = gList;
        _sourceSampledB = bList;
        _isLoadingImage = false;
      });
      _syncFilmPreview();
    } catch (e) {
      AppLogManager.instance.add('Watermark image decode failed: $e');
      if (mounted) {
        setState(() => _isLoadingImage = false);
        showZToast(
          context,
          context.l10n.wmDecodeImageFailed,
          tone: ZStatusTone.danger,
        );
      }
    }
  }

  void setRawSourcePath(String? path) {
    if (_rawSourcePath != path) {
      _rawFullLoaded = false;
      _imageLoadRevision++;
    }
    _rawSourcePath = path;
  }

  void showFilterTab() {
    if (mounted) {
      setState(() {
        _selectedTemplate = WatermarkTemplate.none;
      });
      if (_tabController.index != 1) {
        _tabController.animateTo(1);
      }
    }
  }

  Future<void> _pickImageFromGallery() async {
    final path = await CameraNativeBridge.pickImageFromGallery();
    if (path == null || path.isEmpty) return;

    final file = File(path);
    if (!await file.exists()) return;

    final bytes = await file.readAsBytes();
    await loadImageBytes(bytes);

    if (mounted) {
      showZToast(
        context,
        context.l10n.wmImportedExifToast(_metadata.titleText),
        tone: ZStatusTone.success,
      );
    }
  }

  Future<void> _exportPhoto() async {
    if (_isExporting) return;
    if (_decodedImage == null) {
      showZToast(
        context,
        context.l10n.wmSelectPhotoFirstHint,
        tone: ZStatusTone.warning,
      );
      return;
    }

    setState(() => _isExporting = true);
    final exportRevision = ++_exportRevision;
    final imageRevision = _imageLoadRevision;
    bool cancelled() =>
        !mounted ||
        exportRevision != _exportRevision ||
        imageRevision != _imageLoadRevision;
    ui.Image? fullImage;
    final filmActive = _isFilmActive;
    final retouch = _retouchState.forSkinGeometry(_skinGeometry);
    var filmBaked = false;
    try {
      Uint8List? bytes;
      if ((_rawSourcePath != null && retouch.isActive) ||
          _editController.denoiseEnabled ||
          _rawFullLoaded ||
          (_rawSourcePath != null && !filmActive && _proGrade.isDefault)) {
        await _ensureFullDenoiseSource();
        if (retouch.isActive) {
          bytes = await _editController.renderFull();
        } else {
          fullImage = await _editController.renderFullImage();
        }
      } else if (_rawSourcePath != null && _rawSourcePath!.isNotEmpty) {
        if (filmActive) {
          final baked = await _renderFilmFromRaw();
          if (baked == null || baked.isEmpty) {
            throw StateError('Spektrafilm linear RAW pipeline failed');
          }
          bytes = baked;
          filmBaked = true;
        } else {
          final raw = await RawProcessorBridge.renderFull(
            path: _rawSourcePath!,
            filterType: _selectedFilter,
            filterIntensity: _filterIntensity,
            adjustments: _adjustments,
            grade: _proGrade.copyWith(base: _adjustments),
            jpegQuality: AppSettings.instance.exportQuality,
          );
          if (raw.bytes.isEmpty) {
            final detail = raw.error.isNotEmpty ? ': ${raw.error}' : '';
            throw StateError(
              mounted
                  ? '${context.l10n.wmRawFullDecodeFailed}$detail'
                  : 'RAW decode failed$detail',
            );
          }
          bytes = raw.bytes;
        }
        if (_editController.isDirty) {
          bytes = await _editController.renderFull(sourceBytes: bytes);
        }
      } else if (retouch.isActive) {
        bytes = await _editController.renderFull();
      } else {
        fullImage = await _editController.renderFullImage();
      }
      if (retouch.isActive) {
        RetouchFaceMeshResult? mesh;
        if (retouch.isPortraitActive) {
          if (_editController.previewPending) {
            mesh = await RetouchNativeBridge.detectFaceMesh(bytes!);
          } else {
            await _ensureRetouchFaceScan();
            mesh = _retouchFaceMesh;
          }
        }
        if (cancelled()) throw StateError('Export cancelled');
        final retouched = await RetouchNativeBridge.applyRetouch(
          imageBytes: bytes!,
          state: retouch,
          faceMesh: mesh,
          lossless: true,
        );
        if (retouched == null || retouched.isEmpty) {
          throw StateError('Retouch render failed');
        }
        bytes = retouched;
      }
      if (cancelled()) throw StateError('Export cancelled');
      fullImage ??= await WatermarkRenderer.decodeImageFromBytes(bytes!);
      final result = await WatermarkRenderer.exportWatermarkedPhoto(
        sourceImage: fullImage,
        metadata: _metadata,
        template: _selectedTemplate,
        filterType: filmActive ? PhotoFilterType.original : _selectedFilter,
        filterIntensity: filmActive ? 0 : _filterIntensity,
        adjustments: filmActive
            ? const PhotoEditAdjustments()
            : (_rawSourcePath != null && !_rawFullLoaded
                  ? const PhotoEditAdjustments()
                  : _adjustments),
        spektrafilm: filmActive && !filmBaked ? _spektrafilm : null,
        filmStockName: _activeFilmStockName,
        spacingScale: _spacingScale,
        showDetails: _showDetails,
        cardDark: _cardDark,
        textDark: _textDark,
        cardColorOverride: _cardColorOverride,
        textColorOverride: _textColorOverride,
        titleTextScale: AppSettings.instance.watermarkTitleTextScale,
        metaTextScale: AppSettings.instance.watermarkMetaTextScale,
        letterSpacingScale: AppSettings.instance.watermarkLetterSpacingScale,
        lineSpacingScale: AppSettings.instance.watermarkLineSpacingScale,
        fontWeight: WatermarkFontWeight
            .values[AppSettings.instance.watermarkFontWeightIndex],
        borderThicknessScale:
            AppSettings.instance.watermarkBorderThicknessScale,
        fontFamily: _watermarkFontFamily,
        jpegQuality: AppSettings.instance.exportQuality,
        customLines: _customLines,
        customTextScale: AppSettings.instance.watermarkCustomTextScale,
        logoImage: _logoImage,
        logoScale: _logoScales[_logoScaleIndex],
        logoOpacity: _logoOpacities[_logoOpacityIndex],
        accentColor: _accentColor,
        cardTone: WatermarkCardTone.auto,
        cornerRadiusFactor: _cornerRadiusFactor,
        showModel: _showModel,
        showLens: _showLens,
        showExposure: _showExposure,
        showDate: _showDate,
        showBrandLogo: _showBrandLogo,
        showGps: _showGps,
        watermarkOpacity: _watermarkOpacity,
        customTextAlign: _customTextAlign,
        logoCorner: _logoCorner,
        textLayers: _textLayers,
        processingNote: _editController.denoiseEnabled
            ? 'Zync SCUNet scunet-color-real-psnr; strength=${_editController.value.denoiseStrength.round()}; input=${_rawSourcePath == null ? "RGB" : "NEF/NRW decoded RGB"}'
            : null,
      );

      if (cancelled()) {
        if (await result.file.exists()) await result.file.delete();
        return;
      }
      setState(() => _isSavingToGallery = true);
      String? savedUri;
      try {
        final name = result.file.uri.pathSegments.last;
        savedUri = await CameraNativeBridge.saveMediaToGallery(
          result.file.path,
          name,
          subDir: AppSettings.instance.exportFolder,
        );
        if (savedUri == null || savedUri.isEmpty) {
          throw StateError(
            mounted ? context.l10n.wmSaveAlbumFailed : 'Save failed',
          );
        }
        ExportHistoryManager().registerExported(name, result.file, savedUri);
      } catch (_) {
        // Keep the completed temporary JPEG for recovery if MediaStore fails.
        rethrow;
      }
      if (await result.file.exists()) await result.file.delete();

      if (mounted) {
        final l10n = context.l10n;
        final sizeMb = (result.byteLength / 1024 / 1024).toStringAsFixed(1);
        final qLabel = L10n.tr(
          AppSettings.exportQualityLabel(AppSettings.instance.exportQuality),
          l10n.localeName,
        );
        showZToast(
          context,
          '${l10n.wmSavedSuccessToast(result.width, result.height, sizeMb)} · $qLabel',
          tone: ZStatusTone.success,
          action: SnackBarAction(
            label: l10n.wmViewInAlbumAction,
            textColor: context.zc.accent,
            onPressed: () {
              final uri = savedUri;
              if (uri != null && uri.isNotEmpty) {
                CameraNativeBridge.openUrlInBrowser(uri);
              }
            },
          ),
        );
      }
    } catch (e) {
      if (mounted && !cancelled()) {
        showZToast(
          context,
          context.l10n.wmExportFailedToast('$e'),
          tone: ZStatusTone.danger,
        );
      }
    } finally {
      fullImage?.dispose();
      if (mounted)
        setState(() {
          _isExporting = false;
          _isSavingToGallery = false;
        });
    }
  }

  Future<void> _ensureFullDenoiseSource() {
    if (_fullDenoiseSourceTask != null) return _fullDenoiseSourceTask!;
    final task = _loadFullDenoiseSource();
    _fullDenoiseSourceTask = task;
    return task.whenComplete(() {
      if (_fullDenoiseSourceTask == task) _fullDenoiseSourceTask = null;
    });
  }

  Future<void> _prepareDenoiseComparison() async {
    final retouch = _retouchState.forSkinGeometry(_skinGeometry);
    final film = _spektrafilm;
    if (!retouch.isActive && !film.isActive) {
      await _editController.clearComparison();
      return;
    }
    if (retouch.isPortraitActive) await _ensureRetouchFaceScan();
    final mesh = _retouchFaceMesh;
    await _editController.prepareComparison((source) async {
      var bytes = source;
      if (retouch.isActive) {
        final output = await RetouchNativeBridge.applyRetouch(
          imageBytes: bytes,
          state: retouch,
          faceMesh: mesh,
          lossless: true,
        );
        if (output == null || output.isEmpty)
          throw StateError('Retouch comparison failed');
        bytes = output;
      }
      if (!film.isActive) return bytes;
      final decoded = await WatermarkRenderer.decodeImageFromBytes(bytes);
      ui.Image? processed;
      try {
        processed = await SpektrafilmRenderer.applyToUiImage(decoded, film);
        final png = await processed.toByteData(format: ui.ImageByteFormat.png);
        if (png == null) throw StateError('Film comparison failed');
        return png.buffer.asUint8List(png.offsetInBytes, png.lengthInBytes);
      } finally {
        if (processed != null && !identical(processed, decoded))
          processed.dispose();
        decoded.dispose();
      }
    });
  }

  Future<void> _loadFullDenoiseSource() async {
    final path = _rawSourcePath;
    if (path == null || path.isEmpty || _rawFullLoaded) return;
    final revision = _imageLoadRevision;
    final raw = await RawProcessorBridge.renderPixels(path);
    if (!mounted || revision != _imageLoadRevision)
      throw StateError('Photo changed');
    if (raw.failed) throw StateError(raw.error);
    await _editController.load(
      raw.bytes,
      preserveEdits: true,
      pixelWidth: raw.width,
      pixelHeight: raw.height,
    );
    if (!mounted || revision != _imageLoadRevision)
      throw StateError('Photo changed');
    if (_editController.renderError != null)
      throw StateError(_editController.renderError!);
    _rawFullLoaded = true;
  }

  /// RAW 导出直接使用 LibRaw 的 16-bit 线性 ProPhoto 数据，
  /// 不再经过 sRGB JPEG，避免高光截断与二次 gamma。
  Future<Uint8List?> _renderFilmFromRaw() async {
    final rawPath = _rawSourcePath;
    if (rawPath == null || rawPath.isEmpty) return null;
    final tempDir = await getTemporaryDirectory();
    final linearPath =
        '${tempDir.path}/zync_film_${DateTime.now().microsecondsSinceEpoch}.linear';
    try {
      final linear = await RawProcessorBridge.extractLinear(
        path: rawPath,
        outputPath: linearPath,
      );
      if (linear == null) return null;
      return await SpektrafilmNative.renderRawFile(
        linearPath: linear.path,
        width: linear.width,
        height: linear.height,
        settings: _spektrafilm,
        quality: AppSettings.instance.exportQuality,
      );
    } finally {
      final file = File(linearPath);
      if (await file.exists()) {
        try {
          await file.delete();
        } catch (_) {}
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final zc = context.zc;
    final l10n = context.l10n;
    return Scaffold(
      backgroundColor: zc.bg,
      appBar: AppBar(
        title: Row(
          children: [
            Flexible(
              child: Text(
                l10n.wmStudioTitle,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
            if (_decodedImage != null) ...[
              const SizedBox(width: ZSpace.sm),
              Flexible(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: InkWell(
                    onTap: _showMetadataEditSheet,
                    borderRadius: BorderRadius.circular(ZRadius.pill),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 5,
                      ),
                      decoration: BoxDecoration(
                        color: zc.surface,
                        borderRadius: BorderRadius.circular(ZRadius.pill),
                        border: Border.all(color: zc.outline),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(ZIcons.edit, size: 14, color: zc.accent),
                          const SizedBox(width: 5),
                          Text(
                            l10n.wmDetailedParamsPill,
                            style: TextStyle(
                              color: zc.textPrimary,
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                            ),
                            maxLines: 1,
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ],
        ),
        actions: [
          IconButton(
            icon: const Icon(ZIcons.image),
            tooltip: l10n.wmPickFromAlbumTooltip,
            onPressed: _pickImageFromGallery,
          ),
          // 组合式导出胶囊主按钮 [导出 | 原画 ▾]
          Container(
            margin: const EdgeInsets.symmetric(vertical: 6, horizontal: 8),
            decoration: BoxDecoration(
              color: zc.accent,
              borderRadius: BorderRadius.circular(ZRadius.pill),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Tooltip(
                  message: l10n.wmSaveHighResTooltip,
                  child: InkWell(
                    borderRadius: const BorderRadius.horizontal(
                      left: Radius.circular(ZRadius.pill),
                    ),
                    onTap: _isExporting ? null : _exportPhoto,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 6,
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (_isExporting)
                            SizedBox(
                              width: 14,
                              height: 14,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: zc.onAccent,
                              ),
                            )
                          else
                            Icon(ZIcons.export, size: 16, color: zc.onAccent),
                          const SizedBox(width: 4),
                          Text(
                            l10n.commonExport,
                            style: TextStyle(
                              color: zc.onAccent,
                              fontSize: 12,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                if (_isExporting && !_isSavingToGallery)
                  IconButton(
                    tooltip: l10n.commonCancel,
                    onPressed: () {
                      _exportRevision++;
                      if (_editController.denoiseRunning)
                        _editController.cancelModel();
                    },
                    icon: Icon(Icons.close, size: 18, color: zc.onAccent),
                  ),
                Container(
                  width: 1,
                  height: 16,
                  color: zc.onAccent.withAlpha(80),
                ),
                PopupMenuButton<int>(
                  tooltip: l10n.wmExportQualityTitle,
                  initialValue: AppSettings.instance.exportQuality,
                  onSelected: (v) {
                    AppSettings.instance.setExportQuality(v);
                    setState(() {});
                  },
                  itemBuilder: (ctx) => [
                    for (final q in AppSettings.exportQualityOptions)
                      PopupMenuItem(
                        value: q,
                        child: Text(
                          l10n.wmExportQualityMenuLabel(
                            L10n.tr(
                              AppSettings.exportQualityLabel(q),
                              l10n.localeName,
                            ),
                            q,
                          ),
                        ),
                      ),
                  ],
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 6,
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          L10n.tr(
                            AppSettings.exportQualityLabel(
                              AppSettings.instance.exportQuality,
                            ),
                            l10n.localeName,
                          ),
                          style: TextStyle(
                            color: zc.onAccent,
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        Icon(
                          Icons.arrow_drop_down,
                          size: 16,
                          color: zc.onAccent,
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
      body: AbsorbPointer(
        absorbing: _isExporting,
        child: LayoutBuilder(
          builder: (context, constraints) {
            final preview = Padding(
              padding: const EdgeInsets.fromLTRB(
                ZSpace.lg,
                ZSpace.sm,
                ZSpace.lg,
                ZSpace.md,
              ),
              child: ZPreviewFrame(
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    LayoutBuilder(
                      builder: (context, constraints) {
                        if (_tabController.index == 4) {
                          return DenoiseCompareView(
                            key: ValueKey(
                              'denoise-preview-$_imageLoadRevision',
                            ),
                            controller: _editController,
                            prepareSource: _ensureFullDenoiseSource,
                            preparingSource: _isAnalyzingDenoise,
                            prepareComparison: _prepareDenoiseComparison,
                            effectsKey:
                                '${_retouchState.toJsonString()}|${_spektrafilm.toJson()}',
                            colorMatrix: _isFilmActive
                                ? PhotoFilterEngine.identityMatrix
                                : PhotoFilterEngine.getCompositeMatrix(
                                    filterType: _selectedFilter,
                                    filterIntensity: _filterIntensity,
                                    adjustments: _adjustments,
                                  ),
                          );
                        }
                        if (_tabController.index == 5) {
                          return PhotoEditPreview(
                            controller: _editController,
                            activeTool: _editTool,
                            cropAspect: _editCropAspect,
                          );
                        }
                        var canvasSize = Size(
                          constraints.maxWidth,
                          constraints.maxHeight,
                        );
                        var logicalSize = const Size(1200, 800);
                        var imageDisplayRect = Rect.fromLTWH(
                          0,
                          0,
                          canvasSize.width,
                          canvasSize.height,
                        );
                        if (_decodedImage != null) {
                          final srcW = _decodedImage!.width.toDouble();
                          final srcH = _decodedImage!.height.toDouble();
                          final layout = WatermarkCanvasPainter.computeLayout(
                            srcW,
                            srcH,
                            _selectedTemplate,
                            _spacingScale,
                          );
                          logicalSize = Size(
                            layout.totalWidth,
                            layout.totalHeight,
                          );
                          final aspect = layout.totalWidth / layout.totalHeight;
                          var w = constraints.maxWidth;
                          var h = w / aspect;
                          if (h > constraints.maxHeight) {
                            h = constraints.maxHeight;
                            w = h * aspect;
                          }
                          canvasSize = Size(w, h);
                          final sx = w / layout.totalWidth;
                          final sy = h / layout.totalHeight;
                          imageDisplayRect = Rect.fromLTRB(
                            layout.imageRect.left * sx,
                            layout.imageRect.top * sy,
                            layout.imageRect.right * sx,
                            layout.imageRect.bottom * sy,
                          );
                        }
                        final inRetouchTab =
                            _tabController.index == 3 && _decodedImage != null;
                        final skinMaskCanvas = inRetouchTab &&
                            _retouchSubTool == RetouchSubTool.portrait && _editingSkinMask;
                        final interactiveRetouchCanvas =
                            inRetouchTab &&
                            (skinMaskCanvas || _retouchSubTool == RetouchSubTool.erase ||
                                _retouchSubTool == RetouchSubTool.liquify);
                        final canvasCenter = Offset(
                          canvasSize.width * 0.5,
                          canvasSize.height * 0.5,
                        );
                        Offset toCanvasLocal(Offset boxLocal) {
                          if (!inRetouchTab ||
                              (_retouchScale == 1.0 &&
                                  _retouchPan == Offset.zero)) {
                            return boxLocal;
                          }
                          return canvasCenter +
                              (boxLocal - canvasCenter - _retouchPan) /
                                  _retouchScale;
                        }

                        Offset normalizePoint(Offset boxLocal) {
                          final local = toCanvasLocal(boxLocal);
                          return Offset(
                            ((local.dx - imageDisplayRect.left) /
                                    math.max(1.0, imageDisplayRect.width))
                                .clamp(0.0, 1.0),
                            ((local.dy - imageDisplayRect.top) /
                                    math.max(1.0, imageDisplayRect.height))
                                .clamp(0.0, 1.0),
                          );
                        }

                        Offset clampRetouchPan(Offset pan, double scale) {
                          if (scale <= 1.001) return Offset.zero;
                          final maxDx = canvasSize.width * (scale - 1.0) * 0.5;
                          final maxDy = canvasSize.height * (scale - 1.0) * 0.5;
                          return Offset(
                            pan.dx.clamp(-maxDx, maxDx),
                            pan.dy.clamp(-maxDy, maxDy),
                          );
                        }

                        final canvasStack = Stack(
                          children: [
                            CustomPaint(
                              size: canvasSize,
                              painter: WatermarkCanvasPainter(
                                image: _previewDisplayImage,
                                metadata: _metadata,
                                template: _selectedTemplate,
                                filmStockName: _activeFilmStockName,
                                filterType:
                                    (_filmPreviewActive || _showSourceComparison)
                                    ? PhotoFilterType.original
                                    : _selectedFilter,
                                filterIntensity:
                                    (_filmPreviewActive || _showSourceComparison)
                                    ? 0.0
                                    : _filterIntensity,
                                adjustments:
                                    (_filmPreviewActive || _showSourceComparison)
                                    ? const PhotoEditAdjustments()
                                    : _adjustments,
                                spacingScale: _spacingScale,
                                showDetails: _showDetails,
                                cardDark: _cardDark,
                                textDark: _textDark,
                                cardColorOverride: _cardColorOverride,
                                textColorOverride: _textColorOverride,
                                titleTextScale: AppSettings
                                    .instance
                                    .watermarkTitleTextScale,
                                metaTextScale:
                                    AppSettings.instance.watermarkMetaTextScale,
                                letterSpacingScale: AppSettings
                                    .instance
                                    .watermarkLetterSpacingScale,
                                lineSpacingScale: AppSettings
                                    .instance
                                    .watermarkLineSpacingScale,
                                fontWeight:
                                    WatermarkFontWeight.values[AppSettings
                                        .instance
                                        .watermarkFontWeightIndex],
                                borderThicknessScale: AppSettings
                                    .instance
                                    .watermarkBorderThicknessScale,
                                fontFamily: _watermarkFontFamily,
                                customLines: _customLines,
                                customTextScale: AppSettings
                                    .instance
                                    .watermarkCustomTextScale,
                                logoImage: _logoImage,
                                logoScale: _logoScales[_logoScaleIndex],
                                logoOpacity: _logoOpacities[_logoOpacityIndex],
                                accentColor: _accentColor,
                                cardTone: WatermarkCardTone.auto,
                                cornerRadiusFactor: _cornerRadiusFactor,
                                showModel: _showModel,
                                showLens: _showLens,
                                showExposure: _showExposure,
                                showDate: _showDate,
                                showBrandLogo: _showBrandLogo,
                                showGps: _showGps,
                                watermarkOpacity: _watermarkOpacity,
                                customTextAlign: _customTextAlign,
                                logoCorner: _logoCorner,
                                textLayers: _textLayers,
                              ),
                            ),
                            if (_textLayers.isNotEmpty &&
                                !interactiveRetouchCanvas)
                              WatermarkLayerEditorOverlay(
                                previewSize: canvasSize,
                                logicalCanvasSize: logicalSize,
                                metadata: _metadata,
                                layers: _textLayers,
                                selectedLayerId: _selectedTextLayerId,
                                globalFontFamily: _watermarkFontFamily,
                                onSelectLayer: (id) =>
                                    setState(() => _selectedTextLayerId = id),
                                onUpdateLayer: _updateArtTextLayer,
                                onDeleteLayer: _deleteArtTextLayer,
                                onEditLayerText: _editArtTextLayerDialog,
                              ),
                            if (_portraitTargetOutline case final target?
                                when inRetouchTab &&
                                    _retouchSubTool == RetouchSubTool.portrait)
                              Positioned.fromRect(
                                rect: Rect.fromLTRB(
                                  imageDisplayRect.left + target.left * imageDisplayRect.width,
                                  imageDisplayRect.top + target.top * imageDisplayRect.height,
                                  imageDisplayRect.left + target.right * imageDisplayRect.width,
                                  imageDisplayRect.top + target.bottom * imageDisplayRect.height,
                                ),
                                child: IgnorePointer(
                                  child: DecoratedBox(
                                    decoration: BoxDecoration(
                                      borderRadius: BorderRadius.circular(ZRadius.sm),
                                      border: Border.all(color: zc.accent, width: 2),
                                    ),
                                  ),
                                ),
                              ),
                            if (skinMaskCanvas && _skinMaskOverlay != null)
                              Positioned.fromRect(
                                rect: imageDisplayRect,
                                child: IgnorePointer(
                                  child: RawImage(
                                    image: _skinMaskOverlay,
                                    fit: BoxFit.fill,
                                  ),
                                ),
                              ),
                            if (interactiveRetouchCanvas ||
                                _pendingAiEraseOps.isNotEmpty)
                              Positioned.fill(
                                child: IgnorePointer(
                                  child: CustomPaint(
                                    size: canvasSize,
                                    painter: _RetouchStrokeOverlayPainter(
                                      imageRect: imageDisplayRect,
                                      activeEraseStroke: skinMaskCanvas
                                          ? _activeSkinMaskStroke : _activeEraseStroke,
                                      activeStrokeColor: skinMaskCanvas
                                          ? (_restoringSkinMask ? ZRetouchSwatch.maskPending : ZRetouchSwatch.maskActive)
                                          : null,
                                      activeIsLasso: !skinMaskCanvas &&
                                          _eraseSelectionMode ==
                                          EraseSelectionMode.lasso,
                                      eraseRadiusNorm: skinMaskCanvas
                                          ? _skinMaskBrushRadius : _retouchEraseBrushNorm,
                                      pendingAiEraseOps: _pendingAiEraseOps,
                                      liquifyStart: _liquifyDragStart,
                                      liquifyCurrent: _liquifyDragCurrent,
                                      liquifyRadiusNorm:
                                          _retouchLiquifyRadiusNorm,
                                    ),
                                  ),
                                ),
                              ),
                          ],
                        );

                        Widget canvasSurface = SizedBox(
                          width: canvasSize.width,
                          height: canvasSize.height,
                          child: canvasStack,
                        );

                        if (inRetouchTab) {
                          canvasSurface = SizedBox(
                            width: canvasSize.width,
                            height: canvasSize.height,
                            child: Listener(
                              behavior: HitTestBehavior.translucent,
                              onPointerDown: (_) => _retouchPointerCount++,
                              onPointerUp: (_) => _retouchPointerCount = math
                                  .max(0, _retouchPointerCount - 1),
                              onPointerCancel: (_) => _retouchPointerCount =
                                  math.max(0, _retouchPointerCount - 1),
                              child: GestureDetector(
                                behavior: HitTestBehavior.opaque,
                                onTapUp: skinMaskCanvas
                                    ? (event) {
                                        if (imageDisplayRect.contains(toCanvasLocal(event.localPosition))) {
                                          _commitSkinMask([normalizePoint(event.localPosition)]);
                                        }
                                      }
                                    : null,
                                onScaleStart: (d) {
                                  _scaleGestureStartScale = _retouchScale;
                                  _scaleBaseAtPinchStart = 1.0;
                                  _scaleGestureStartPan = _retouchPan;
                                  _scaleGestureStartFocal = d.localFocalPoint;
                                  if (_retouchPointerCount >= 2 ||
                                      d.pointerCount >= 2) {
                                    setState(() {
                                      _isPinchingRetouch = true;
                                      _activeEraseStroke = const [];
                                      _activeSkinMaskStroke = const [];
                                      _liquifyDragStart = null;
                                      _liquifyDragCurrent = null;
                                      _retouchActivePointerNorm = null;
                                    });
                                    return;
                                  }
                                  _isPinchingRetouch = false;
                                  if (!interactiveRetouchCanvas) return;
                                  final canvasLocal = toCanvasLocal(
                                    d.localFocalPoint,
                                  );
                                  if (!imageDisplayRect.contains(canvasLocal)) {
                                    return;
                                  }
                                  final p = normalizePoint(d.localFocalPoint);
                                  setState(() {
                                    _retouchActivePointerNorm = p;
                                    if (skinMaskCanvas) {
                                      _activeSkinMaskStroke = _skinMaskOverlay == null ? const [] : [p];
                                    } else if (_retouchSubTool ==
                                        RetouchSubTool.erase) {
                                      _activeEraseStroke = [p];
                                    } else {
                                      _liquifyDragStart = p;
                                      _liquifyDragCurrent = p;
                                    }
                                  });
                                },
                                onScaleUpdate: (d) {
                                  final wantsPinch =
                                      _isPinchingRetouch ||
                                      d.pointerCount >= 2 ||
                                      _retouchPointerCount >= 2 ||
                                      (d.scale - 1.0).abs() > 0.03;
                                  if (wantsPinch) {
                                    if (!_isPinchingRetouch) {
                                      _isPinchingRetouch = true;
                                      _scaleGestureStartScale = _retouchScale;
                                      _scaleBaseAtPinchStart = d.scale <= 0.01
                                          ? 1.0
                                          : d.scale;
                                      _scaleGestureStartPan = _retouchPan;
                                      _scaleGestureStartFocal =
                                          d.localFocalPoint;
                                      _activeEraseStroke = const [];
                                      _activeSkinMaskStroke = const [];
                                      _liquifyDragStart = null;
                                      _liquifyDragCurrent = null;
                                      _retouchActivePointerNorm = null;
                                    }
                                    final relScale =
                                        d.scale / _scaleBaseAtPinchStart;
                                    final nextScale =
                                        (_scaleGestureStartScale * relScale)
                                            .clamp(1.0, 5.0);
                                    final nextPan = clampRetouchPan(
                                      (d.localFocalPoint - canvasCenter) -
                                          (_scaleGestureStartFocal -
                                                  canvasCenter -
                                                  _scaleGestureStartPan) *
                                              (nextScale /
                                                  _scaleGestureStartScale),
                                      nextScale,
                                    );
                                    setState(() {
                                      _retouchScale = nextScale;
                                      _retouchPan = nextPan;
                                    });
                                    return;
                                  }
                                  if (!interactiveRetouchCanvas) {
                                    if (_retouchScale > 1.001) {
                                      final nextPan = clampRetouchPan(
                                        _scaleGestureStartPan +
                                            (d.localFocalPoint -
                                                _scaleGestureStartFocal),
                                        _retouchScale,
                                      );
                                      setState(() => _retouchPan = nextPan);
                                    }
                                    return;
                                  }
                                  final p = normalizePoint(d.localFocalPoint);
                                  setState(() {
                                    _retouchActivePointerNorm = p;
                                    if (skinMaskCanvas && _activeSkinMaskStroke.isNotEmpty) {
                                      if ((p - _activeSkinMaskStroke.last).distance >=
                                          _skinMaskBrushRadius * .1) {
                                        _activeSkinMaskStroke = _activeSkinMaskStroke.length < 512
                                            ? [..._activeSkinMaskStroke, p]
                                            : [..._activeSkinMaskStroke.take(511), p];
                                      }
                                    } else if (_retouchSubTool ==
                                            RetouchSubTool.erase &&
                                        _activeEraseStroke.isNotEmpty) {
                                      _activeEraseStroke = [
                                        ..._activeEraseStroke,
                                        p,
                                      ];
                                    } else if (_retouchSubTool ==
                                            RetouchSubTool.liquify &&
                                        _liquifyDragStart != null) {
                                      _liquifyDragCurrent = p;
                                    }
                                  });
                                },
                                onScaleEnd: (_) {
                                  if (_isPinchingRetouch) {
                                    setState(() {
                                      _isPinchingRetouch = false;
                                      _retouchActivePointerNorm = null;
                                      if (_retouchScale <= 1.02) {
                                        _retouchScale = 1.0;
                                        _retouchPan = Offset.zero;
                                      }
                                    });
                                    return;
                                  }
                                  _retouchActivePointerNorm = null;
                                  if (skinMaskCanvas && _activeSkinMaskStroke.isNotEmpty) {
                                    final stroke = _activeSkinMaskStroke;
                                    _activeSkinMaskStroke = const [];
                                    _commitSkinMask(stroke);
                                  } else if (_retouchSubTool == RetouchSubTool.erase &&
                                      _activeEraseStroke.isNotEmpty) {
                                    final flat = <double>[];
                                    for (final p in _activeEraseStroke) {
                                      flat.add(p.dx);
                                      flat.add(p.dy);
                                    }
                                    final isLasso =
                                        _eraseSelectionMode ==
                                            EraseSelectionMode.lasso &&
                                        _activeEraseStroke.length >= 3;
                                    final op = EraseStrokeOp(
                                      id: '${DateTime.now().microsecondsSinceEpoch}',
                                      engine: _retouchEraseEngine,
                                      points: flat,
                                      brushRadiusNorm: _retouchEraseBrushNorm,
                                      isLasso: isLasso,
                                    );
                                    _activeEraseStroke = const [];
                                    if (_retouchEraseEngine ==
                                        EraseEngine.aiLama) {
                                      setState(() {
                                        _pendingAiEraseOps = [
                                          ..._pendingAiEraseOps,
                                          op,
                                        ];
                                      });
                                    } else {
                                      _updateRetouchState(
                                        _retouchState.copyWith(
                                          eraseOps: [
                                            ..._retouchState.eraseOps,
                                            op,
                                          ],
                                        ),
                                        immediate: true,
                                      );
                                    }
                                  } else if (_retouchSubTool ==
                                          RetouchSubTool.liquify &&
                                      _liquifyDragStart != null &&
                                      _liquifyDragCurrent != null) {
                                    final s = _liquifyDragStart!;
                                    final e = _liquifyDragCurrent!;
                                    _liquifyDragStart = null;
                                    _liquifyDragCurrent = null;
                                    final dist = (e - s).distance;
                                    if (_retouchLiquifyMode !=
                                            LiquifyToolMode.push ||
                                        dist > 0.002) {
                                      final stroke = LiquifyStroke(
                                        mode: _retouchLiquifyMode,
                                        startX: s.dx,
                                        startY: s.dy,
                                        endX: e.dx,
                                        endY: e.dy,
                                        radiusNorm: _retouchLiquifyRadiusNorm,
                                        strength: _retouchLiquifyStrength,
                                      );
                                      _updateRetouchState(
                                        _retouchState.copyWith(
                                          liquifyStrokes: [
                                            ..._retouchState.liquifyStrokes,
                                            stroke,
                                          ],
                                        ),
                                        immediate: true,
                                      );
                                    } else {
                                      setState(() {});
                                    }
                                  } else {
                                    setState(() {});
                                  }
                                },
                                child: ClipRect(
                                  child: Transform(
                                    alignment: Alignment.center,
                                    transform:
                                        Matrix4.translationValues(
                                          _retouchPan.dx,
                                          _retouchPan.dy,
                                          0.0,
                                        )..multiply(
                                          Matrix4.diagonal3Values(
                                            _retouchScale,
                                            _retouchScale,
                                            1.0,
                                          ),
                                        ),
                                    child: canvasStack,
                                  ),
                                ),
                              ),
                            ),
                          );
                        }

                        return Center(child: canvasSurface);
                      },
                    ),

                    // 左上角直方图 HUD 折叠胶囊与卡片
                    if (_tabController.index != 4)
                      Positioned(
                        top: 10,
                        left: 10,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            InkWell(
                              onTap: () => setState(
                                () => _showHistogramHud = !_showHistogramHud,
                              ),
                              borderRadius: BorderRadius.circular(16),
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                  vertical: 5,
                                ),
                                decoration: BoxDecoration(
                                  color: _showHistogramHud
                                      ? zc.accent
                                      : zc.surface.withAlpha(220),
                                  borderRadius: BorderRadius.circular(16),
                                  border: Border.all(
                                    color: _showHistogramHud
                                        ? ZSwatch.transparent
                                        : zc.outline,
                                  ),
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(
                                      Icons.bar_chart,
                                      size: 13,
                                      color: _showHistogramHud
                                          ? zc.onAccent
                                          : zc.textPrimary,
                                    ),
                                    const SizedBox(width: 4),
                                    Text(
                                      l10n.wmHistogramHudTooltip,
                                      style: TextStyle(
                                        color: _showHistogramHud
                                            ? zc.onAccent
                                            : zc.textPrimary,
                                        fontSize: 10,
                                        fontWeight: FontWeight.bold,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                            if (_showHistogramHud) ...[
                              const SizedBox(height: 6),
                              Container(
                                width: 220,
                                padding: const EdgeInsets.all(8),
                                decoration: BoxDecoration(
                                  color: zc.surface.withAlpha(240),
                                  borderRadius: BorderRadius.circular(
                                    ZRadius.sm,
                                  ),
                                  border: Border.all(color: zc.outline),
                                ),
                                child: LightroomHistogramWidget(
                                  data: HistogramData.compute(
                                    adjustments:
                                        (_rawSourcePath != null ||
                                            _isFilmActive)
                                        ? const PhotoEditAdjustments()
                                        : _adjustments,
                                    filterType: _isFilmActive
                                        ? PhotoFilterType.original
                                        : _selectedFilter,
                                    filterIntensity: _isFilmActive
                                        ? 0
                                        : _filterIntensity,
                                    sampledR: _sampledR,
                                    sampledG: _sampledG,
                                    sampledB: _sampledB,
                                  ),
                                  selectedZone: _activeHistogramZone,
                                  onSelectZone: (zone) {
                                    _updateState(() {
                                      _activeHistogramZone = zone;
                                      _tabController.animateTo(1);
                                    });
                                  },
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),

                    // 右上角按住对比原片胶囊
                    if (_tabController.index != 4 &&
                        _decodedImage != null &&
                        (!_adjustments.isDefault ||
                            _selectedFilter != PhotoFilterType.original ||
                            _retouchState.isActive ||
                            _isFilmActive))
                      Positioned(
                        top: 10,
                        right: 10,
                        child: GestureDetector(
                          onTapDown: (_) =>
                              setState(() => _isComparingOriginal = true),
                          onTapUp: (_) =>
                              setState(() => _isComparingOriginal = false),
                          onTapCancel: () =>
                              setState(() => _isComparingOriginal = false),
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 5,
                            ),
                            decoration: BoxDecoration(
                              color: _showSourceComparison
                                  ? zc.accent
                                  : zc.surface.withAlpha(220),
                              borderRadius: BorderRadius.circular(16),
                              border: Border.all(
                                color: _showSourceComparison
                                    ? ZSwatch.transparent
                                    : zc.textSecondary,
                              ),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  Icons.compare,
                                  size: 13,
                                  color: _showSourceComparison
                                      ? zc.onAccent
                                      : zc.textPrimary,
                                ),
                                const SizedBox(width: 4),
                                Text(
                                  _showSourceComparison
                                      ? l10n.wmShowingOriginalBadge
                                      : l10n.wmHoldToCompareHint,
                                  style: TextStyle(
                                    color: _showSourceComparison
                                        ? zc.onAccent
                                        : zc.textPrimary,
                                    fontSize: 10,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),

                    if (_tabController.index == 3 &&
                        (_retouchSubTool == RetouchSubTool.erase ||
                            _retouchSubTool == RetouchSubTool.liquify) &&
                        _retouchActivePointerNorm != null &&
                        _previewDisplayImage != null)
                      Positioned.fill(
                        child: IgnorePointer(
                          child: CustomPaint(
                            painter: _RetouchMagnifierPainter(
                              image: _previewDisplayImage!,
                              pointerNorm: _retouchActivePointerNorm!,
                              showBrushRing:
                                  _retouchSubTool == RetouchSubTool.erase &&
                                  _eraseSelectionMode ==
                                      EraseSelectionMode.brush,
                              brushRadiusNorm: _retouchEraseBrushNorm,
                            ),
                          ),
                        ),
                      ),

                    if (_tabController.index == 3 &&
                        _retouchScale > 1.05 &&
                        !_isLoadingImage)
                      Positioned(
                        bottom: _retouchRenderingPreview ? 46 : 12,
                        child: GestureDetector(
                          onTap: _resetRetouchViewport,
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 5,
                            ),
                            decoration: BoxDecoration(
                              color: zc.surfaceElevated.withAlpha(235),
                              borderRadius: BorderRadius.circular(16),
                              border: Border.all(color: zc.outline),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  Icons.zoom_out_map,
                                  size: 13,
                                  color: zc.accent,
                                ),
                                const SizedBox(width: 4),
                                Text(
                                  '${_retouchScale.toStringAsFixed(1)}× · ${l10n.retouchZoomReset}',
                                  style: TextStyle(
                                    color: zc.textPrimary,
                                    fontSize: 10.5,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),

                    if (_retouchRenderingPreview && !_isLoadingImage)
                      Positioned(
                        bottom: 12,
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 5,
                          ),
                          decoration: BoxDecoration(
                            color: zc.surfaceElevated.withAlpha(230),
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(color: zc.outline),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              SizedBox(
                                width: 12,
                                height: 12,
                                child: CircularProgressIndicator(
                                  strokeWidth: 1.8,
                                  color: zc.accent,
                                ),
                              ),
                              const SizedBox(width: 6),
                              Text(
                                l10n.retouchProcessingHint,
                                style: TextStyle(
                                  fontSize: 10.5,
                                  color: zc.textPrimary,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),

                    if (_isLoadingImage)
                      Center(
                        child: CircularProgressIndicator(color: zc.accent),
                      ),

                    if (_decodedImage == null && !_isLoadingImage)
                      Positioned(
                        bottom: 16,
                        child: ZButton(
                          label: l10n.wmPickPhotoEmptyPrompt,
                          icon: ZIcons.image,
                          variant: ZButtonVariant.glassProminent,
                          onTap: _pickImageFromGallery,
                        ),
                      ),
                  ],
                ),
              ),
            );

            final wide =
                context.zb.isTwoPane ||
                (constraints.maxWidth >= kAdaptiveRailBreakpoint &&
                    constraints.maxHeight < 390);
            final dock = ZDockInsets.bottomOf(context);
            final inspector = ZWorkspaceInspector(
              collapsed: !wide && !_inspectorExpanded,
              bottomClearance: dock,
              toggle: wide
                  ? null
                  : ZInspectorToggle(
                      expanded: _inspectorExpanded,
                      onTap: () => setState(
                        () => _inspectorExpanded = !_inspectorExpanded,
                      ),
                    ),
              toolbar: ZWorkspaceTabs(
                controller: _tabController,
                scrollable: true,
                tabs: [
                  Tab(text: l10n.wmDockTemplate),
                  Tab(text: l10n.wmDockPresetGrade),
                  Tab(text: l10n.wmDockSpektrafilm),
                  Tab(text: l10n.wmDockRetouch),
                  Tab(
                    key: const ValueKey('watermark-denoise-tab'),
                    text: l10n.editorToolDenoise,
                  ),
                  Tab(text: l10n.wmDockGeometry),
                ],
              ),
              body: TabBarView(
                controller: _tabController,
                physics: const NeverScrollableScrollPhysics(),
                children: [
                  _buildTemplateSelectorPanel(wide: wide),
                  _buildPresetGradePanel(wide: wide),
                  _buildSpektrafilmPanel(),
                  _buildRetouchPanel(),
                  _buildDenoisePanel(),
                  _buildEditPanel(),
                ],
              ),
            );

            if (wide) {
              return Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Expanded(child: preview),
                  const VerticalDivider(width: 1),
                  SizedBox(
                    key: const ValueKey('adaptiveSidePanel'),
                    width: adaptiveSidePanelWidth(constraints.maxWidth),
                    child: inspector,
                  ),
                ],
              );
            }
            final inspectorHeight = math.min(
              _inspectorExpanded
                  ? _panelHeight(context) + 65 + dock
                  : 66 + dock,
              constraints.maxHeight * .72,
            );
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(child: preview),
                SizedBox(height: inspectorHeight, child: inspector),
              ],
            );
          },
        ),
      ),
    );
  }

  Widget _buildDenoisePanel() {
    final l10n = context.l10n;
    final enabled = _editController.denoiseEnabled;
    final pending = _isAnalyzingDenoise || _editController.denoisePending;
    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          FilledButton.icon(
            key: const ValueKey('watermark-denoise-apply'),
            onPressed:
                _decodedImage == null ||
                    _isLoadingImage ||
                    _isExporting ||
                    _isAnalyzingDenoise
                ? null
                : () async {
                    if (enabled) {
                      _editController.cancelDenoise();
                      return;
                    }
                    setState(() => _isAnalyzingDenoise = true);
                    try {
                      await _ensureFullDenoiseSource();
                      if (!mounted) return;
                      await _editController.analyzeDenoise(null);
                    } catch (e) {
                      if (mounted)
                        showZToast(context, '$e', tone: ZStatusTone.danger);
                    } finally {
                      if (mounted) setState(() => _isAnalyzingDenoise = false);
                    }
                  },
            icon: Icon(
              pending
                  ? Icons.hourglass_top
                  : enabled
                  ? Icons.check_circle
                  : Icons.blur_on,
            ),
            label: Text(
              pending
                  ? l10n.denoiseProcessing
                  : enabled
                  ? l10n.editorDenoiseEnabled
                  : l10n.editorDenoiseEnableAuto,
            ),
          ),
          if (enabled && _editController.modelReady && !pending) ...[
            const SizedBox(height: 12),
            Text(
              '${l10n.editorToolDenoise} ${_editController.value.denoiseStrength.round()}%',
            ),
            Slider(
              key: const ValueKey('watermark-denoise-strength'),
              value: _editController.value.denoiseStrength,
              min: 0,
              max: 100,
              divisions: 100,
              onChangeStart: (_) => _editController.beginGesture(),
              onChangeEnd: (_) => _editController.endGesture(),
              onChanged: _isExporting
                  ? null
                  : _editController.setDenoiseStrength,
            ),
          ],
          Text(l10n.editorDenoiseLocalHint),
          const SizedBox(height: 8),
          Text(
            l10n.editorDenoiseBackendHint,
            style: TextStyle(color: context.zc.textSecondary, fontSize: 12),
          ),
          if (_editController.renderError != null &&
              !_editController.denoiseRunning)
            Text(l10n.denoiseFailed),
          if (_isAnalyzingDenoise ||
              _editController.denoiseRunning ||
              (_editController.previewPending && enabled))
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Column(
                children: [
                  LinearProgressIndicator(
                    value: _editController.denoiseRunning
                        ? _editController.denoiseProgress
                        : null,
                  ),
                  if (_editController.denoiseRunning)
                    Text(
                      _editController.denoiseStage == 'cooling'
                          ? l10n.denoiseCooling
                          : '${_editController.denoiseStage == 'thermal-limited' ? l10n.denoiseThermalLimited : l10n.denoiseProcessing} ${(_editController.denoiseProgress * 100).round()}%',
                    ),
                  if (_editController.denoiseRunning)
                    TextButton(
                      onPressed: _editController.cancelModel,
                      child: Text(l10n.commonCancel),
                    ),
                ],
              ),
            ),
          if (enabled &&
              !_editController.modelReady &&
              !_editController.denoiseRunning &&
              !_isAnalyzingDenoise)
            TextButton(
              onPressed: _editController.runModel,
              child: Text(l10n.denoiseRetry),
            ),
          Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              TextButton(
                onPressed: enabled ? _editController.cancelDenoise : null,
                child: Text(l10n.commonReset),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildEditPanel() {
    final l10n = context.l10n;
    return Column(
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.end,
          children: [
            IconButton(
              tooltip: l10n.commonUndo,
              onPressed: _editController.canUndo ? _editController.undo : null,
              icon: const Icon(Icons.undo),
            ),
            IconButton(
              tooltip: l10n.commonRedo,
              onPressed: _editController.canRedo ? _editController.redo : null,
              icon: const Icon(Icons.redo),
            ),
            TextButton(
              onPressed: _editController.isDirty ? _editController.reset : null,
              child: Text(l10n.commonReset),
            ),
          ],
        ),
        Expanded(
          child: PhotoEditToolsPanel(
            controller: _editController,
            activeTool: _editTool,
            onToolChanged: (tool) {
              setState(() => _editTool = tool);
              _onTabChanged();
            },
            cropAspect: _editCropAspect,
            onCropAspectSelected: (aspect) =>
                applyCropAspect(_editController, aspect),
          ),
        ),
      ],
    );
  }

  Widget _buildTemplateSelectorPanel({bool wide = false}) {
    if (wide) {
      return _buildTabletTemplatePanel();
    }

    final zc = context.zc;
    final l10n = context.l10n;
    return ListView(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      children: [
        // 1. 上半部：横向模板胶片条（加宽卡片使完整版式名称清晰可见）
        SizedBox(
          height: 84,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            itemCount: WatermarkTemplate.values.length,
            separatorBuilder: (_, __) => const SizedBox(width: 8),
            itemBuilder: (context, index) {
              final t = WatermarkTemplate.values[index];
              return SizedBox(
                width: 172,
                child: WatermarkTemplateCard(
                  template: t,
                  isSelected: t == _selectedTemplate,
                  onTap: () => setState(() {
                    _selectedTemplate = t;
                    if (_cardColorOverride == null) {
                      _cardDark = t.defaultCardDark;
                    }
                    if (_textColorOverride == null) {
                      _textDark = t.defaultTextDark;
                    }
                  }),
                ),
              );
            },
          ),
        ),

        const SizedBox(height: 12),

        // 2. 中间：4 段内联子胶囊切换（含自由拖拽艺术字面板，即使无边框也能叠加艺术字）
        Container(
          padding: const EdgeInsets.all(3),
          decoration: BoxDecoration(
            color: zc.surface,
            borderRadius: BorderRadius.circular(ZRadius.pill),
            border: Border.all(color: zc.outline),
          ),
          child: Row(
            children: [
              _buildTemplateSubTabButton(
                3,
                l10n.wmSubArtText,
                Icons.auto_fix_high_outlined,
              ),
              _buildTemplateSubTabButton(
                0,
                l10n.wmSubPalette,
                Icons.palette_outlined,
              ),
              _buildTemplateSubTabButton(
                1,
                l10n.wmSubToggles,
                Icons.toggle_on_outlined,
              ),
              _buildTemplateSubTabButton(
                2,
                l10n.wmSubTypography,
                Icons.text_fields_outlined,
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),

        if (_templateSubTab == 3)
          _buildArtTextControlsPanel()
        else if (_selectedTemplate == WatermarkTemplate.none)
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: zc.accent.withAlpha(20),
              borderRadius: BorderRadius.circular(ZRadius.sm),
              border: Border.all(color: zc.accent.withAlpha(60)),
            ),
            child: Row(
              children: [
                Icon(Icons.check_circle_outline, color: zc.accent, size: 22),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        l10n.wmPureGradeModeTitle,
                        style: TextStyle(
                          color: zc.textPrimary,
                          fontSize: 13,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        l10n.wmPureGradeModeSub,
                        style: TextStyle(color: zc.textSecondary, fontSize: 11),
                      ),
                    ],
                  ),
                ),
                TextButton(
                  onPressed: () => _tabController.animateTo(1),
                  child: Text(
                    l10n.wmGoToGradeButton,
                    style: TextStyle(
                      color: zc.accent,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ],
            ),
          )
        else ...[
          // 3. 下半部：内联样式控件，零弹窗
          if (_templateSubTab == 0)
            WatermarkStyleControls(
              key: const ValueKey('wm-sub-palette'),
              section: WatermarkStyleSection.palette,
              onChanged: _syncStyleFromSettings,
            )
          else if (_templateSubTab == 1)
            WatermarkStyleControls(
              key: const ValueKey('wm-sub-toggles'),
              section: WatermarkStyleSection.toggles,
              onChanged: _syncStyleFromSettings,
            )
          else
            WatermarkStyleControls(
              key: const ValueKey('wm-sub-typography'),
              section: WatermarkStyleSection.typography,
              onChanged: _syncStyleFromSettings,
            ),
        ],
      ],
    );
  }

  /// 平板模式水印面板：支持「单列一行一种（带滚动条）」与「自适应高度分页」
  Widget _buildTabletTemplatePanel() {
    final zc = context.zc;
    final l10n = context.l10n;
    final isPaged = AppSettings.instance.tabletWatermarkViewPaged;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // 1. 顶部二级分段切换：[ 版式选择 (16) ] | [ 样式微调 ]
        Container(
          margin: const EdgeInsets.fromLTRB(12, 10, 12, 6),
          padding: const EdgeInsets.all(3),
          decoration: BoxDecoration(
            color: zc.surface,
            borderRadius: BorderRadius.circular(ZRadius.pill),
            border: Border.all(color: zc.outline),
          ),
          child: Row(
            children: [
              Expanded(
                child: InkWell(
                  onTap: () => setState(() => _tabletWatermarkSection = 0),
                  borderRadius: BorderRadius.circular(ZRadius.pill),
                  child: Container(
                    padding: const EdgeInsets.symmetric(vertical: 6),
                    decoration: BoxDecoration(
                      color: _tabletWatermarkSection == 0
                          ? zc.accent
                          : ZSwatch.transparent,
                      borderRadius: BorderRadius.circular(ZRadius.pill),
                    ),
                    child: Center(
                      child: Text(
                        '${l10n.wmTabletSectionTemplates} (${WatermarkTemplate.values.length})',
                        style: TextStyle(
                          color: _tabletWatermarkSection == 0
                              ? zc.onAccent
                              : zc.textSecondary,
                          fontSize: 11.5,
                          fontWeight: _tabletWatermarkSection == 0
                              ? FontWeight.bold
                              : FontWeight.w500,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              Expanded(
                child: InkWell(
                  onTap: () => setState(() => _tabletWatermarkSection = 1),
                  borderRadius: BorderRadius.circular(ZRadius.pill),
                  child: Container(
                    padding: const EdgeInsets.symmetric(vertical: 6),
                    decoration: BoxDecoration(
                      color: _tabletWatermarkSection == 1
                          ? zc.accent
                          : ZSwatch.transparent,
                      borderRadius: BorderRadius.circular(ZRadius.pill),
                    ),
                    child: Center(
                      child: Text(
                        l10n.wmTabletSectionStyle,
                        style: TextStyle(
                          color: _tabletWatermarkSection == 1
                              ? zc.onAccent
                              : zc.textSecondary,
                          fontSize: 11.5,
                          fontWeight: _tabletWatermarkSection == 1
                              ? FontWeight.bold
                              : FontWeight.w500,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),

        // 2. 主体区
        Expanded(
          child: _tabletWatermarkSection == 0
              ? _buildTabletTemplatePickerArea(isPaged)
              : _buildTabletStyleControlsArea(),
        ),
      ],
    );
  }

  Widget _buildTabletTemplatePickerArea(bool isPaged) {
    final zc = context.zc;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // 顶部视图模式切换工具栏：[ 一行一种列表 / 自适应屏幕高度分页 ]
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Flexible(
                child: Text(
                  _selectedTemplate.trLabel,
                  style: TextStyle(
                    color: zc.textSecondary,
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              _buildTabletViewModePill(
                isPaged: isPaged,
                onToggle: (val) {
                  setState(() {
                    AppSettings.instance.setTabletWatermarkViewPaged(val);
                  });
                },
              ),
            ],
          ),
        ),
        const SizedBox(height: 2),
        Expanded(
          child: isPaged
              ? _buildTabletWatermarkPagedView()
              : _buildTabletWatermarkVerticalList(),
        ),
      ],
    );
  }

  /// 平板模式水印版式单列列表（一行放一种，带可见滚动条）
  Widget _buildTabletWatermarkVerticalList() {
    const values = WatermarkTemplate.values;

    return Scrollbar(
      controller: _wmScrollController,
      thumbVisibility: true,
      interactive: true,
      child: ListView.separated(
        controller: _wmScrollController,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
        itemCount: values.length,
        separatorBuilder: (_, __) => const SizedBox(height: 6),
        itemBuilder: (context, index) {
          final t = values[index];
          final isSelected = t == _selectedTemplate;
          return _buildTabletWatermarkListRow(t, isSelected);
        },
      ),
    );
  }

  Widget _buildTabletWatermarkListRow(WatermarkTemplate t, bool isSelected) {
    final zc = context.zc;
    final l10n = context.l10n;

    return Material(
      color: ZSwatch.transparent,
      child: InkWell(
        onTap: () => setState(() {
          _selectedTemplate = t;
          if (_cardColorOverride == null) {
            _cardDark = t.defaultCardDark;
          }
          if (_textColorOverride == null) {
            _textDark = t.defaultTextDark;
          }
        }),
        borderRadius: BorderRadius.circular(ZRadius.sm),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
          decoration: BoxDecoration(
            color: isSelected ? zc.accent.withAlpha(28) : zc.surface,
            borderRadius: BorderRadius.circular(ZRadius.sm),
            border: Border.all(
              color: isSelected ? zc.accent : zc.outline,
              width: isSelected ? ZStroke.emphasis : ZStroke.hairline,
            ),
          ),
          child: Row(
            children: [
              // 示意线框
              WatermarkTemplateCard.schematic(
                context,
                t,
                isSelected,
                width: 58,
                height: 44,
              ),
              const SizedBox(width: 10),
              // 中间标题与描述
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      t.trLabel,
                      style: TextStyle(
                        color: isSelected ? zc.accent : zc.textPrimary,
                        fontSize: 12,
                        fontWeight: isSelected
                            ? FontWeight.bold
                            : FontWeight.w600,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 2),
                    Text(
                      t.trDescription,
                      style: TextStyle(
                        color: zc.textTertiary,
                        fontSize: 9.5,
                        height: 1.15,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              // 右侧选中状态与微调快捷入口
              if (isSelected)
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (t != WatermarkTemplate.none) ...[
                      InkWell(
                        onTap: () =>
                            setState(() => _tabletWatermarkSection = 1),
                        borderRadius: BorderRadius.circular(ZRadius.pill),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 6,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: zc.accent.withAlpha(35),
                            borderRadius: BorderRadius.circular(ZRadius.pill),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                l10n.wmTabletTuneAction,
                                style: TextStyle(
                                  color: zc.accent,
                                  fontSize: 9.5,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                              Icon(
                                Icons.arrow_forward_ios,
                                size: 8,
                                color: zc.accent,
                              ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(width: 6),
                    ],
                    Icon(Icons.check_circle, size: 18, color: zc.accent),
                  ],
                )
              else
                Icon(
                  Icons.radio_button_unchecked,
                  size: 18,
                  color: zc.textTertiary,
                ),
            ],
          ),
        ),
      ),
    );
  }

  /// 平板模式水印版式自适应屏幕高度分页
  Widget _buildTabletWatermarkPagedView() {
    const values = WatermarkTemplate.values;

    return LayoutBuilder(
      builder: (context, constraints) {
        final availH = constraints.maxHeight - 44;
        const cardH = 74.0;
        const spacing = 8.0;
        final rows = math.max(2, (availH / (cardH + spacing)).floor());
        const cols = 2;
        final itemsPerPage = rows * cols;
        final totalItems = values.length;
        final totalPages = math.max(1, (totalItems / itemsPerPage).ceil());
        final currentPage = _wmCurrentPage.clamp(0, totalPages - 1);

        return Column(
          children: [
            Expanded(
              child: PageView.builder(
                controller: _wmPageController,
                onPageChanged: (p) => setState(() => _wmCurrentPage = p),
                itemCount: totalPages,
                itemBuilder: (context, pageIndex) {
                  final start = pageIndex * itemsPerPage;
                  final end = math.min(start + itemsPerPage, totalItems);
                  final pageItems = values.sublist(start, end);

                  return Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 2,
                    ),
                    child: GridView.builder(
                      physics: const NeverScrollableScrollPhysics(),
                      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                        crossAxisCount: cols,
                        crossAxisSpacing: spacing,
                        mainAxisSpacing: spacing,
                        childAspectRatio:
                            (constraints.maxWidth - 20 - spacing) /
                            cols /
                            cardH,
                      ),
                      itemCount: pageItems.length,
                      itemBuilder: (context, i) {
                        final t = pageItems[i];
                        return WatermarkTemplateCard(
                          template: t,
                          isSelected: t == _selectedTemplate,
                          onTap: () => setState(() {
                            _selectedTemplate = t;
                            if (_cardColorOverride == null) {
                              _cardDark = t.defaultCardDark;
                            }
                            if (_textColorOverride == null) {
                              _textDark = t.defaultTextDark;
                            }
                          }),
                        );
                      },
                    ),
                  );
                },
              ),
            ),
            _buildTabletPaginationBar(
              currentPage: currentPage,
              totalPages: totalPages,
              onPrev: currentPage > 0
                  ? () => _wmPageController.previousPage(
                      duration: const Duration(milliseconds: 250),
                      curve: Curves.easeInOut,
                    )
                  : null,
              onNext: currentPage < totalPages - 1
                  ? () => _wmPageController.nextPage(
                      duration: const Duration(milliseconds: 250),
                      curve: Curves.easeInOut,
                    )
                  : null,
            ),
          ],
        );
      },
    );
  }

  Widget _buildTabletStyleControlsArea() {
    final zc = context.zc;
    final l10n = context.l10n;

    if (_selectedTemplate == WatermarkTemplate.none && _templateSubTab != 3) {
      return Column(
        children: [
          Container(
            margin: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
            padding: const EdgeInsets.all(3),
            decoration: BoxDecoration(
              color: zc.surface,
              borderRadius: BorderRadius.circular(ZRadius.pill),
              border: Border.all(color: zc.outline),
            ),
            child: Row(
              children: [
                _buildTemplateSubTabButton(
                  3,
                  l10n.wmSubArtText,
                  Icons.auto_fix_high_outlined,
                ),
                _buildTemplateSubTabButton(
                  0,
                  l10n.wmSubPalette,
                  Icons.palette_outlined,
                ),
              ],
            ),
          ),
          Expanded(
            child: Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.palette_outlined, size: 40, color: zc.accent),
                    const SizedBox(height: 12),
                    Text(
                      l10n.wmTabletPureGradeHint,
                      style: TextStyle(
                        color: zc.textPrimary,
                        fontSize: 13,
                        fontWeight: FontWeight.bold,
                      ),
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 6),
                    Text(
                      l10n.wmPureGradeModeSub,
                      style: TextStyle(color: zc.textSecondary, fontSize: 11),
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 16),
                    FilledButton.icon(
                      onPressed: () =>
                          setState(() => _tabletWatermarkSection = 0),
                      icon: const Icon(Icons.style_outlined, size: 16),
                      label: Text(l10n.wmTabletPureGradeAction),
                      style: FilledButton.styleFrom(
                        backgroundColor: zc.accent,
                        foregroundColor: zc.onAccent,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      );
    }

    return Column(
      children: [
        // 4 段子胶囊切换
        Container(
          margin: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
          padding: const EdgeInsets.all(3),
          decoration: BoxDecoration(
            color: zc.surface,
            borderRadius: BorderRadius.circular(ZRadius.pill),
            border: Border.all(color: zc.outline),
          ),
          child: Row(
            children: [
              _buildTemplateSubTabButton(
                3,
                l10n.wmSubArtText,
                Icons.auto_fix_high_outlined,
              ),
              _buildTemplateSubTabButton(
                0,
                l10n.wmSubPalette,
                Icons.palette_outlined,
              ),
              _buildTemplateSubTabButton(
                1,
                l10n.wmSubToggles,
                Icons.toggle_on_outlined,
              ),
              _buildTemplateSubTabButton(
                2,
                l10n.wmSubTypography,
                Icons.text_fields_outlined,
              ),
            ],
          ),
        ),
        const SizedBox(height: 4),
        Expanded(
          child: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
            child: _templateSubTab == 3
                ? _buildArtTextControlsPanel()
                : _templateSubTab == 0
                ? WatermarkStyleControls(
                    key: const ValueKey('wm-sub-palette'),
                    section: WatermarkStyleSection.palette,
                    onChanged: _syncStyleFromSettings,
                  )
                : _templateSubTab == 1
                ? WatermarkStyleControls(
                    key: const ValueKey('wm-sub-toggles'),
                    section: WatermarkStyleSection.toggles,
                    onChanged: _syncStyleFromSettings,
                  )
                : WatermarkStyleControls(
                    key: const ValueKey('wm-sub-typography'),
                    section: WatermarkStyleSection.typography,
                    onChanged: _syncStyleFromSettings,
                  ),
          ),
        ),
      ],
    );
  }

  /// 平板模式共享视图切换器（单列列表 / 自适应高度分页）
  Widget _buildTabletViewModePill({
    required bool isPaged,
    required ValueChanged<bool> onToggle,
  }) {
    final zc = context.zc;
    final l10n = context.l10n;

    return Container(
      padding: const EdgeInsets.all(2),
      decoration: BoxDecoration(
        color: zc.surface,
        borderRadius: BorderRadius.circular(ZRadius.pill),
        border: Border.all(color: zc.outline, width: ZStroke.hairline),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Tooltip(
            message: l10n.wmViewModeListTooltip,
            child: InkWell(
              onTap: () => onToggle(false),
              borderRadius: BorderRadius.circular(ZRadius.pill),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: !isPaged ? zc.accent : ZSwatch.transparent,
                  borderRadius: BorderRadius.circular(ZRadius.pill),
                ),
                child: Icon(
                  Icons.view_agenda_outlined,
                  size: 13,
                  color: !isPaged ? zc.onAccent : zc.textSecondary,
                ),
              ),
            ),
          ),
          Tooltip(
            message: l10n.wmViewModePagedTooltip,
            child: InkWell(
              onTap: () => onToggle(true),
              borderRadius: BorderRadius.circular(ZRadius.pill),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: isPaged ? zc.accent : ZSwatch.transparent,
                  borderRadius: BorderRadius.circular(ZRadius.pill),
                ),
                child: Icon(
                  Icons.auto_stories_outlined,
                  size: 13,
                  color: isPaged ? zc.onAccent : zc.textSecondary,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// 平板模式共享翻页控制条
  Widget _buildTabletPaginationBar({
    required int currentPage,
    required int totalPages,
    required VoidCallback? onPrev,
    required VoidCallback? onNext,
  }) {
    final zc = context.zc;
    final l10n = context.l10n;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
      decoration: BoxDecoration(
        color: zc.surface,
        border: Border(
          top: BorderSide(color: zc.outline, width: ZStroke.hairline),
        ),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          IconButton(
            tooltip: l10n.wmTabletPagePrev,
            onPressed: onPrev,
            icon: const Icon(Icons.chevron_left),
            visualDensity: VisualDensity.compact,
          ),
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                l10n.wmTabletPageIndicator(
                  (currentPage + 1).toString(),
                  totalPages.toString(),
                ),
                style: TextStyle(
                  color: zc.textSecondary,
                  fontSize: 11,
                  fontFamily: 'monospace',
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(width: 8),
              if (totalPages <= 8)
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: List.generate(totalPages, (i) {
                    final active = i == currentPage;
                    return Container(
                      width: active ? 10 : 5,
                      height: 5,
                      margin: const EdgeInsets.symmetric(horizontal: 2),
                      decoration: BoxDecoration(
                        color: active ? zc.accent : zc.outline,
                        borderRadius: BorderRadius.circular(ZRadius.pill),
                      ),
                    );
                  }),
                ),
            ],
          ),
          IconButton(
            tooltip: l10n.wmTabletPageNext,
            onPressed: onNext,
            icon: const Icon(Icons.chevron_right),
            visualDensity: VisualDensity.compact,
          ),
        ],
      ),
    );
  }

  Widget _buildTemplateSubTabButton(int index, String label, IconData icon) {
    final isSelected = _templateSubTab == index;
    final zc = context.zc;
    return Expanded(
      child: InkWell(
        onTap: () => setState(() => _templateSubTab = index),
        borderRadius: BorderRadius.circular(ZRadius.pill),
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 6),
          decoration: BoxDecoration(
            color: isSelected ? zc.accent : ZSwatch.transparent,
            borderRadius: BorderRadius.circular(ZRadius.pill),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                icon,
                size: 12,
                color: isSelected ? zc.onAccent : zc.textSecondary,
              ),
              const SizedBox(width: 2),
              Flexible(
                child: Text(
                  label,
                  style: TextStyle(
                    color: isSelected ? zc.onAccent : zc.textSecondary,
                    fontSize: 10.5,
                    fontWeight: isSelected ? FontWeight.bold : FontWeight.w500,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
