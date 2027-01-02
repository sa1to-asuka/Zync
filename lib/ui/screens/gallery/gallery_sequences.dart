part of '../gallery_screen.dart';

class _VisibleCameraSequence {
  const _VisibleCameraSequence(this.record, this.frames, this.cover);
  final CameraSequence record;
  final List<CameraMediaGroup> frames;
  final CameraMediaGroup cover;
}

extension _GallerySequences on GalleryScreenState {
  void _loadCameraSequences() {
    final camera = cameraSequenceIdentity(widget.driver);
    if (camera != null) unawaited(_sequenceStore.load(camera));
  }

  void _scheduleCadenceScan() {
    if (_activeTab != 0 || cameraSequenceIdentity(widget.driver) == null)
      return;
    _cadenceTimer?.cancel();
    _cadenceTimer = Timer(const Duration(seconds: 2), _scanCameraCadences);
  }

  Future<void> _scanCameraCadences() async {
    final camera = cameraSequenceIdentity(widget.driver);
    if (!mounted ||
        camera == null ||
        _activeTab != 0 ||
        _backgroundPrefetchHold)
      return;
    if (_checkingCadence || _loadInProgress || _isSelectionMode || _zoomBusy) {
      _scheduleCadenceScan();
      return;
    }
    final snapshot = _groups;
    bool active() =>
        mounted &&
        identical(snapshot, _groups) &&
        cameraSequenceIdentity(widget.driver) == camera &&
        _activeTab == 0 &&
        !_isSelectionMode &&
        !_backgroundPrefetchHold &&
        !_zoomBusy;
    _checkingCadence = true;
    if (_cadenceMetadataOwner != camera) {
      _cadenceMetadataOwner = camera;
      _cadencePreciseTimes.clear();
      _cadenceContinuous.clear();
      _checkedCadences.clear();
    }
    try {
      await _sequenceStore.load(camera);
      if (!active()) return;
      final records = _sequenceStore.sequences(camera);
      final known = {for (final record in records) ...record.frames};
      final bursts = {
        for (final record in records.where(
          (record) => record.kind == CameraSequenceKind.burst,
        ))
          for (final key in record.frames) key: record,
      };
      for (final group in snapshot) {
        if (group.rawItem case final raw?
            when known.contains(cameraSequenceFrameKey(raw))) {
          known.add(cameraSequenceFrameKey(group.primaryItem));
        }
      }
      final items = snapshot.map((group) => group.primaryItem).toList();
      final byFile = {for (final group in snapshot) group.primaryItem: group};
      final pending = <CameraFileItem>{};
      final touchingBursts = <CameraSequence>{};
      final lastNewerByCard = <int, CameraFileItem>{};
      for (final older in items) {
        final newer = lastNewerByCard[older.storageId];
        lastNewerByCard[older.storageId] = older;
        if (newer == null || !cameraBurstNeedsPreciseTime(older, newer))
          continue;
        final olderKey = cameraSequenceFrameKey(older);
        final newerKey = cameraSequenceFrameKey(newer);
        if (!known.contains(olderKey) && bursts[newerKey] != null) {
          touchingBursts.add(bursts[newerKey]!);
        }
        if (!known.contains(newerKey) && bursts[olderKey] != null) {
          touchingBursts.add(bursts[olderKey]!);
        }
        for (final frame in [newer, older]) {
          final key = cameraSequenceFrameKey(frame);
          if (!known.contains(key) && !_cadencePreciseTimes.containsKey(key)) {
            pending.add(frame);
          }
        }
      }
      final extending = {for (final record in touchingBursts) ...record.frames};
      pending.addAll(
        items.where((file) {
          final key = cameraSequenceFrameKey(file);
          return extending.contains(key) &&
              !_cadencePreciseTimes.containsKey(key);
        }),
      );
      for (final frame in pending.take(24).toList()) {
        if (!active()) return;
        final result = await _readCameraExif(
          widget.driver,
          frame,
          active,
          background: true,
        );
        CameraExif? rawExif;
        final raw = byFile[frame]?.rawItem;
        if (active() &&
            (result?.preciseCaptureDate == null ||
                result?.nikonContinuous == null) &&
            raw != null &&
            raw != frame) {
          rawExif = await _readCameraExif(
            widget.driver,
            raw,
            active,
            background: true,
          );
        }
        if (!active()) return;
        _cadencePreciseTimes[cameraSequenceFrameKey(frame)] =
            result?.preciseCaptureDate ??
            rawExif?.preciseCaptureDate ??
            (captureDateSortKey(frame.effectiveCaptureDate) == null
                ? result?.date
                : null);
        if ((result?.nikonContinuous ?? rawExif?.nikonContinuous) == true) {
          _cadenceContinuous.add(cameraSequenceFrameKey(frame));
        }
        pending.remove(frame);
      }
      if (pending.isNotEmpty) {
        _scheduleCadenceScan();
        return;
      }
      for (final frames in nikonRecordedBursts(
        items,
        _cadencePreciseTimes,
        _cadenceContinuous,
        excluded: known.difference(extending),
      )) {
        if (!active()) return;
        if (frames.any(pending.contains)) continue;
        await _sequenceStore.record(camera, CameraSequenceKind.burst, frames);
        known.addAll(frames.map(cameraSequenceFrameKey));
      }
      for (final (short, sustained) in [
        (false, false),
        (true, true),
        (true, false),
      ]) {
        final candidates = short
            ? cameraShortBurstCandidates(
                items,
                known,
                preciseTimes: _cadencePreciseTimes,
                sustained: sustained,
              )
            : cameraCadenceCandidates(
                items,
                known,
                preciseTimes: _cadencePreciseTimes,
              );
        for (final frames in candidates) {
          if (!active()) return;
          if (frames.any(pending.contains) ||
              frames.any(
                (frame) => known.contains(cameraSequenceFrameKey(frame)),
              ))
            continue;
          final signature = jsonEncode([
            short,
            sustained,
            ...frames.map(cameraSequenceFrameKey),
          ]);
          if (_checkedCadences.contains(signature)) continue;
          final thumbnails = <Uint8List>[];
          for (final frame in frames) {
            final bytes = await _resolveThumb(frame);
            if (!active()) return;
            if (bytes.isEmpty) break;
            thumbnails.add(bytes);
          }
          if (thumbnails.length != frames.length) continue;
          final runs = short
              ? await compute(cameraMatchingBurstRuns, (
                  photos: thumbnails,
                  strict: !sustained,
                ))
              : await compute(cameraThumbnailsMatch, thumbnails)
              ? [List<int>.generate(frames.length, (index) => index)]
              : <List<int>>[];
          for (final indices in runs) {
            if (!active()) return;
            if (sustained && indices.length < 4) continue;
            final matched = [for (final i in indices) frames[i]];
            await _sequenceStore.record(
              camera,
              CameraSequenceKind.cadence,
              matched,
            );
            known.addAll(matched.map(cameraSequenceFrameKey));
          }
          if (!active()) return;
          _checkedCadences.add(signature);
        }
      }
    } catch (error) {
      AppLogManager.instance.add('[gallery] sequence scan: $error');
    } finally {
      _checkingCadence = false;
      if (mounted &&
          _activeTab == 0 &&
          (_isSelectionMode || _zoomBusy || !identical(snapshot, _groups))) {
        _scheduleCadenceScan();
      }
    }
  }

