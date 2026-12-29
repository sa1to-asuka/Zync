part of '../gallery_screen.dart';

extension _GalleryInspector on GalleryScreenState {
  Widget _buildMediaInspector(List<CameraMediaGroup> cameraItems) {
    final l10n = context.l10n;
    final camera = _activeTab == 0 && widget.driver.isConnected;
    final exports = camera
        ? const <ExportedMediaItem>[]
        : _exportedGalleryData.flatItemsFor(_exportedZoomTier);
    final index = camera
        ? cameraItems.indexWhere(
            (item) => item.baseName == _inspectedCameraItem,
          )
        : exports.indexWhere((item) => item.fileName == _inspectedExport);
    if (index < 0) {
      return ZEmptyState(
        icon: ZIcons.gallery,
        title: l10n.galleryInspectorPrompt,
      );
    }

    final group = camera ? cameraItems[index] : null;
    final exported = camera ? null : exports[index];
    final file = group?.primaryItem;
    final driver = widget.driver;
    return _MediaInspector(
      key: file == null
          ? ValueKey((
              exported!.mediaUri ?? exported.file.path,
              exported.modifiedTime,
              exported.size,
            ))
          : ObjectKey(file),
      name: file?.fileName ?? exported!.fileName,
      format:
          group?.formatBadge ??
          exported!.fileName.split('.').last.toUpperCase(),
      size: group?.totalSizeFormatted ?? exported!.sizeFormatted,
      capturedDate: group == null
          ? exported!.capturedAt == null
                ? ''
                : exported.dateFormatted
          : formatCaptureDate(group.captureDate),
      fallbackDate: exported?.dateFormatted ?? '',
      pixelWidth: file?.pixelWidth ?? 0,
      pixelHeight: file?.pixelHeight ?? 0,
      landscape: _usesLandscapeInspector,
      initialMetadata: file == null ? null : _cameraMetadata[file]?.metadata,
      preview: file == null
          ? ExportedMediaImage(item: exported!)
          : _buildThumbnailImage(file, fit: BoxFit.contain),
      loadMetadata: group?.isVideo == true || exported?.isVideo == true
          ? null
          : (active) {
              if (file == null) {
                return _readExportInspectorExif(exported!, active);
              }
              return _readInspectorCameraExif(driver, file, active);
            },
      onOpen: () {
        if (group == null) {
          _openFullScreenLocalPreview(index, exports);
        } else if (group.isVideo) {
          _openVideoEditor(group);
        } else {
          _openFullScreenPreview(cameraItems, index);
        }
      },
      onExport: group == null || group.isVideo
          ? null
          : () => _handleExportSingle(group),
    );
  }

  Future<PhotoMetadata?> _readInspectorCameraExif(
    CameraDriver driver,
    CameraFileItem file,
    bool Function() active,
  ) async {
    final key = cameraCacheKey(file.storageId, file.handle);
    final original = _fullCache[key];
    final thumb = _thumbCache[key];
    final needsDimensions = file.pixelWidth <= 0 || file.pixelHeight <= 0;
    final cached = _cameraMetadata[file]?.metadata;
    if (cached != null &&
        cached.hasValidExif &&
        (!needsDimensions || cached.width > 0 && cached.height > 0)) {
      return cached;
    }
    if (original != null) {
      final exif = await CameraExif.fromBytes(
        original,
        includeDimensions: needsDimensions,
      );
      if (exif != null) {
        if (active()) _cameraMetadata[file] = exif;
        return exif.metadata;
      }
    }
    final exif = await _readCameraExif(
      driver,
      file,
      () =>
          active() &&
          mounted &&
          identical(widget.driver, driver) &&
          driver.isConnected,
      includeDimensions: needsDimensions,
    );
    if (exif != null) {
      if (active()) _cameraMetadata[file] = exif;
      return exif.metadata;
    }
    if (!active() || thumb == null) return cached;
    // A camera thumbnail can carry exposure tags. Its size is not the
    // original's size.
    return (await CameraExif.fromBytes(thumb))?.metadata ?? cached;
  }
}

Future<PhotoMetadata?> _readExportInspectorExif(
  ExportedMediaItem item,
  bool Function() active,
) async {
  final target = item.mediaUri;
  if (target != null && target.startsWith('content://')) {
    final exif = await CameraExif.read(
      item.size,
      (offset, length) =>
          CameraNativeBridge.savedMetadataBlock(target, offset, length),
      active,
      includeDimensions: true,
    );
    return exif?.metadata;
  }
  try {
    final file = await item.file.open();
    try {
      final exif = await CameraExif.read(
        await file.length(),
        (offset, length) async {
          await file.setPosition(offset);
          return file.read(length);
        },
        active,
        includeDimensions: true,
      );
      return exif?.metadata;
    } finally {
      await file.close();
    }
  } on FileSystemException {
    return null;
  }
}

class _MediaInspector extends StatefulWidget {
  const _MediaInspector({
    super.key,
    required this.name,
    required this.format,
    required this.size,
    required this.capturedDate,
    required this.fallbackDate,
    required this.pixelWidth,
    required this.pixelHeight,
    required this.landscape,
    required this.initialMetadata,
    required this.preview,
    required this.loadMetadata,
    required this.onOpen,
    required this.onExport,
  });

