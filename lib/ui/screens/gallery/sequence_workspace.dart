import 'dart:async';
import 'dart:io';
import 'dart:isolate';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';
import 'package:video_player/video_player.dart';

import '../../../core/settings/app_settings.dart';
import '../../../engine/capture/camera_sequence_store.dart';
import '../../../engine/capture/sequence_photo_stack.dart';
import '../../../engine/editor/raw_processor_bridge.dart';
import '../../../engine/transfer/download_manager.dart';
import '../../../engine/transfer/export_history_manager.dart';
import '../../../engine/video/video_editor_bridge.dart';
import '../../../protocol/camera_driver.dart';
import '../../../protocol/camera_native_bridge.dart';
import '../../../l10n/sequence_l10n.dart';
import '../../design/design.dart';

class SequenceSource {
  SequenceSource({
    required this.display,
    this.raw,
    this.localFile,
    required this.thumbnail,
  });
  final CameraFileItem display;
  final CameraFileItem? raw;
  final Future<File> Function(bool preferRaw)? localFile;
  final Future<Uint8List> Function() thumbnail;
  late final Future<Uint8List> thumbnailBytes = thumbnail();
}

enum _SequenceOutput { video, pixels, stars }

enum _SequenceStage { sync, decode, align, render, save }

class SequenceWorkspace extends StatefulWidget {
  const SequenceWorkspace({
    super.key,
    required this.kind,
    required this.frames,
    this.downloadManager,
    required this.historyManager,
    required this.openFrame,
    this.edit,
  });

  final CameraSequenceKind kind;
  final List<SequenceSource> frames;
  final DownloadManager? downloadManager;
  final ExportHistoryManager historyManager;
  final ValueChanged<int> openFrame;
  final Future<void> Function(int? index, bool cover)? edit;

  @override
  State<SequenceWorkspace> createState() => _SequenceWorkspaceState();
}