  void _onCameraSequencesChanged() {
    _refresh(() => _cameraSectionCache = null);
    if (_activeTab == 1) _scanExportedSequences();
  }

  List<CameraMediaGroup> _foldCameraSequences(List<CameraMediaGroup> visible) {
    _sequenceCovers.clear();
    _sequenceFrameDays.clear();
    final camera = cameraSequenceIdentity(widget.driver);
    if (camera == null) return visible;
    final records = _sequenceStore.sequences(camera);
    if (records.isEmpty) return visible;
    final framesByKey = <String, CameraMediaGroup>{};
    final ambiguous = <String>{};
    for (final frame in visible) {
      for (final file in {
        frame.primaryItem,
        if (frame.rawItem case final raw?) raw,
      }) {
        final key = cameraSequenceFrameKey(file);
        if (framesByKey.putIfAbsent(key, () => frame) != frame)
          ambiguous.add(key);
      }
    }
    for (final key in ambiguous) {
      framesByKey.remove(key);
    }
    final byFrame = <CameraMediaGroup, _VisibleCameraSequence>{};
    for (final record in records) {
      if (record.kind == CameraSequenceKind.excluded) continue;
      final frames = record.frames
          .map((key) => framesByKey[key])
          .whereType<CameraMediaGroup>()
          .toSet()
          .toList();
      if (frames.length < 2) continue;
      final preferredCover = framesByKey[record.cover];
      final cover = preferredCover != null && frames.contains(preferredCover)
          ? preferredCover
          : frames.first;
      if (record.frames.any(ambiguous.contains) ||
          frames.any(byFrame.containsKey))
        continue;
      final sequence = _VisibleCameraSequence(record, frames, cover);
      _sequenceCovers[cover] = sequence;
      final expanded = _expandedSequences.contains(record.id);
      final coverDay = parseCaptureDateDay(cover.captureDate);
      for (final frame in frames) {
        byFrame[frame] = sequence;
        // An expanded sequence stays together even if it crossed midnight.
        if (expanded) _sequenceFrameDays[frame] = coverDay;
      }
    }
    final emitted = <String>{};
    return [
      for (final frame in visible)
        if (byFrame[frame] case final sequence?)
          if (emitted.add(sequence.record.id)) ...[
            sequence.cover,
            if (_expandedSequences.contains(sequence.record.id))
              ...sequence.frames.where((item) => item != sequence.cover),
          ] else
            ...[]
        else
          frame,
    ];
  }

