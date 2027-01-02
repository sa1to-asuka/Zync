part of '../gallery_screen.dart';

/// 本地历史导出照片全屏大图预览器。
class FullScreenLocalImageViewer extends StatefulWidget {
  final List<ExportedMediaItem> items;
  final int initialIndex;
  final Function(
    ExportedMediaItem item,
    Uint8List imageBytes, {
    String? rawPath,
  })?
  onOpenWatermark;
  final Future<bool> Function(ExportedMediaItem item)? onDelete;

  const FullScreenLocalImageViewer({
    super.key,
    required this.items,
    required this.initialIndex,
    this.onOpenWatermark,
    this.onDelete,
  });

  @override
  State<FullScreenLocalImageViewer> createState() =>
      _FullScreenLocalImageViewerState();
}

class _FullScreenLocalImageViewerState extends State<FullScreenLocalImageViewer>
    with _PhotoViewerPresentation<FullScreenLocalImageViewer> {
  late final PageController _pageController;
  late int _currentIndex;

  /// 可删除的可变副本（widget.items 是只读快照）。
  late final List<ExportedMediaItem> _items;

  @override
  void initState() {
    super.initState();
    _items = List<ExportedMediaItem>.from(widget.items);
    _currentIndex = widget.initialIndex;
    _pageController = PageController(initialPage: widget.initialIndex);
  }

  /// 删除当前这张（仅本地相册，不影响相机存储卡）。
  Future<void> _handleDeleteCurrent() async {
    if (_items.isEmpty) return;
    final index = _currentIndex.clamp(0, _items.length - 1);
    final item = _items[index];
    final l10n = context.l10n;

    if (AppSettings.instance.confirmDelete) {
      final confirmed = await _confirmViewerDelete(context, item.fileName);
      if (confirmed != true || !mounted) return;
    }

    final ok =
        await (widget.onDelete?.call(item) ??
            ExportHistoryManager().deleteItem(item));
    if (!mounted) return;
    if (!ok) {
      showZToast(
        context,
        l10n.galleryDeleteFailedToast,
        tone: ZStatusTone.danger,
      );
      return;
    }

    AppSettings.instance.setGalleryPhotoFavorite(item.favoriteKey, false);

    setState(() {
      _items.removeAt(index);
      _currentIndex = _items.isEmpty ? 0 : index.clamp(0, _items.length - 1);
    });
    if (_items.isEmpty) {
      Navigator.pop(context);
      return;
    }
    if (_pageController.hasClients) _pageController.jumpToPage(_currentIndex);
  }

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  /// 编辑：进入全屏图片编辑器（裁切/旋转/透视/扭曲/自由变换）。
  Future<void> _handleOpenEditor(ExportedMediaItem item) async {
    if (!item.isJpeg && !item.isPng) return;
    final l10n = context.l10n;
    try {
      final localFile = await ExportHistoryManager().ensureLocalFile(item);
      final bytes = await localFile.readAsBytes();
      if (!mounted) return;
      final result = await Navigator.push<PhotoEditResult>(
        context,
        MaterialPageRoute(
          builder: (ctx) => PhotoEditorScreen(item: item, bytes: bytes),
        ),
      );
      if (result == null || !mounted) return;
      await ExportHistoryManager().refresh();
      if (!mounted) return;
      setState(() {});
      final label = result.overwriteFallback
          ? l10n.editorOverwriteFallbackToast
          : result.mode == PhotoEditSaveMode.overwrite
          ? l10n.editorOverwrittenToast
          : l10n.editorSavedAsNewToast;
      showZToast(context, label, tone: ZStatusTone.success);
    } catch (e) {
      if (mounted) {
        showZToast(
          context,
          l10n.galleryOpenEditorFailedToast('$e'),
          tone: ZStatusTone.danger,
        );
      }
    }
  }

  /// 去调色：读取本地原图并进入水印工坊调色（RAW 用内嵌 JPEG 预览）
  Future<void> _handleOpenFilter(ExportedMediaItem item) async {
    final l10n = context.l10n;
    try {
      final localFile = await ExportHistoryManager().ensureLocalFile(item);
      var bytes = await localFile.readAsBytes();
      if (item.isRaw) {
        final preview = await RawPreviewExtractor.extractEmbeddedJpeg(bytes);
        if (preview == null) {
          if (mounted) {
            showZToast(
              context,
              l10n.galleryRawNoEmbeddedPreviewToast,
              tone: ZStatusTone.warning,
            );
          }
          return;
        }
        bytes = preview;
      }
      if (mounted) {
        Navigator.pop(context);
        widget.onOpenWatermark?.call(item, bytes);
      }
    } catch (e) {
      if (mounted) {
        showZToast(
          context,
          l10n.galleryLocalUnreadableToast('$e'),
          tone: ZStatusTone.danger,
        );
      }
    }
  }

  Future<void> _share(ExportedMediaItem item) async {
    try {
      final file = await ExportHistoryManager().ensureLocalFile(item);
      if (!mounted) return;
      final shared = await CameraNativeBridge.shareFile(
        file.path,
        title: item.fileName,
      );
      if (!shared && mounted) {
        showZToast(
          context,
          context.l10n.galleryShareFailed,
          tone: ZStatusTone.danger,
        );
      }
    } catch (error) {
      if (mounted) {
        showZToast(
          context,
          context.l10n.galleryLocalUnreadableToast('$error'),
          tone: ZStatusTone.danger,
        );
      }
    }
  }

  Future<void> _showExifDetails(ExportedMediaItem item) async {
    final l10n = context.l10n;
    final metadata = await _readExportInspectorExif(item, () => mounted);
    if (!mounted) return;
    final palette = context.zc;
    final details = <(String, String)>[
      (l10n.collageFileSize, '${item.fileName} (${item.sizeFormatted})'),
      if (metadata?.capturedDate.isNotEmpty == true)
        (l10n.wmStyleShowDate, metadata!.capturedDate),
      if (metadata?.titleText.isNotEmpty == true)
        (l10n.galleryExifCamera, metadata!.titleText),
      if (metadata?.lensModel.isNotEmpty == true)
        (l10n.galleryExifLens, metadata!.lensModel),
      if (metadata?.shutterSpeed.isNotEmpty == true)
        (l10n.galleryExifShutter, metadata!.shutterSpeed),
      if (metadata?.aperture.isNotEmpty == true)
        (l10n.galleryExifAperture, metadata!.aperture),
      if (metadata?.iso.isNotEmpty == true) (l10n.captureIso, metadata!.iso),
      if (metadata?.focalLength.isNotEmpty == true)
        (l10n.galleryExifFocal, metadata!.focalLength),
      if (metadata?.hasGps == true) ('GPS', metadata!.gpsSummary),
    ];
    showZSheet<void>(
      context: context,
      builder: (ctx) => SingleChildScrollView(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                l10n.galleryExifDetailSheetTitle,
                style: TextStyle(
                  color: palette.textPrimary,
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 12),
              for (final row in details)
                ListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  title: Text(
                    row.$1,
                    style: TextStyle(color: palette.textTertiary, fontSize: 12),
                  ),
                  subtitle: Text(
                    row.$2,
                    style: TextStyle(
                      color: palette.textPrimary,
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final dark = ZyncPalette.dark;
    final l10n = context.l10n;
    if (_items.isEmpty) {
      return Scaffold(
        backgroundColor: dark.bg,
        appBar: AppBar(backgroundColor: dark.bg),
        body: Center(
          child: Text(
            l10n.galleryNoPhotos,
            style: TextStyle(color: dark.textSecondary),
          ),
        ),
      );
    }

    final curItem = _items[_currentIndex.clamp(0, _items.length - 1)];
    final totalCount = _items.length;
    final favoriteKey = curItem.favoriteKey;
    final favorited = AppSettings.instance.isGalleryPhotoFavorite(favoriteKey);

    return photoCanvas([
      // 1. 暗房画布全屏滑动预览
      Positioned.fill(
        child: _ZoomablePhoto(
          key: ValueKey(_items.length),
          pages: _pageController,
          onTap: toggleControls,
          controls: controlsVisible,
          local: curItem,
          child: PageView.builder(
            physics: const NeverScrollableScrollPhysics(),
            controller: _pageController,
            itemCount: totalCount,
            onPageChanged: (idx) => setState(() => _currentIndex = idx),
            itemBuilder: (context, index) {
              final old = _items[index];
              final item =
                  ExportHistoryManager().items.where((e) {
                    return e.mediaUri == old.mediaUri &&
                        e.fileName == old.fileName;
                  }).firstOrNull ??
                  old;
              return ExportedMediaImage(
                key: ValueKey(item.mediaUri ?? item.file.path),
                item: item,
                fit: BoxFit.contain,
                cacheWidth: _viewerPreviewCacheWidth(context),
                errorBuilder: (_, __, ___) => Icon(
                  Icons.broken_image,
                  color: dark.textTertiary,
                  size: 64,
                ),
              );
            },
          ),
        ),
      ),

      _ViewerChrome(
        visible: controlsVisible,
        name: curItem.fileName,
        pageLabel: '${_currentIndex + 1} / $totalCount',
        date: curItem.galleryTime,
        onInfo: () => _showExifDetails(curItem),
        onDelete: _handleDeleteCurrent,
        actions: [
          if (!_hasWidePhotoChrome(context))
            _ViewerAction(
              ZIcons.share,
              l10n.pcShareAction,
              () => _share(curItem),
            ),
          if (curItem.isJpeg || curItem.isPng)
            _ViewerAction(
              ZIcons.edit,
              l10n.commonEdit,
              () => _handleOpenEditor(curItem),
            ),
          _ViewerAction(
            ZIcons.grade,
            l10n.galleryActionGradeShort,
            () => _handleOpenFilter(curItem),
          ),
          if (!_hasWidePhotoChrome(context))
            _ViewerAction(
              favorited
                  ? Icons.favorite_rounded
                  : Icons.favorite_border_rounded,
              favorited
                  ? l10n.galleryUnfavoritePhoto
                  : l10n.galleryFavoritePhoto,
              () => setState(() {
                AppSettings.instance.setGalleryPhotoFavorite(
                  favoriteKey,
                  !favorited,
                );
              }),
              selected: favorited,
            ),
        ],
      ),
    ]);
  }
}

/// 本地历史导出视频全屏播放器
class FullScreenExportedVideoViewer extends StatefulWidget {
  final ExportedMediaItem item;
  final Future<bool> Function(ExportedMediaItem item)? onDelete;

  const FullScreenExportedVideoViewer({
    super.key,
    required this.item,
    this.onDelete,
  });

  @override
  State<FullScreenExportedVideoViewer> createState() =>
      _FullScreenExportedVideoViewerState();
}

class _FullScreenExportedVideoViewerState
    extends State<FullScreenExportedVideoViewer> {
  VideoPlayerController? _controller;
  bool _isLoading = true;
  bool _showControls = true;
  bool _actionInProgress = false;
  Timer? _hideTimer;

  bool get _canPlay {
    final value = _controller?.value;
    return value != null &&
        value.isInitialized &&
        !value.hasError &&
        value.duration > Duration.zero &&
        !value.size.isEmpty;
  }

  @override
  void initState() {
    super.initState();
    unawaited(_initVideo());
  }

  Future<VideoPlayerController?> _startPlayer(
    VideoPlayerController controller,
  ) async {
    try {
      await controller.initialize().timeout(const Duration(seconds: 15));
      final value = controller.value;
      if (mounted &&
          !value.hasError &&
          value.duration > Duration.zero &&
          !value.size.isEmpty) {
        await controller.play();
        if (mounted && !controller.value.hasError) return controller;
      }
    } catch (e) {
      AppLogManager.instance.add('Video playback initialization failed: $e');
    }
    await controller.dispose();
    return null;
  }

  Future<void> _initVideo() async {
    _hideTimer?.cancel();
    final previous = _controller;
    previous?.removeListener(_onControllerUpdate);
    setState(() {
      _controller = null;
      _isLoading = true;
      _showControls = true;
    });
    await previous?.dispose();
    if (!mounted) return;

    VideoPlayerController? player;
    final uri = widget.item.mediaUri;
    final isAndroid = defaultTargetPlatform == TargetPlatform.android;
    final viewType = isAndroid
        ? VideoViewType.platformView
        : VideoViewType.textureView;
    if (isAndroid && uri != null && uri.startsWith('content://')) {
      player = await _startPlayer(
        VideoPlayerController.contentUri(Uri.parse(uri), viewType: viewType),
      );
    }
    if (mounted && player == null) {
      try {
        final file = await ExportHistoryManager().ensureLocalFile(widget.item);
        if (mounted) {
          player = await _startPlayer(
            VideoPlayerController.file(file, viewType: viewType),
          );
        }
      } catch (e) {
        AppLogManager.instance.add('Could not open exported video: $e');
      }
    }
    if (!mounted) {
      await player?.dispose();
      return;
    }
    player?.addListener(_onControllerUpdate);
    setState(() {
      _controller = player;
      _isLoading = false;
    });
    _startHideTimer();
  }

  void _onControllerUpdate() {
    if (!mounted) return;
    if (_controller?.value.hasError ?? false) {
      _hideTimer?.cancel();
      setState(() => _showControls = true);
    } else {
      setState(() {});
    }
  }

  Future<void> _withLocalVideo(Future<void> Function(File) action) async {
    if (_actionInProgress) return;
    setState(() => _actionInProgress = true);
    try {
      final file = await ExportHistoryManager().ensureLocalFile(widget.item);
      if (mounted) await action(file);
    } catch (e) {
      AppLogManager.instance.add('Could not access exported video: $e');
      if (mounted) {
        showZToast(context, context.l10n.videoReadMetaFailed, isError: true);
      }
    } finally {
      if (mounted) setState(() => _actionInProgress = false);
    }
  }

  void _startHideTimer() {
    _hideTimer?.cancel();
    if (_controller?.value.isPlaying ?? false) {
      _hideTimer = Timer(const Duration(seconds: 3), () {
        if (mounted) setState(() => _showControls = false);
      });
    }
  }

  void _togglePlayPause() {
    if (!_canPlay) return;
    if (_controller!.value.isPlaying) {
      _controller!.pause();
      _hideTimer?.cancel();
      setState(() => _showControls = true);
    } else {
      if (_controller!.value.position >= _controller!.value.duration) {
        _controller!.seekTo(Duration.zero);
      }
      _controller!.play();
      setState(() => _showControls = true);
      _startHideTimer();
    }
  }

  void _toggleControls() {
    if (!_canPlay) return;
    setState(() => _showControls = !_showControls);
    if (_showControls) _startHideTimer();
  }

  String _formatDuration(Duration d) {
    final m = d.inMinutes.remainder(60).toString().padLeft(2, '0');
    final s = d.inSeconds.remainder(60).toString().padLeft(2, '0');
    return '$m:$s';
  }

  @override
  void dispose() {
    _hideTimer?.cancel();
    _controller?.removeListener(_onControllerUpdate);
    _controller?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    const dark = ZyncPalette.dark;
    final l10n = context.l10n;

    return Scaffold(
      backgroundColor: dark.bg,
      body: Stack(
        fit: StackFit.expand,
        children: [
          // 视频画面
          GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: _toggleControls,
            child: Center(
              child: _isLoading
                  ? CircularProgressIndicator(color: dark.accent)
                  : _canPlay
                  ? AspectRatio(
                      aspectRatio: _controller!.value.aspectRatio,
                      child: VideoPlayer(_controller!),
                    )
                  : Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 32),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.videocam_off_outlined,
                            color: dark.textSecondary,
                            size: 38,
                          ),
                          const SizedBox(height: 12),
                          Text(
                            l10n.videoPlaybackFailed,
                            textAlign: TextAlign.center,
                            style: TextStyle(color: dark.textPrimary),
                          ),
                          const SizedBox(height: 12),
                          ZButton(
                            label: l10n.commonRetry,
                            darkSurface: true,
                            variant: ZButtonVariant.glassProminent,
                            onTap: _initVideo,
                          ),
                        ],
                      ),
                    ),
            ),
          ),

          // 居中播放/暂停大按扭 (仅控件可见时)
          if (_showControls && _canPlay)
            Center(
              child: GestureDetector(
                onTap: _togglePlayPause,
                child: Container(
                  width: 58,
                  height: 58,
                  decoration: BoxDecoration(
                    color: dark.scrim.withAlpha(160),
                    shape: BoxShape.circle,
                    border: Border.all(color: dark.outline, width: 0.8),
                  ),
                  child: Icon(
                    _controller!.value.isPlaying ? ZIcons.pause : ZIcons.play,
                    color: dark.textPrimary,
                    size: 34,
                  ),
                ),
              ),
            ),

          // 顶部标题栏
          Positioned(
            top: MediaQuery.paddingOf(context).top + 8,
            left: 16 + MediaQuery.paddingOf(context).left,
            right: 16 + MediaQuery.paddingOf(context).right,
            child: ZReveal(
              visible: _showControls,
              offset: const Offset(0, -0.15),
              child: ZGlassBar(
                dark: true,
                child: Row(
                  children: [
                    ZIconButton(
                      darkSurface: true,
                      size: 44,
                      icon: ZIcons.back,
                      tooltip: MaterialLocalizations.of(context)
                          .backButtonTooltip,
                      onTap: () => Navigator.pop(context),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        widget.item.fileName,
                        style: TextStyle(
                          color: dark.textPrimary,
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    if (_canPlay)
                      ZButton(
                        label: l10n.videoEnterEditor,
                        darkSurface: true,
                        variant: ZButtonVariant.glassProminent,
                        icon: ZIcons.film,
                        size: ZButtonSize.sm,
                        onTap: _actionInProgress
                            ? null
                            : () => _withLocalVideo((file) async {
                                await _controller?.pause();
                                if (!context.mounted) return;
                                await Navigator.push<void>(
                                  context,
                                  MaterialPageRoute(
                                    builder: (_) => VideoEditorScreen(
                                      path: file.path,
                                      fileName: widget.item.fileName,
                                    ),
                                  ),
                                );
                              }),
                      ),
                  ],
                ),
              ),
            ),
          ),
          if (_canPlay)
            Positioned(
              bottom: MediaQuery.paddingOf(context).bottom + 12,
              left: 16 + MediaQuery.paddingOf(context).left,
              right: 16 + MediaQuery.paddingOf(context).right,
              child: ZReveal(
                visible: _showControls,
                child: ZGlassDock(
                  dark: true,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      ...[
                        Row(
                          children: [
                            Text(
                              _formatDuration(_controller!.value.position),
                              style: TextStyle(
                                color: dark.textPrimary,
                                fontSize: 11,
                                fontFamily: 'monospace',
                              ),
                            ),
                            Expanded(
                              child: SliderTheme(
                                data: SliderTheme.of(context).copyWith(
                                  trackHeight: 3.0,
                                  activeTrackColor: dark.accent,
                                  inactiveTrackColor: dark.outline,
                                  thumbColor: dark.accent,
                                  thumbShape: const RoundSliderThumbShape(
                                    enabledThumbRadius: 6,
                                  ),
                                  overlayShape: SliderComponentShape.noOverlay,
                                ),
                                child: Slider(
                                  value: _controller!
                                      .value
                                      .position
                                      .inMilliseconds
                                      .toDouble()
                                      .clamp(
                                        0.0,
                                        _controller!
                                            .value
                                            .duration
                                            .inMilliseconds
                                            .toDouble(),
                                      ),
                                  max: _controller!
                                      .value
                                      .duration
                                      .inMilliseconds
                                      .toDouble(),
                                  onChanged: (val) {
                                    _controller?.seekTo(
                                      Duration(milliseconds: val.round()),
                                    );
                                  },
                                ),
                              ),
                            ),
                            Text(
                              _formatDuration(_controller!.value.duration),
                              style: TextStyle(
                                color: dark.textSecondary,
                                fontSize: 11,
                                fontFamily: 'monospace',
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 6),
                      ],
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          ZIconButton(
                            darkSurface: true,
                            size: 44,
                            icon: (_controller?.value.isPlaying ?? false)
                                ? ZIcons.pause
                                : ZIcons.play,
                            tooltip: (_controller?.value.isPlaying ?? false)
                                ? l10n.videoPause
                                : l10n.videoPlay,
                            onTap: _togglePlayPause,
                          ),
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              ZIconButton(
                                darkSurface: true,
                                size: 44,
                                icon: ZIcons.share,
                                tooltip: l10n.pcShareAction,
                                onTap: _actionInProgress
                                    ? null
                                    : () => _withLocalVideo((file) async {
                                        await CameraNativeBridge.shareFile(
                                          file.path,
                                          title: widget.item.fileName,
                                        );
                                      }),
                              ),
                              const SizedBox(width: 8),
                              ZIconButton(
                                darkSurface: true,
                                size: 44,
                                icon: ZIcons.delete,
                                tooltip: l10n.commonDelete,
                                onTap: () async {
                                  final confirmed = await _confirmViewerDelete(
                                    context,
                                    widget.item.fileName,
                                  );
                                  if (confirmed == true && mounted) {
                                    final deleted =
                                        await (widget.onDelete?.call(
                                              widget.item,
                                            ) ??
                                            ExportHistoryManager().deleteItem(
                                              widget.item,
                                            ));
                                    if (!context.mounted) return;
                                    if (deleted) {
                                      Navigator.pop(context);
                                    } else {
                                      showZToast(
                                        context,
                                        l10n.galleryDeleteFailedToast,
                                        isError: true,
                                      );
                                    }
                                  }
                                },
                              ),
                            ],
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
