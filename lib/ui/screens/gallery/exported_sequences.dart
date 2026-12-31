part of '../gallery_screen.dart';

extension _ExportedSequences on GalleryScreenState {
  String _localSequenceKey(ExportedMediaItem item) =>
      '${item.favoriteKey}|${item.modifiedTime.microsecondsSinceEpoch}|${item.size}';

  Future<void> _scanExportedSequences() async {
    final scan = ++_localSequenceScan;
    bool active() => mounted && _activeTab == 1 && scan == _localSequenceScan;
    final items = _historyManager.items;
    var changed = false;
    for (final item in items) {
      if (!active()) return;
      if (!item.isJpeg && !item.isRaw) continue;
      final key = _localSequenceKey(item);
      if (_localSequenceMetadata.containsKey(key)) continue;
      CameraExif? exif;
      try {
        final uri = item.mediaUri;
        if (uri != null && uri.startsWith('content://')) {
          exif = await CameraExif.read(
            item.size,
            (offset, length) =>
                CameraNativeBridge.savedMetadataBlock(uri, offset, length),
            active,
            includeDimensions: true,
          );
        } else {
          final file = await _historyManager.ensureLocalFile(item);
          final handle = await file.open();
          try {
            exif = await CameraExif.read(
              await handle.length(),
              (offset, length) async {
                await handle.setPosition(offset);
                return handle.read(length);
              },
              active,
              includeDimensions: true,
            );
          } finally {
            await handle.close();
          }
        }
      } on Exception {
        // Deleted and unsupported files can still be shown as individual tiles.
      }
      if (!active()) return;
      _localSequenceMetadata[key] = exif;
      changed = true;
    }
    final batches = await _sequenceStore.exportedCandidates();
    if (!active()) return;
    if (changed ||
        !listEquals(
          batches.map((batch) => batch.toJson().toString()).toList(),
          _archivedSequences.map((batch) => batch.toJson().toString()).toList(),
        )) {
      _refresh(() {
        _archivedSequences = batches;
        _exportedSectionCache = null;
      });
    }
  }

  List<ExportedMediaItem> _foldExportedSequences(
    List<ExportedMediaItem> items,
  ) {
    _localSequenceCovers.clear();
    _localSequenceRaw.clear();
    final jpegByShot = <String, ExportedMediaItem>{};
    String? shot(ExportedMediaItem item) {
      final exif = _localSequenceMetadata[_localSequenceKey(item)];
      final timestamp = exif?.preciseCaptureDate;
      return timestamp == null
          ? null
          : '${item.baseName}|$timestamp|${exif?.metadata.cameraModel}';
    }

    for (final item in items.where((item) => item.isJpeg)) {
      final key = shot(item);
      if (key != null) jpegByShot.putIfAbsent(key, () => item);
    }
    final paired = <ExportedMediaItem, ExportedMediaItem>{};
    for (final item in items.where((item) => item.isRaw)) {
      final jpeg = jpegByShot[shot(item)];
      if (jpeg != null && !_localSequenceRaw.containsKey(jpeg)) {
        _localSequenceRaw[jpeg] = item;
        paired[item] = jpeg;
      }
    }
    final sources = <CameraFileItem>[];
    final original = <CameraFileItem, ExportedMediaItem>{};
    final continuous = <String>{};
    for (final item in items) {
      if (item.isVideo || paired.containsKey(item)) continue;
      final exif = _localSequenceMetadata[_localSequenceKey(item)];
      if (exif?.nikonContinuous != true || exif?.preciseCaptureDate == null)
        continue;
      final file = _localSourceFile(item, exif!);
      sources.add(file);
      original[file] = item;
      continuous.add(cameraSequenceFrameKey(file));
    }
    sources.sort((a, b) => b.captureDate.compareTo(a.captureDate));
    final grouped = <ExportedMediaItem, List<ExportedMediaItem>>{};
    void addGroup(List<ExportedMediaItem> members, [ExportedMediaItem? cover]) {
      if (members.length < 2) return;
      _localSequenceCovers[cover ?? members.first] = members;
      for (final member in members) {
        grouped[member] = members;
      }
    }

    ExportedMediaItem? fromSource(String key) {
      try {
        if (jsonDecode(key) case [
          int storage,
          String name,
          String date,
          int size,
        ]) {
          final item = _historyManager.findByRecordedSource(
            ExportHistoryManager.sourceKey(storage, name, size, date),
          );
          return paired[item] ?? item;
        }
      } on FormatException {
        // Ignore malformed source keys in old indices.
      }
      return null;
    }

    final excluded = <ExportedMediaItem>{
      for (final batch in _archivedSequences)
        if (batch.kind == CameraSequenceKind.excluded)
          ...batch.frames.map(fromSource).nonNulls,
    };
    final visible = items.toSet();
    for (final batch in _archivedSequences.reversed) {
      if (batch.kind == CameraSequenceKind.excluded) continue;
      final members = batch.frames
          .map(fromSource)
          .nonNulls
          .where(
            (item) =>
                visible.contains(item) &&
                !excluded.contains(item) &&
                !grouped.containsKey(item),
          )
          .toSet()
          .toList();
      final cover = batch.cover == null ? null : fromSource(batch.cover!);
      addGroup(members, members.contains(cover) ? cover : null);
    }

    for (final frames in nikonRecordedBursts(
      sources,
      const {},
      continuous,
      excluded: {
        for (final file in sources)
          if (excluded.contains(original[file]) ||
              grouped.containsKey(original[file]))
            cameraSequenceFrameKey(file),
      },
    )) {
      final members = frames.map((frame) => original[frame]!).toList();
      addGroup(members);
    }
    final coverOf = {
      for (final entry in _localSequenceCovers.entries) entry.value: entry.key,
    };
    final emitted = <String>{};
    return [
      for (final item in items)
        if (grouped[item] case final members?)
          if (emitted.add(coverOf[members]!.favoriteKey)) ...[
            coverOf[members]!,
            if (_expandedLocalSequences.contains(coverOf[members]!.favoriteKey))
              ...members.where((item) => !identical(item, coverOf[members])),
          ] else
            ...[]
        else if (!grouped.containsKey(paired[item]))
          item,
    ];
  }