  Widget _cameraSequenceToggle(_VisibleCameraSequence sequence) {
    return _sequenceToggle(
      expanded: _expandedSequences.contains(sequence.record.id),
      onCompose: () => _openCameraSequence(sequence),
      onTap: () => _refresh(() {
        _clearGalleryZoom();
        if (!_expandedSequences.remove(sequence.record.id)) {
          _expandedSequences.add(sequence.record.id);
        }
        _cameraSectionCache = null;
      }),
    );
  }

  Widget _sequenceToggle({
    required bool expanded,
    required VoidCallback onTap,
    required VoidCallback onCompose,
  }) {
    final strings = SequenceText.of(context);
    return Positioned.fill(
      child: Stack(
        children: [
          if (expanded)
            Align(
              alignment: Alignment.bottomLeft,
              child: FractionallySizedBox(
                widthFactor: .46,
                alignment: Alignment.centerLeft,
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: Padding(
                    padding: const EdgeInsets.only(left: 2, bottom: 2),
                    child: IconButton(
                      tooltip: strings.compose,
                      onPressed: onCompose,
                      icon: const Icon(Icons.layers_outlined, size: 19),
                      style: IconButton.styleFrom(
                        minimumSize: Size.zero,
                        fixedSize: const Size.square(40),
                        padding: EdgeInsets.zero,
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        foregroundColor: ZSwatch.pureWhite,
                        backgroundColor: ZSwatch.pureBlack.withValues(
                          alpha: .56,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          Align(
            alignment: Alignment.centerRight,
            child: FractionallySizedBox(
              widthFactor: .46,
              alignment: Alignment.centerRight,
              child: Align(
                alignment: Alignment.centerRight,
                child: Semantics(
                  expanded: expanded,
                  child: Tooltip(
                    message: expanded ? strings.collapse : strings.expand,
                    child: Material(
                      color: ZSwatch.transparent,
                      child: InkWell(
                        borderRadius: BorderRadius.circular(12),
                        onTap: onTap,
                        child: SizedBox(
                          width: 44,
                          height: 48,
                          child: Align(
                            alignment: Alignment.centerRight,
                            child: Padding(
                              padding: const EdgeInsets.only(right: 4),
                              child: DecoratedBox(
                                decoration: BoxDecoration(
                                  color: ZSwatch.pureBlack.withValues(
                                    alpha: .56,
                                  ),
                                  borderRadius: BorderRadius.circular(11),
                                ),
                                child: SizedBox(
                                  width: 25,
                                  height: 34,
                                  child: Icon(
                                    expanded
                                        ? Icons.chevron_left_rounded
                                        : Icons.chevron_right_rounded,
                                    size: 19,
                                    color: ZSwatch.pureWhite,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _createCameraSequence() async {
    final camera = cameraSequenceIdentity(widget.driver);
    if (camera == null) return;
    final frames = _groups.reversed
        .where((group) => _selectedBaseNames.contains(group.cardKey))
        .map((group) => group.primaryItem)
        .toList();
    final strings = SequenceText.of(context);
    if (frames.length < 2 ||
        frames.any(
          (file) => file.isVideo || file.storageId != frames.first.storageId,
        )) {
      showZToast(context, strings.selectSameCard);
      return;
    }
    final confirmed = await showZDialog<bool>(
      context: context,
      builder: (context) => ZDialog(
        title: strings.createGroup,
        message: strings.createMessage(frames.length),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(strings.cancel),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(strings.createGroup),
          ),
        ],
      ),
    );
    if (confirmed != true ||
        !mounted ||
        cameraSequenceIdentity(widget.driver) != camera)
      return;
    try {
      await _sequenceStore.record(camera, CameraSequenceKind.manual, frames);
      if (mounted) clearSelection();
    } on Exception {
      if (mounted) showZToast(context, strings.failed);
    }
  }

  Future<Uint8List> _sequenceCachedThumbnail(CameraFileItem item) async {
    final cached = _thumbCache[cameraCacheKey(item.storageId, item.handle)];
    if (cached != null && cached.isNotEmpty) return cached;
    try {
      final disk = await _thumbCacheFile(
        item.storageId,
        item.handle,
        fileSize: item.size,
        fileName: item.fileName,
      );
      if (await disk.exists()) return await disk.readAsBytes();
    } on FileSystemException {
      // Composition can proceed while the frame has no cached thumbnail.
    }
    return Uint8List(0);
  }

  Future<void> _openCameraSequence(_VisibleCameraSequence sequence) async {
    final camera = cameraSequenceIdentity(widget.driver);
    if (camera == null) return;
    final frames = sequence.frames;
    final previousHold = _backgroundPrefetchHold;
    _backgroundPrefetchHold = true;
    try {
      await Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => SequenceWorkspace(
            kind: sequence.record.kind,
            frames: [
              for (final group in frames)
                SequenceSource(
                  display: group.primaryItem,
                  raw: group.rawItem,
                  thumbnail: () => _sequenceCachedThumbnail(group.primaryItem),
                ),
            ],
            downloadManager: widget.downloadManager,
            historyManager: _historyManager,
            openFrame: (index) => _openFullScreenPreview(frames, index),
            edit: (index, cover) {
              final group = index == null ? null : frames[index];
              final key = group == null
                  ? null
                  : sequence.record.frames.firstWhere(
                      (key) =>
                          key == cameraSequenceFrameKey(group.primaryItem) ||
                          (group.rawItem != null &&
                              key == cameraSequenceFrameKey(group.rawItem!)),
                    );
              return _sequenceStore.edit(
                camera,
                sequence.record.id,
                removeFrame: cover ? null : key,
                cover: cover ? key : null,
              );
            },
          ),
        ),
      );
    } finally {
      _backgroundPrefetchHold = previousHold;
      if (mounted) _scheduleCadenceScan();
    }
  }
}