class _SequenceWorkspaceState extends State<SequenceWorkspace>
    with SingleTickerProviderStateMixin {
  late final _selected = Set<int>.of(
    Iterable<int>.generate(widget.frames.length),
  );
  late final _available = Set<int>.of(_selected);
  var _mode = _SequenceOutput.video;
  late final TabController _modeTabs;
  late var _ratio = widget.frames.first.display.isPortrait ? '9:16' : '16:9';
  int _resolution = 1080;
  int _fps = 30;
  int _hold = 1;
  bool _crop = false;
  bool _busy = false;
  bool _cancelled = false;
  bool _encoding = false;
  bool _saving = false;
  bool _useRaw = false;
  bool _starTrails = false;
  VideoPlayerController? _videoPreview;
  List<File> _videoSources = const [];
  List<CameraFileItem> _videoItems = const [];
  Isolate? _alignmentWorker;
  Completer<PhotoStackResult?>? _alignment;
  _SequenceStage _stage = _SequenceStage.sync;
  (int, int)? _fullSize;
  double? _progress;
  String? _notice;
  PhotoStackResult? _preview;
  Directory? _previewDirectory;
  List<String> _originals = const [];
  String? _stackJob;

  (int, int) get _size => _sizeAt(_resolution);

  (int, int) _sizeAt(int resolution) {
    final long = (resolution * 16 ~/ 18) * 2;
    return switch (_ratio) {
      '9:16' => (resolution, long),
      '1:1' => (resolution, resolution),
      _ => (long, resolution),
    };
  }

  int get _bitrate =>
      (_size.$1 * _size.$2 * _fps * .18).round().clamp(3_000_000, 65_000_000);
  bool get _canReconstructDimensions {
    final size = _fullSize;
    return size == null || size.$1 * size.$2 * 6.25 > 100000000;
  }

  bool get _video => _mode == _SequenceOutput.video;
  bool get _valid =>
      !_busy &&
      _selected.length >= 2 &&
      (_video ||
          _selected.length <= (_mode == _SequenceOutput.stars ? 512 : 64));

  Future<File> _stageOriginal(
    SequenceSource frame,
    Directory job,
    int index,
    void Function(double) progress,
  ) async {
    final source = _useRaw ? frame.raw ?? frame.display : frame.display;
    final extension = source.fileName.split('.').last.toLowerCase();
    final staged = '${job.path}/source_$index.$extension';
    final local = frame.localFile;
    if (local != null) return (await local(_useRaw)).copy(staged);
    final manager = widget.downloadManager!;
    final key = ExportHistoryManager.sourceKey(
      source.storageId,
      source.fileName,
      source.size,
      source.captureDate,
    );
    final saved = widget.historyManager.findByRecordedSource(key);
    if (saved != null && saved.size == source.size) {
      try {
        return await (await widget.historyManager.ensureLocalFile(saved))
            .copy(staged);
      } on FileSystemException {
        // The original remains available on the card.
      }
    }
    final owner = cameraSequenceIdentity(manager.driver);
    if (owner == null) throw StateError('Camera unavailable');
    final part = await manager.downloadToTemp(
      source,
      isCancelled: () =>
          _cancelled || owner != cameraSequenceIdentity(manager.driver),
      suffix: '_sequence_${job.path.split(Platform.pathSeparator).last}_$index',
      onProgress: progress,
    );
    if (part == null) throw StateError('Missing original');
    try {
      if (_cancelled) throw StateError('Cancelled');
      final public = await CameraNativeBridge.saveMediaToGallery(
        part.path,
        source.fileName,
        subDir: AppSettings.instance.exportFolder,
      );
      if (public == null || public.isEmpty) throw StateError('Save failed');
      await widget.historyManager.recordSource(key, public);
      widget.historyManager.registerExported(
        source.fileName,
        part,
        public,
        ExportHistoryManager.parseCapturedAt(source.effectiveCaptureDate),
      );
      return await part.copy(staged);
    } finally {
      if (await part.exists()) await part.delete();
    }
  }

  @override
  void initState() {
    super.initState();
    _modeTabs = TabController(
      length: _SequenceOutput.values.length,
      initialIndex: _mode.index,
      vsync: this,
    )..addListener(_onModeChanged);
  }

  void _onModeChanged() {
    final mode = _SequenceOutput.values[_modeTabs.index];
    if (mode != _mode) _change(() => _mode = mode);
  }

  void _change(VoidCallback action) => setState(() {
    action();
    _discardPreview();
    _notice = null;
  });

  void _cancel() {
    _cancelled = true;
    _alignmentWorker?.kill(priority: Isolate.immediate);
    if (_alignment case final result? when !result.isCompleted) {
      result.complete(null);
    }
    if (_encoding) unawaited(VideoEditorBridge.cancel());
    if (_stackJob case final job?) {
      unawaited(
        CameraNativeBridge.cancelPhotoStack(job).catchError((Object _) {}),
      );
    }
  }

  void _updateProgress(_SequenceStage stage, [double? value]) {
    if (mounted && !_cancelled) {
      setState(() {
        _stage = stage;
        _progress = value;
      });
    }
  }

  Future<PhotoStackResult?> _align(PhotoStackInput input) async {
    final inbox = ReceivePort();
    final errors = ReceivePort();
    final result = Completer<PhotoStackResult?>();
    _alignment = result;
    final messages = inbox.listen((message) {
      if (message is double) {
        _updateProgress(_SequenceStage.align, message);
      } else if (!result.isCompleted) {
        result.complete((message as (PhotoStackResult?,)).$1);
      }
    });
    final failures = errors.listen((message) {
      if (!result.isCompleted) result.completeError(StateError('$message'));
    });
    try {
      _alignmentWorker = await Isolate.spawn(runStackPreview, (
        inbox.sendPort,
        input,
      ), onError: errors.sendPort);
      if (_cancelled) _alignmentWorker?.kill(priority: Isolate.immediate);
      return await result.future;
    } finally {
      await messages.cancel();
      await failures.cancel();
      inbox.close();
      errors.close();
      _alignmentWorker = null;
      _alignment = null;
    }
  }

  @override
  void dispose() {
    _cancel();
    _modeTabs.dispose();
    if (!_busy) _discardPreview();
    super.dispose();
  }

  Future<void> _run() async {
    if (!_valid) return;
    final strings = SequenceText.of(context);
    final chosen = _selected.toList()..sort();
    final selectedFiles = [
      for (final index in chosen)
        if (_useRaw)
          widget.frames[index].raw ?? widget.frames[index].display
        else
          widget.frames[index].display,
    ];
    Directory? work;
    setState(() {
      _busy = true;
      _cancelled = false;
      _notice = null;
      _progress = 0;
      _stage = _SequenceStage.sync;
      _discardPreview();
    });
    try {
      final temp = await getTemporaryDirectory();
      final jobDirectory = await temp.createTemp('zync-sequence-');
      work = jobDirectory;
      final paths = <String>[];
      final originals = <String>[];
      final localFiles = <File>[];
      for (var i = 0; i < selectedFiles.length; i++) {
        if (_cancelled) return;
        localFiles.add(
          await _stageOriginal(widget.frames[chosen[i]], jobDirectory, i, (
            value,
          ) {
            _updateProgress(
              _SequenceStage.sync,
              (i + value) / selectedFiles.length,
            );
          }),
        );
        _updateProgress(_SequenceStage.sync, (i + 1) / selectedFiles.length);
      }
      if (_video) {
        final output = File('${jobDirectory.path}/preview.mp4');
        final (width, height) = _sizeAt(360);
        await _encodeVideo(
          selectedFiles,
          localFiles,
          output,
          width,
          height,
          1_500_000,
          draft: true,
        );
        if (_cancelled || !mounted) return;
        final player = VideoPlayerController.file(
          output,
          viewType: defaultTargetPlatform == TargetPlatform.android
              ? VideoViewType.platformView
              : VideoViewType.textureView,
        );
        try {
          await player.initialize();
          if (player.value.duration <= Duration.zero) {
            throw StateError('Empty preview duration');
          }
          if (_cancelled || !mounted) {
            await player.dispose();
            return;
          }
        } catch (_) {
          await player.dispose();
          rethrow;
        }
        setState(() {
          _videoPreview = player;
          _videoSources = localFiles;
          _videoItems = selectedFiles;
          _previewDirectory = jobDirectory;
        });
        work = null;
        return;
      }
      _updateProgress(_SequenceStage.decode, 0);
      for (var i = 0; i < selectedFiles.length; i++) {
        final source = selectedFiles[i];
        final part = localFiles[i];
        if (_cancelled) return;
        final target = File('${jobDirectory.path}/$i.png');
        var original = part;
        if (source.isRaw) {
          original = File('${jobDirectory.path}/original_$i.jpg');
          final raw = await RawProcessorBridge.renderFull(
            path: part.path,
            outputPath: original.path,
          );
          if (!await original.exists() || await original.length() == 0) {
            throw StateError(raw.error);
          }
          await part.delete();
        }
        originals.add(original.path);
        if (_cancelled) return;
        await _writeBoundedFrame(original, target, 1280);
        paths.add(target.path);
        _updateProgress(_SequenceStage.decode, (i + 1) / selectedFiles.length);
      }
      if (_cancelled || !mounted) return;
      _updateProgress(_SequenceStage.align, 0);
      final mode = switch (_mode) {
        _SequenceOutput.stars =>
          _starTrails ? PhotoStackMode.trails : PhotoStackMode.stars,
        _ => PhotoStackMode.pixels,
      };
      final result = await _align((paths: paths, mode: mode));
      if (_cancelled || !mounted) return;
      if (result == null) {
        setState(() => _notice = strings.alignmentFailed);
        return;
      }
      final dimensions = await CameraNativeBridge.photoDimensions(
        originals[result.registration.first.index],
      );
      if (_cancelled || !mounted) return;
      setState(() {
        _preview = result;
        _previewDirectory = jobDirectory;
        _originals = originals;
        _fullSize = dimensions == null
            ? null
            : result.estimateFullSize(dimensions[0], dimensions[1]);
      });
      work = null;
    } catch (error) {
      debugPrint('Sequence processing: $error');
      if (!_cancelled && mounted) {
        setState(() => _notice = strings.stageFailed(_stage.index));
      }
    } finally {
      _encoding = false;
      if (work != null) {
        try {
          await work.delete(recursive: true);
        } on FileSystemException catch (_) {}
      }
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _writeBoundedFrame(File source, File target, int maxEdge) async {
    final codec = await ui.instantiateImageCodecWithSize(
      await ui.ImmutableBuffer.fromFilePath(source.path),
      getTargetSize: (width, height) {
        final scale = math.min(1.0, maxEdge / math.max(width, height));
        return ui.TargetImageSize(
          width: (width * scale).round(),
          height: (height * scale).round(),
        );
      },
    );
    try {
      final frame = (await codec.getNextFrame()).image;
      try {
        final bytes = await frame.toByteData(format: ui.ImageByteFormat.png);
        if (bytes == null) throw StateError('Cannot decode image');
        await target.writeAsBytes(
          bytes.buffer.asUint8List(bytes.offsetInBytes, bytes.lengthInBytes),
        );
      } finally {
        frame.dispose();
      }
    } finally {
      codec.dispose();
    }
  }

  Future<void> _publish(File output, String name) async {
    if (!await output.exists() || await output.length() == 0)
      throw StateError('Empty output');
    _updateProgress(_SequenceStage.save);
    _saving = true;
    try {
      final saved = await CameraNativeBridge.saveMediaToGallery(
        output.path,
        name,
        subDir: AppSettings.instance.exportFolder,
      );
      if (saved == null || saved.isEmpty) throw StateError('Save failed');
      widget.historyManager.registerExported(name, output, saved);
      if (mounted) {
        final strings = SequenceText.of(context);
        setState(() => _notice = strings.saved);
      }
    } finally {
      _saving = false;
    }
  }

  Future<void> _encodeVideo(
    List<CameraFileItem> items,
    List<File> sources,
    File output,
    int width,
    int height,
    int bitrate, {
    bool draft = false,
  }) async {
    _updateProgress(_SequenceStage.decode, 0);
    final paths = <String>[];
    final converted = <File>[];
    StreamSubscription<double>? progress;
    try {
      for (final (index, source) in sources.indexed) {
        if (_cancelled) return;
        var frame = source;
        if (items[index].isRaw) {
          final result = await RawProcessorBridge.renderPreview(
            path: source.path,
            maxEdge: math.max(width, height),
          );
          if (result.failed) throw StateError(result.error);
          if (_cancelled) return;
          frame = File('${output.path}.$index.jpg');
          converted.add(frame);
          await frame.writeAsBytes(result.bytes);
        } else if (draft) {
          frame = File('${output.path}.$index.png');
          converted.add(frame);
          await _writeBoundedFrame(
            source,
            frame,
            _crop ? math.max(width, height) * 2 : math.max(width, height),
          );
        }
        paths.add(frame.path);
        _updateProgress(_SequenceStage.decode, (index + 1) / sources.length);
      }
      if (_cancelled) return;
      _updateProgress(_SequenceStage.render, 0);
      progress = VideoEditorBridge.progressStream.listen(
        (value) => _updateProgress(_SequenceStage.render, value),
      );
      _encoding = true;
      await VideoEditorBridge.exportPhotoSequence(
        paths: paths,
        outputPath: output.path,
        width: width,
        height: height,
        fps: _fps,
        framesPerPhoto: _hold,
        bitrate: bitrate,
        crop: _crop,
      );
    } finally {
      _encoding = false;
      await progress?.cancel();
      for (final file in converted) {
        try {
          await file.delete();
        } on FileSystemException {
          // A partially written frame may not have been created.
        }
      }
    }
  }

  Future<void> _saveVideo() async {
    final directory = _previewDirectory;
    if (directory == null || _videoSources.isEmpty || _busy) return;
    final strings = SequenceText.of(context);
    final (width, height) = _size;
    final name = 'SEQ_${DateTime.now().microsecondsSinceEpoch}.mp4';
    final output = File('${directory.path}/$name');
    setState(() {
      _busy = true;
      _cancelled = false;
      _notice = null;
      _stage = _SequenceStage.render;
      _progress = null;
    });
    try {
      await _videoPreview?.pause();
      if (!await VideoEditorBridge.supportsPhotoSequence(width, height, _fps)) {
        if (mounted && !_cancelled) {
          setState(() => _notice = strings.videoUnsupported);
        }
        return;
      }
      if (_cancelled) return;
      await _encodeVideo(
        _videoItems,
        _videoSources,
        output,
        width,
        height,
        _bitrate,
      );
      if (!_cancelled) await _publish(output, name);
    } catch (error) {
      debugPrint('Sequence video export: $error');
      if (mounted && !_cancelled) {
        setState(() => _notice = strings.stageFailed(_stage.index));
      }
    } finally {
      try {
        await output.delete();
      } on FileSystemException {
        // Cancellation may finish before the encoder creates a file.
      }
      if (mounted)
        setState(() => _busy = false);
      else
        _discardPreview();
    }
  }

  void _discardPreview() {
    final player = _videoPreview;
    _videoPreview = null;
    _videoSources = const [];
    _videoItems = const [];
    final directory = _previewDirectory;
    _preview = null;
    _fullSize = null;
    _previewDirectory = null;
    _originals = const [];
    if (directory != null || player != null) {
      unawaited(() async {
        await player?.dispose();
        try {
          await directory?.delete(recursive: true);
        } on FileSystemException catch (_) {}
      }());
    }
  }

  Future<void> _savePreview({
    bool full = false,
    bool superPixels = false,
  }) async {
    final preview = _preview;
    if (_busy || preview == null) return;
    final strings = SequenceText.of(context);
    setState(() {
      _busy = true;
      _cancelled = false;
      _progress = null;
      _stage = _SequenceStage.render;
      _notice = null;
    });
    File? file;
    Timer? poll;
    try {
      final dir = await getTemporaryDirectory();
      final extension = full ? 'png' : 'jpg';
      final name = 'SEQ_${DateTime.now().microsecondsSinceEpoch}.$extension';
      file = File('${dir.path}/$name');
      if (full) {
        _stackJob = name;
        poll = Timer.periodic(const Duration(milliseconds: 300), (_) async {
          try {
            final value = await CameraNativeBridge.photoStackProgress(name);
            if (_stackJob == name &&
                _stage == _SequenceStage.render &&
                value != null &&
                value >= (_progress ?? 0)) {
              _updateProgress(_SequenceStage.render, value);
            }
          } on Exception {
            // Keep the render available when progress reporting is absent.
          }
        });
        final dimensions = await CameraNativeBridge.renderPhotoStack(
          output: file.path,
          job: name,
          mode: superPixels
              ? 'superPixels'
              : _starTrails && _mode == _SequenceOutput.stars
              ? 'trails'
              : _mode.name,
          frames: [
            for (final sample in preview.registration)
              {'path': _originals[sample.index], 'x': sample.x, 'y': sample.y},
          ],
        );
        if (dimensions == null ||
            dimensions.length != 2 ||
            superPixels && dimensions[0] * dimensions[1] <= 100000000)
          throw StateError('No output dimensions');
      } else {
        await file.writeAsBytes(preview.bytes, flush: true);
      }
      if (!_cancelled) await _publish(file, name);
    } catch (error) {
      debugPrint('Photo stack export: $error');
      if (mounted && !_cancelled) {
        setState(
          () => _notice = superPixels
              ? strings.superPixelsFailed
              : full
              ? strings.fullFailed
              : strings.failed,
        );
      }
    } finally {
      poll?.cancel();
      _stackJob = null;
      if (file != null && await file.exists()) await file.delete();
      if (mounted) {
        setState(() => _busy = false);
      } else {
        _discardPreview();
      }
    }
  }

  Future<void> _edit(int? index, bool cover) async {
    final edit = widget.edit;
    if (_busy || edit == null) return;
    try {
      await edit(index, cover);
      if (!mounted) return;
      if (index == null) {
        Navigator.of(context).pop();
      } else if (!cover) {
        _change(() {
          _available.remove(index);
          _selected.remove(index);
        });
        if (_available.length < 2) Navigator.of(context).pop();
      }
    } catch (_) {
      if (mounted) setState(() => _notice = SequenceText.of(context).failed);
    }
  }

  Widget _frame(int index, SequenceText strings) {
    final source = widget.frames[index];
    final selected = _selected.contains(index);
    return Card(
      margin: EdgeInsets.zero,
      clipBehavior: Clip.antiAlias,
      child: Stack(
        fit: StackFit.expand,
        children: [
          InkWell(
            onTap: _busy ? null : () => widget.openFrame(index),
            child: FutureBuilder(
              future: source.thumbnailBytes,
              builder: (context, snap) => snap.hasData && snap.data!.isNotEmpty
                  ? Image.memory(snap.data!, fit: BoxFit.cover, cacheWidth: 320)
                  : const Icon(Icons.image_outlined),
            ),
          ),
          PositionedDirectional(
            top: 0,
            start: 0,
            child: Material(
              color: ZSwatch.pureBlack.withAlpha(138),
              borderRadius: BorderRadius.circular(24),
              child: Checkbox(
                value: selected,
                onChanged: _busy
                    ? null
                    : (value) => _change(() {
                        if (value == true) {
                          _selected.add(index);
                        } else {
                          _selected.remove(index);
                        }
                      }),
              ),
            ),
          ),
          if (widget.edit != null)
            PositionedDirectional(
              bottom: 0,
              end: 0,
              child: Material(
                color: ZSwatch.pureBlack.withAlpha(138),
                borderRadius: BorderRadius.circular(24),
                child: PopupMenuButton<bool>(
                  enabled: !_busy,
                  iconColor: ZSwatch.pureWhite,
                  onSelected: (cover) => _edit(index, cover),
                  itemBuilder: (_) => [
                    PopupMenuItem(value: true, child: Text(strings.cover)),
                    PopupMenuItem(value: false, child: Text(strings.remove)),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildModeTabs(SequenceText strings) {
    const labelInset = 4.0;
    final labels = [strings.video, strings.pixels, strings.stars];
    return ExcludeFocus(
      excluding: _busy,
      child: ExcludeSemantics(
        excluding: _busy,
        child: IgnorePointer(
          ignoring: _busy,
          child: LayoutBuilder(
            builder: (context, constraints) {
              final measure = TextPainter(
                textDirection: Directionality.of(context),
                textScaler: MediaQuery.textScalerOf(context),
                maxLines: 1,
              );
              final labelStyle = context.zt.label.copyWith(
                fontWeight: FontWeight.w700,
              );
              var widest = 0.0;
              for (final label in labels) {
                measure.text = TextSpan(text: label, style: labelStyle);
                measure.layout();
                widest = math.max(widest, measure.width);
              }
              measure.dispose();
              final requiredWidth =
                  ZSpace.md * 2 + labels.length * (widest + labelInset * 2);
              return ZWorkspaceTabs(
                controller: _modeTabs,
                scrollable: requiredWidth > constraints.maxWidth,
                labelPadding: const EdgeInsets.symmetric(
                  horizontal: labelInset,
                ),
                tabs: [for (final label in labels) Tab(text: label)],
              );
            },
          ),
        ),
      ),
    );
  }

  Widget _controls(SequenceText strings) {
    final seconds = _selected.length * _hold / _fps;
    final mb = seconds * _bitrate / 8e6;
    return ZGlass(
      radius: 20,
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _buildModeTabs(strings),
          const SizedBox(height: 8),
          if (_video) ...[
            Wrap(
              spacing: 16,
              children: [
                DropdownButton<int>(
                  value: _resolution,
                  onChanged: _busy
                      ? null
                      : (value) => _change(() => _resolution = value!),
                  items: const [
                    DropdownMenuItem(value: 720, child: Text('720p')),
                    DropdownMenuItem(value: 1080, child: Text('1080p')),
                    DropdownMenuItem(value: 2160, child: Text('4K')),
                  ],
                ),
                DropdownButton<String>(
                  value: _ratio,
                  onChanged: _busy
                      ? null
                      : (value) => _change(() => _ratio = value!),
                  items: [
                    for (final ratio in ['16:9', '9:16', '1:1'])
                      DropdownMenuItem(value: ratio, child: Text(ratio)),
                  ],
                ),
                DropdownButton<int>(
                  value: _fps,
                  onChanged: _busy
                      ? null
                      : (value) => _change(() {
                          _fps = value!;
                          _hold = _hold.clamp(1, _fps * 5);
                        }),
                  items: [
                    for (final fps in [24, 25, 30, 60])
                      DropdownMenuItem(value: fps, child: Text('$fps fps')),
                  ],
                ),
              ],
            ),
            Text('${strings.hold} · ${(_hold / _fps).toStringAsFixed(2)} s'),
            Slider(
              value: _hold.toDouble(),
              min: 1,
              max: _fps * 5.0,
              divisions: _fps * 5 - 1,
              onChanged: _busy
                  ? null
                  : (value) => _change(() => _hold = value.round()),
            ),
            Material(
              type: MaterialType.transparency,
              child: SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(strings.crop),
                value: _crop,
                onChanged: _busy
                    ? null
                    : (value) => _change(() => _crop = value),
              ),
            ),
            Text(
              '${seconds.toStringAsFixed(2)} s · ~${mb.toStringAsFixed(1)} MB',
            ),
          ] else ...[
            Text(
              _mode == _SequenceOutput.stars
                  ? strings.starHint
                  : strings.pixelHint,
            ),
            if (_mode == _SequenceOutput.stars)
              Material(
                type: MaterialType.transparency,
                child: SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(strings.starTrails),
                  value: _starTrails,
                  onChanged: _busy
                      ? null
                      : (value) => _change(() => _starTrails = value),
                ),
              ),
          ],
          if (widget.frames.any((source) => source.raw != null))
            Material(
              type: MaterialType.transparency,
              child: SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(strings.raw),
                value: _useRaw,
                onChanged: _busy
                    ? null
                    : (value) => _change(() => _useRaw = value),
              ),
            ),
          if (_busy) ...[
            const SizedBox(height: 12),
            Text(strings.stage(_stage.index)),
            const SizedBox(height: 6),
            LinearProgressIndicator(value: _progress),
            if (!_saving)
              TextButton(
                onPressed: _cancelled ? null : () => setState(_cancel),
                child: Text(strings.cancel),
              ),
          ],
          if (_notice case final notice?)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(notice),
            ),
          const SizedBox(height: 12),
          FilledButton(
            onPressed: _valid ? _run : null,
            child: Text(strings.preview),
          ),
          if (_videoPreview case final player?) ...[
            const SizedBox(height: 12),
            Text(strings.draftVideo),
            AspectRatio(
              aspectRatio: player.value.aspectRatio,
              child: VideoPlayer(player),
            ),
            ValueListenableBuilder<VideoPlayerValue>(
              valueListenable: player,
              builder: (context, value, _) => Row(
                children: [
                  IconButton(
                    tooltip: value.isPlaying ? strings.pause : strings.play,
                    icon: Icon(
                      value.isPlaying ? Icons.pause : Icons.play_arrow,
                    ),
                    onPressed: () async {
                      if (value.isPlaying) {
                        await player.pause();
                      } else {
                        if (value.position >= value.duration)
                          await player.seekTo(Duration.zero);
                        await player.play();
                      }
                    },
                  ),
                  Expanded(
                    child: VideoProgressIndicator(player, allowScrubbing: true),
                  ),
                ],
              ),
            ),
            FilledButton.tonal(
              onPressed: _busy ? null : _saveVideo,
              child: Text(strings.export),
            ),
          ],
          if (_preview case final preview?) ...[
            const SizedBox(height: 12),
            InteractiveViewer(
              maxScale: 5,
              child: Image.memory(preview.bytes, fit: BoxFit.contain),
            ),
            Text(
              strings.stackFrames(
                preview.used,
                _selected.length - preview.used,
              ),
            ),
            if (_fullSize case final size?)
              Text(strings.estimatedSize(size.$1, size.$2)),
            FilledButton.tonal(
              onPressed: _busy ? null : () => _savePreview(full: true),
              child: Text(strings.exportFull),
            ),
            if (_mode == _SequenceOutput.pixels)
              FilledButton.tonal(
                onPressed:
                    _busy || preview.used < 7 || !_canReconstructDimensions
                    ? null
                    : () => _savePreview(full: true, superPixels: true),
                child: Text(strings.superPixels),
              ),
            if (_mode == _SequenceOutput.pixels &&
                (preview.used < 7 || !_canReconstructDimensions))
              Text(
                preview.used < 7
                    ? strings.superPixelsFrameCount
                    : strings.superPixelsSize,
              ),
            TextButton(
              onPressed: _busy ? null : _savePreview,
              child: Text(strings.exportPreview),
            ),
          ],
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final strings = SequenceText.of(context);
    return PopScope(
      canPop: !_busy,
      child: Scaffold(
        appBar: AppBar(
          title: Text(
            '${strings.title(widget.kind)} · ${_selected.length}/${_available.length}',
          ),
          actions: [
            if (widget.edit != null)
              IconButton(
                tooltip: strings.split,
                icon: const Icon(Icons.link_off_rounded),
                onPressed: _busy
                    ? null
                    : () async {
                        final confirmed = await showZDialog<bool>(
                          context: context,
                          builder: (context) => ZDialog(
                            title: strings.split,
                            actions: [
                              TextButton(
                                onPressed: () => Navigator.pop(context),
                                child: Text(strings.cancel),
                              ),
                              FilledButton(
                                onPressed: () => Navigator.pop(context, true),
                                child: Text(strings.split),
                              ),
                            ],
                          ),
                        );
                        if (confirmed == true && mounted)
                          await _edit(null, false);
                      },
              ),
          ],
        ),
        body: SafeArea(
          child: LayoutBuilder(
            builder: (context, constraints) {
              final expanded = constraints.maxWidth >= 840;
              final grid = SliverGrid(
                gridDelegate: SliverGridDelegateWithMaxCrossAxisExtent(
                  maxCrossAxisExtent: expanded ? 150 : 132,
                  crossAxisSpacing: 4,
                  mainAxisSpacing: 4,
                ),
                delegate: SliverChildBuilderDelegate(
                  (context, index) =>
                      _frame(_available.elementAt(index), strings),
                  childCount: _available.length,
                ),
              );
              if (!expanded) {
                return CustomScrollView(
                  slivers: [
                    SliverPadding(
                      padding: const EdgeInsets.all(12),
                      sliver: grid,
                    ),
                    SliverToBoxAdapter(
                      child: Padding(
                        padding: const EdgeInsets.all(12),
                        child: _controls(strings),
                      ),
                    ),
                  ],
                );
              }
              return Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Expanded(
                    child: CustomScrollView(
                      slivers: [
                        SliverPadding(
                          padding: const EdgeInsets.all(12),
                          sliver: grid,
                        ),
                      ],
                    ),
                  ),
                  SizedBox(
                    width: 340,
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.all(12),
                      child: _controls(strings),
                    ),
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}