  CameraFileItem _localSourceFile(ExportedMediaItem item, CameraExif? exif) =>
      CameraFileItem(
        handle: item.favoriteKey.hashCode,
        storageId: exif?.metadata.cameraModel.hashCode ?? 0,
        format: item.isRaw ? 0xb101 : 0x3801,
        fileName: item.fileName,
        size: item.size,
        captureDate: exif?.preciseCaptureDate ?? '',
        pixelWidth: exif?.metadata.width ?? 0,
        pixelHeight: exif?.metadata.height ?? 0,
      );

  void _openSelectedLocalSequence() {
    final items =
        _historyManager.items
            .where(
              (item) =>
                  _selectedLocalFileNames.contains(item.fileName) &&
                  !item.isVideo,
            )
            .toList()
          ..sort((a, b) => ExportedMediaItem.newestFirst(b, a));
    final names = items
        .where((item) => item.isJpeg)
        .map(_shotKeyForSelection)
        .toSet();
    _openExportedSequence(
      items
          .where(
            (item) =>
                !item.isRaw || !names.contains(_shotKeyForSelection(item)),
          )
          .toList(),
    );
  }

  Object _shotKeyForSelection(ExportedMediaItem item) =>
      (item.baseName, item.galleryTime);

  void _openExportedSequence(List<ExportedMediaItem> items) {
    if (items.length < 2) return;
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => SequenceWorkspace(
          kind: CameraSequenceKind.manual,
          historyManager: _historyManager,
          frames: [
            for (final item in items)
              SequenceSource(
                display: _localSourceFile(
                  item,
                  _localSequenceMetadata[_localSequenceKey(item)],
                ),
                raw: _localSequenceRaw[item] == null
                    ? null
                    : _localSourceFile(_localSequenceRaw[item]!, null),
                thumbnail: () async =>
                    await _historyManager.gridThumbnail(item) ?? Uint8List(0),
                localFile: (preferRaw) => _historyManager.ensureLocalFile(
                  (preferRaw ? _localSequenceRaw[item] : null) ?? item,
                ),
              ),
          ],
          openFrame: (index) => _openFullScreenLocalPreview(index, items),
        ),
      ),
    );
  }
}