  final String name;
  final String format;
  final String size;
  final String capturedDate;
  final String fallbackDate;
  final int pixelWidth;
  final int pixelHeight;
  final bool landscape;
  final PhotoMetadata? initialMetadata;
  final Widget preview;
  final Future<PhotoMetadata?> Function(bool Function() active)? loadMetadata;
  final VoidCallback onOpen;
  final VoidCallback? onExport;

  @override
  State<_MediaInspector> createState() => _MediaInspectorState();
}

class _MediaInspectorState extends State<_MediaInspector> {
  late final Future<PhotoMetadata?>? _metadata;

  @override
  void initState() {
    super.initState();
    _metadata = widget.loadMetadata?.call(() => mounted);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final zc = context.zc;
    final zt = context.zt;
    return LayoutBuilder(
      builder: (context, constraints) => FutureBuilder<PhotoMetadata?>(
        future: _metadata,
        builder: (context, snapshot) {
          final metadata = snapshot.data ?? widget.initialMetadata;
          final hasObjectInfoSize =
              widget.pixelWidth > 0 && widget.pixelHeight > 0;
          final width = hasObjectInfoSize
              ? widget.pixelWidth
              : metadata?.width ?? 0;
          final height = hasObjectInfoSize
              ? widget.pixelHeight
              : metadata?.height ?? 0;
          final hasSize = width > 0 && height > 0;
          final capturedDate = metadata?.capturedDate.isNotEmpty == true
              ? metadata!.capturedDate
              : widget.capturedDate;
          final camera = metadata?.titleText ?? '';
          final rows = <(IconData, String, String)>[
            (ZIcons.storage, l10n.collageFileSize, widget.size),
            if (hasSize)
              (ZIcons.crop, l10n.videoResolutionLabel, '$width × $height'),
            if (capturedDate.isNotEmpty)
              (ZIcons.timer, l10n.wmExifDateLabel, capturedDate),
            if (camera.isNotEmpty)
              (ZIcons.camera, l10n.galleryExifCamera, camera),
            if (metadata != null) ...[
              (ZIcons.capture, l10n.galleryExifLens, metadata.lensModel),
              (ZIcons.timer, l10n.galleryExifShutter, metadata.shutterSpeed),
              (ZIcons.capture, l10n.galleryExifAperture, metadata.aperture),
              (ZIcons.sun, l10n.captureIso, metadata.iso),
              (ZIcons.focus, l10n.galleryExifFocal, metadata.focalLength),
              if (metadata.hasGps)
                (Icons.location_on, 'GPS', metadata.gpsSummary),
            ],
          ];
          final horizontalInset = widget.landscape ? ZSpace.xl : ZSpace.lg;
          final previewWidth = math.max(
            0.0,
            constraints.maxWidth - 2 * horizontalInset,
          );
          var photoAspect = hasSize ? width / height : 3 / 2;
          if ((metadata?.orientation ?? 1) >= 5) photoAspect = 1 / photoAspect;
          final previewHeight = math.min(
            previewWidth / photoAspect,
            (constraints.maxHeight * (widget.landscape ? .53 : .42)).clamp(
              112.0,
              widget.landscape ? 380.0 : 320.0,
            ),
          );

          return ListView(
            padding: EdgeInsets.fromLTRB(
              horizontalInset,
              ZSpace.md,
              horizontalInset,
              ZSpace.xl + MediaQuery.paddingOf(context).bottom,
            ),
            children: [
              Text(l10n.galleryPhotoInfoTitle, style: zt.title),
              const SizedBox(height: ZSpace.md),
              Align(
                alignment: Alignment.topCenter,
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(ZRadius.md),
                  child: SizedBox(
                    key: const ValueKey('gallery_inspector_preview'),
                    width: previewHeight * photoAspect,
                    height: previewHeight,
                    child: widget.preview,
                  ),
                ),
              ),
              const SizedBox(height: ZSpace.md),
              Text(
                widget.name,
                style: zt.title,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
              const SizedBox(height: ZSpace.xs),
              Text(
                [
                  widget.format,
                  if (capturedDate.isEmpty && widget.fallbackDate.isNotEmpty)
                    widget.fallbackDate,
                ].join(' · '),
                style: zt.bodySmall,
              ),
              const SizedBox(height: ZSpace.md),
              Wrap(
                spacing: ZSpace.sm,
                runSpacing: ZSpace.sm,
                children: [
                  ZButton(
                    icon: ZIcons.expand,
                    label: l10n.commonView,
                    onTap: widget.onOpen,
                  ),
                  if (widget.onExport != null)
                    ZButton(
                      icon: ZIcons.download,
                      variant: ZButtonVariant.secondary,
                      label: l10n.commonExport,
                      onTap: widget.onExport,
                    ),
                ],
              ),
              const SizedBox(height: ZSpace.md),
              Divider(color: zc.outlineVariant),
              for (final (icon, label, value) in rows)
                if (value.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: ZSpace.sm),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Icon(icon, size: 16, color: zc.textTertiary),
                        const SizedBox(width: ZSpace.sm),
                        Expanded(
                          flex: 3,
                          child: Text(label, style: zt.bodySmall),
                        ),
                        const SizedBox(width: ZSpace.sm),
                        Expanded(flex: 5, child: Text(value, style: zt.body)),
                      ],
                    ),
                  ),
            ],
          );
        },
      ),
    );
  }
}
