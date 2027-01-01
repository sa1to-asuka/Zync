part of '../gallery_screen.dart';

extension _GalleryCards on GalleryScreenState {
  /// 传输入口（AppBar）：有未完成任务时显示数量徽标。
  Widget _buildTransferEntry() {
    return AnimatedBuilder(
      animation: widget.downloadManager,
      builder: (context, _) {
        final zc = context.zc;
        final dm = widget.downloadManager;
        final pending = dm.pendingCount;
        if (dm.totalCount == 0 || _isSelectionMode || _isLocalSelectionMode) {
          return const SizedBox.shrink();
        }
        return IconButton(
          key: _transferTarget,
          tooltip: context.l10n.galleryTransferCenterTooltip,
          onPressed: _openTransferCenter,
          icon: Stack(
            clipBehavior: Clip.none,
            children: [
              Icon(
                pending > 0
                    ? Icons.cloud_download_outlined
                    : Icons.swap_vert_circle_outlined,
              ),
              if (pending > 0)
                Positioned(
                  right: -6,
                  top: -4,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 4,
                      vertical: 1,
                    ),
                    decoration: BoxDecoration(
                      color: zc.danger,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      '$pending',
                      style: TextStyle(
                        color: ZyncPalette.dark.textPrimary,
                        fontSize: 9,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                ),
            ],
          ),
        );
      },
    );
  }

  String _connectionSummaryLabel() {
    final driver = widget.driver;
    if (driver.transportKind == CameraTransportKind.usb) {
      return 'USB · PTP';
    }
    if (driver is NikonDriver) {
      final host =
          (driver.lastWifiHost != null && driver.lastWifiHost!.isNotEmpty)
          ? driver.lastWifiHost!
          : NetworkConfig.cameraIp;
      final port = driver.lastWifiPort;
      return '$host:$port · PTP/IP';
    }
    return '${NetworkConfig.cameraIp}:${NetworkConfig.cameraPort} · PTP/IP';
  }

  Widget _buildCameraInfoBar() {
    final zc = context.zc;
    final zt = context.zt;
    final l10n = context.l10n;
    final cameraName = widget.driver.cameraModel.isNotEmpty
        ? widget.driver.cameraModel
        : 'Z 30';
    final storage = _storageInfo;
    final hasStorage = storage != null && storage.hasValidCapacity;
    final usedFraction = hasStorage ? storage.usedFraction : 0.0;
    final progressColor = usedFraction >= 0.92
        ? zc.danger
        : (usedFraction >= 0.80 ? zc.warning : zc.accent);

    return Container(
      margin: const EdgeInsets.fromLTRB(12, 6, 12, 4),
      padding: EdgeInsets.symmetric(
        horizontal: 12,
        vertical: hasStorage ? 10 : 8,
      ),
      decoration: BoxDecoration(
        color: zc.surfaceHigh,
        borderRadius: BorderRadius.circular(ZRadius.lg),
        border: Border.all(color: zc.outline, width: 0.8),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                  color: zc.surface,
                  borderRadius: BorderRadius.circular(ZRadius.sm),
                  border: Border.all(color: zc.outline, width: 0.8),
                ),
                child: Icon(
                  Icons.camera_alt_outlined,
                  color: zc.textPrimary,
                  size: 18,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      cameraName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: zc.textPrimary,
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 1),
                    Text(
                      _connectionSummaryLabel(),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(color: zc.textSecondary, fontSize: 11),
                    ),
                  ],
                ),
              ),
              if (hasStorage) ...[
                const SizedBox(width: 8),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(
                      storage.usageLabel,
                      style: zt.numeric.copyWith(
                        fontSize: 13,
                        color: zc.textPrimary,
                      ),
                    ),
                    Text(
                      l10n.galleryStorageCardLabel,
                      style: zt.caption.copyWith(
                        fontSize: 10,
                        color: zc.textTertiary,
                      ),
                    ),
                  ],
                ),
              ],
            ],
          ),
          if (hasStorage) ...[
            const SizedBox(height: 8),
            ClipRRect(
              borderRadius: BorderRadius.circular(ZRadius.pill),
              child: LinearProgressIndicator(
                value: usedFraction,
                minHeight: 5,
                backgroundColor: zc.outlineVariant,
                valueColor: AlwaysStoppedAnimation<Color>(progressColor),
              ),
            ),
          ],
        ],
      ),
    );
  }

  /// 分组标题栏（支持按日 / 按月 / 按年粒度，固定高度与多选/缩放几何严格对齐）。
  Widget _buildDateSectionHeader({
    required CalendarDay? day,
    required GalleryZoomTier tier,
    required int count,
    required bool isSelectionMode,
    required bool allSelectedInDay,
    required VoidCallback onToggleDay,
  }) {
    final zc = context.zc;
    final zt = context.zt;
    final l10n = context.l10n;
    final title = formatGalleryPeriodHeader(
      day,
      granularity: tier.granularity,
      localeName: l10n.localeName,
      unknownLabel: l10n.galleryDateUnknown,
    );
    final isDense = tier.isDenseOverview;
    return SizedBox(
      height: tier.headerHeight,
      child: Padding(
        padding: EdgeInsets.symmetric(
          horizontal: _usesLandscapeInspector ? ZSpace.lg : (isDense ? 10 : 14),
        ),
        child: Row(
          children: [
            Expanded(
              child: Text(
                title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: zc.textPrimary,
                  fontSize: switch (tier) {
                    GalleryZoomTier.dayLarge => 16,
                    GalleryZoomTier.dayCompact => 15,
                    GalleryZoomTier.month => 15,
                    GalleryZoomTier.year => 17,
                  },
                  fontWeight: tier == GalleryZoomTier.year
                      ? FontWeight.w700
                      : FontWeight.w600,
                  letterSpacing: -0.1,
                ),
              ),
            ),
            if (isSelectionMode && !isDense)
              InkWell(
                onTap: onToggleDay,
                borderRadius: BorderRadius.circular(ZRadius.pill),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 6,
                    vertical: 4,
                  ),
                  child: Icon(
                    allSelectedInDay
                        ? Icons.check_circle
                        : Icons.radio_button_unchecked,
                    size: 19,
                    color: allSelectedInDay ? zc.accent : zc.textSecondary,
                  ),
                ),
              )
            else if (!isDense)
              Text(
                '$count',
                style: zt.numericSmall.copyWith(
                  fontSize: 12,
                  fontWeight: FontWeight.w500,
                  color: zc.textTertiary,
                ),
              ),
          ],
        ),
      ),
    );
  }

  // Only the image zooms inside the card's clip. Date labels, badges and
  // selection borders stay in the original grid coordinate space.
  Widget _elasticThumbnail(Widget image) {
    return ValueListenableBuilder<double>(
      valueListenable: _pinchRubberScale,
      child: image,
      builder: (context, scale, child) => Transform.scale(
        scale: ZMotion.isDisabled(context) ? 1.0 : scale,
        child: child,
      ),
    );
  }

  /// Keep the real grid mounted. Only change the overlay's child list when
  /// the target tier or its visible window changes.
  Widget _buildPinchableGalleryBody<T>({
    required GlobalKey gridKey,
    required GalleryZoomTier currentTier,
    required _GallerySectionCache<T> data,
    required Widget Function(T item, GalleryZoomTier tier) movingTile,
    required Widget Function(int columns, double width, double height)
    buildScrollView,
    required Future<void> Function() onRefresh,
  }) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final size = constraints.biggest;
        final motion =
            !ZMotion.isDisabled(context) &&
            _zoomBusy &&
            _zoomSession?.size == size &&
            identical(_zoomSession?.source, data);
        final base = RefreshIndicator(
          color: context.zc.accent,
          onRefresh: onRefresh,
          child: buildScrollView(
            currentTier.columnsForWidth(size.width),
            size.width,
            size.height,
          ),
        );
        return Listener(
          key: gridKey,
          behavior: HitTestBehavior.opaque,
          onPointerDown: _handleGalleryPointerDown,
          onPointerMove: _handleGalleryPointerMove,
          onPointerUp: _handleGalleryPointerUp,
          onPointerCancel: _handleGalleryPointerUp,
          child: ClipRect(
            child: ValueListenableBuilder(
              valueListenable: _pinchWindow,
              child: base,
              builder: (context, window, child) {
                final (target, band) = window;
                final reflow =
                    motion &&
                    _zoomSession != null &&
                    target != null &&
                    target != currentTier;
                return Stack(
                  fit: StackFit.expand,
                  children: [
                    // Preserve the scroll position and the grid's image state.
                    Opacity(
                      opacity: reflow ? 0 : 1,
                      child: IgnorePointer(ignoring: _zoomBusy, child: child),
                    ),
                    if (reflow)
                      IgnorePointer(
                        child: ExcludeSemantics(
                          child: _buildMovingTiles(
                            session: _zoomSession!,
                            data: data,
                            currentTier: currentTier,
                            targetTier: target,
                            band: band,
                            movingTile: movingTile,
                          ),
                        ),
                      ),
                  ],
                );
              },
            ),
          ),
        );
      },
    );
  }

  Widget _buildMovingTiles<T>({
    required _GalleryZoomSession session,
    required _GallerySectionCache<T> data,
    required GalleryZoomTier currentTier,
    required GalleryZoomTier targetTier,
    required int band,
    required Widget Function(T, GalleryZoomTier) movingTile,
  }) {
    final current = data.sectionsFor(currentTier);
    final next = data.sectionsFor(targetTier);
    final from = session.layoutFor(currentTier);
    final to = session.layoutFor(targetTier);
    final scroll = session.baseScroll;
    final size = session.size;
    const step = GalleryScreenState._reflowWindowStep;
    final endStart = band * step;
    final tiles = <_GalleryReflowTile>[];
    final children = <Widget>[];

    final anchor = session.anchor;
    final alignTop =
        anchor == null ||
        (scroll == 0 &&
            session.scrollFor(targetTier, session.startFocalY) == 0);
    final sourceRows = from.visibleRows(
      scroll,
      size.height,
      alignTop ? 0 : from.rowOf(anchor),
    );
    final targetRows = to.visibleRows(
      endStart,
      size.height + step,
      alignTop ? 0 : to.rowOf(anchor),
    );
    final sourceItems = data.flatItemsFor(currentTier);
    final targetItems = data.flatItemsFor(targetTier);

    void addHeader(
      int index,
      double start,
      double end, {
      required bool incoming,
      required bool shared,
    }) {
      final tier = incoming ? targetTier : currentTier;
      final section = (incoming ? next : current)[index];
      final height = tier.headerHeight;
      Rect header(double y) => Rect.fromLTWH(0, y - height, size.width, height);
      tiles.add(
        _GalleryReflowTile(
          header(start),
          header(end),
          Size(size.width, height),
          shared
              ? _GalleryFade.steady
              : incoming
              ? _GalleryFade.newHeader
              : _GalleryFade.oldHeader,
        ),
      );
      children.add(
        RepaintBoundary(
          key: ValueKey(('reflow-header', incoming, section.day)),
          child: _buildDateSectionHeader(
            day: section.day,
            tier: tier,
            count: section.items.length,
            isSelectionMode: false,
            allSelectedInDay: false,
            onToggleDay: () {},
          ),
        ),
      );
    }

    // A slot follows its row and column, never the photo's new list index.
    // Extra columns open in the space freed along the right edge.
    Rect slot(_GalleryReflowLayout layout, double top, int col) {
      return Rect.fromLTWH(
        layout.padding.left + col * layout.stride,
        top,
        layout.tile,
        layout.tile,
      );
    }

    for (final row in {...sourceRows.keys, ...targetRows.keys}) {
      final oldRow = sourceRows[row];
      final newRow = targetRows[row];
      final start = oldRow?.top ?? from.projectRow(sourceRows, row, scroll);
      final end = newRow?.top ?? to.projectRow(targetRows, row, endStart);
      final oldHeader = oldRow?.header;
      final newHeader = newRow?.header;
      final sameHeader =
          currentTier.granularity == targetTier.granularity &&
          oldHeader == newHeader;
      if (oldHeader != null) {
        addHeader(oldHeader, start, end, incoming: false, shared: sameHeader);
      }
      if (newHeader != null && !sameHeader) {
        addHeader(newHeader, start, end, incoming: true, shared: false);
      }
      final columns = math.max(oldRow?.count ?? 0, newRow?.count ?? 0);
      for (var col = 0; col < columns; col++) {
        final oldIndex = oldRow != null && col < oldRow.count
            ? oldRow.start + col
            : null;
        final newIndex = newRow != null && col < newRow.count
            ? newRow.start + col
            : null;
        final first = slot(from, start, col);
        final last = slot(to, end, col);
        if (oldIndex != null) {
          // Keep an opaque backing image during replacement. The incoming
          // layer supplies the blend, avoiding a dip in brightness midway.
          tiles.add(
            _GalleryReflowTile(
              first,
              last,
              first.size,
              newIndex == null ? _GalleryFade.outgoing : _GalleryFade.steady,
            ),
          );
          children.add(
            RepaintBoundary(
              key: ValueKey(('reflow', oldIndex)),
              child: movingTile(sourceItems[oldIndex], currentTier),
            ),
          );
        }
        if (newIndex != null && newIndex != oldIndex) {
          tiles.add(
            _GalleryReflowTile(first, last, last.size, _GalleryFade.incoming),
          );
          children.add(
            RepaintBoundary(
              key: ValueKey(('reflow-in', newIndex)),
              child: movingTile(targetItems[newIndex], targetTier),
            ),
          );
        }
      }
    }
    return Flow.unwrapped(
      delegate: _GalleryReflowFlow(
        repaint: _pinchPaint,
        tiles: tiles,
        progress: () => _pinchProgress,
        startScroll: scroll,
        endScroll: () => session.scrollFor(targetTier, _pinchFocal.dy),
      ),
      children: children,
    );
  }

  /// 相机卡可双指缩放 + 波浪入场动画主网格。
  Widget _buildPinchableCameraGallery(
    List<GalleryDateSection<CameraMediaGroup>> cameraSections,
    List<CameraMediaGroup> displayGroups,
  ) {
    return _buildPinchableGalleryBody<CameraMediaGroup>(
      gridKey: _cameraGridKey,
      data: _cameraGalleryData,
      movingTile: (group, tier) => _buildThumbnailImage(
        group.primaryItem,
        isDense: tier.isDenseOverview,
        cacheWidth: tier.thumbCacheWidth,
        isReflow: true,
      ),
      currentTier: _cameraZoomTier,
      onRefresh: () => _loadCameraFiles(forceRefresh: true),
      buildScrollView: (crossAxisCount, vw, vh) {
        final tier = _cameraZoomTier;
        final sections = cameraSections;
        final flat = displayGroups;
        final pad = _gridPaddingFor(tier, isCamera: true);
        return CustomScrollView(
          key: const PageStorageKey<String>('camera_gallery_grid'),
          physics: (_isPinching || _pinchSettleActive)
              ? const NeverScrollableScrollPhysics()
              : const AlwaysScrollableScrollPhysics(),
          controller: _scrollController,
          slivers: [
            if (pad.top > 0)
              SliverToBoxAdapter(child: SizedBox(height: pad.top)),
            for (var s = 0; s < sections.length; s++) ...[
              SliverToBoxAdapter(
                child: _buildDateSectionHeader(
                  day: sections[s].day,
                  tier: tier,
                  count: sections[s].items.length,
                  isSelectionMode: _isSelectionMode,
                  allSelectedInDay: sections[s].items.every(
                    (g) => _selectedBaseNames.contains(g.cardKey),
                  ),
                  onToggleDay: () => _toggleSelectCameraDay(sections[s].items),
                ),
              ),
              SliverPadding(
                padding: EdgeInsets.symmetric(horizontal: pad.left),
                sliver: SliverGrid(
                  gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: crossAxisCount,
                    crossAxisSpacing: tier.spacing,
                    mainAxisSpacing: tier.spacing,
                    childAspectRatio: GalleryScreenState._cameraCardAspect,
                  ),
                  delegate: SliverChildBuilderDelegate((context, localIdx) {
                    final section = sections[s];
                    final group = section.items[localIdx];
                    final globalIndex = section.startIndex + localIdx;
                    final isSelected = _selectedBaseNames.contains(
                      group.cardKey,
                    );
                    final card = _buildMediaGroupCard(
                      group,
                      isSelected,
                      globalIndex,
                      flat,
                      tier: tier,
                      viewportWidth: vw,
                      viewportHeight: vh,
                    );
                    if (_cameraEntranceActive && globalIndex < 36) {
                      return _buildWaveEntranceItem(
                        child: card,
                        localIndex: localIdx,
                        crossAxisCount: crossAxisCount,
                        globalIndex: globalIndex,
                      );
                    }
                    return card;
                  }, childCount: sections[s].items.length),
                ),
              ),
              if (s < sections.length - 1)
                SliverToBoxAdapter(
                  child: SizedBox(height: tier.sectionBottomGap),
                ),
            ],
            SliverToBoxAdapter(child: SizedBox(height: pad.bottom)),
          ],
        );
      },
    );
  }

  /// 从左到右、从上到下轻柔波浪入场（淡入 + 微上浮 + 0.94→1.0 缩放）。
  Widget _buildWaveEntranceItem({
    required Widget child,
    required int localIndex,
    required int crossAxisCount,
    required int globalIndex,
  }) {
    final row = (localIndex ~/ crossAxisCount).clamp(0, 12);
    final col = (localIndex % crossAxisCount).clamp(0, 8);
    // 用行列叠加轻微分组偏移，形成自然的斜向扫过波浪
    final waveStep = (row * 1.4 + col + (globalIndex ~/ 20) * 0.6) * 0.032;
    final start = waveStep.clamp(0.0, 0.58);
    final end = (start + 0.42).clamp(start + 0.01, 1.0);
    final curved = CurvedAnimation(
      parent: _cameraEntranceController,
      curve: Interval(start, end, curve: Curves.easeOutCubic),
    );
    return AnimatedBuilder(
      animation: curved,
      child: child,
      builder: (context, inner) {
        final v = curved.value;
        return Opacity(
          opacity: v.clamp(0.0, 1.0),
          child: Transform.translate(
            offset: Offset(0, (1.0 - v) * 12.0),
            child: Transform.scale(scale: 0.94 + 0.06 * v, child: inner),
          ),
        );
      },
    );
  }

  String _filterLabel(BuildContext context, _GalleryFilter f) {
    final l10n = context.l10n;
    return switch (f) {
      _GalleryFilter.all => l10n.galleryFilterAll,
      _GalleryFilter.unsynced => l10n.galleryFilterUnsynced,
      _GalleryFilter.synced => l10n.galleryFilterSynced,
      _GalleryFilter.jpg => 'JPG',
      _GalleryFilter.raw => 'RAW',
      _GalleryFilter.jpgRaw => 'JPG+RAW',
      _GalleryFilter.mp4 => 'MP4',
    };
  }

  Widget _buildFilterBar() {
    final zc = context.zc;
    const filters = _GalleryFilter.values;
    return Container(
      color: zc.surface,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
      child: Row(
        children: [
          Expanded(
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: filters.map((f) {
                  final isSelected = _activeFilter == f;
                  final label = _filterLabel(context, f);
                  return Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: InkWell(
                      onTap: () {
                        _refresh(() {
                          _activeFilter = f;
                          AppSettings.instance.setGalleryFilter(f.name);
                        });
                      },
                      borderRadius: BorderRadius.circular(ZRadius.pill),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 6,
                        ),
                        decoration: BoxDecoration(
                          color: isSelected ? zc.accentMuted : zc.surfaceHigh,
                          borderRadius: BorderRadius.circular(ZRadius.pill),
                          border: Border.all(
                            color: isSelected ? zc.accent : zc.outline,
                            width: 1,
                          ),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            if (isSelected) ...[
                              Icon(Icons.check, size: 12, color: zc.accent),
                              const SizedBox(width: 4),
                            ],
                            Text(
                              label,
                              style: TextStyle(
                                color: isSelected
                                    ? zc.accent
                                    : zc.textSecondary,
                                fontSize: 12,
                                fontWeight: isSelected
                                    ? FontWeight.bold
                                    : FontWeight.normal,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  );
                }).toList(),
              ),
            ),
          ),
          const SizedBox(width: 6),
          GestureDetector(
            onTap: _selectAll,
            child: Container(
              width: 32,
              height: 32,
              decoration: BoxDecoration(
                color: zc.accent,
                shape: BoxShape.circle,
              ),
              child: Icon(Icons.select_all, size: 16, color: zc.onAccent),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildFloatingActionDock() {
    final l10n = context.l10n;
    final count = _selectedBaseNames.length;
    final allSelected = _groups.isNotEmpty && count == _groups.length;
    final sync = !_isSelectionMode
        ? ZButton(
            key: _transferOrigin,
            label: l10n.gallerySyncToPhoneButton,
            icon: ZIcons.download,
            size: ZButtonSize.sm,
            variant: ZButtonVariant.glassProminent,
            onTap: () {
              _refresh(() => _isSelectionMode = true);
              showZToast(
                context,
                l10n.galleryLongPressSelectHint,
                bottomMargin: 72,
              );
            },
          )
        : _selectionAction(
            key: _transferOrigin,
            icon: ZIcons.download,
            label: l10n.gallerySyncToPhoneButton,
            onPressed: count > 0 ? _handleExport : null,
            primary: true,
          );

    return _buildSelectionDock(
      summary: l10n.gallerySelectionCameraSummary(
        count,
        _getSelectedTotalSize(),
      ),
      selectAll: _isSelectionMode ? _selectAll : null,
      allSelected: allSelected,
      actions: [
        sync,
        if (_isSelectionMode) ...[
          _selectionAction(
            icon: Icons.auto_awesome_mosaic_outlined,
            label: l10n.galleryCollageButton,
            onPressed: count > 0 ? _handleCollageFromCamera : null,
          ),
          if (count >= 2 && cameraSequenceIdentity(widget.driver) != null)
            _selectionAction(
              icon: Icons.collections_bookmark_outlined,
              label: SequenceText.of(context).createGroup,
              onPressed: _createCameraSequence,
            ),
          _selectionAction(
            icon: Icons.delete_outline_rounded,
            label: l10n.commonDelete,
            color: context.zc.danger,
            onPressed: count > 0 ? _handleDeleteSelected : null,
          ),
          _selectionAction(
            icon: Icons.close_rounded,
            label: l10n.commonCancel,
            onPressed: clearSelection,
          ),
        ],
      ],
    );
  }

  Widget _buildLocalActionDock() {
    final l10n = context.l10n;
    final count = _selectedLocalFileNames.length;
    final totalBytes = _orderedSelectedLocalItems().fold<int>(
      0,
      (sum, item) => sum + item.size,
    );
    final sizeText = switch (totalBytes) {
      <= 0 => l10n.commonUnknownSize,
      >= 1073741824 => '${(totalBytes / 1073741824).toStringAsFixed(1)} GB',
      >= 1048576 => '${(totalBytes / 1048576).toStringAsFixed(1)} MB',
      _ => '${(totalBytes / 1024).toStringAsFixed(0)} KB',
    };

    return _buildSelectionDock(
      summary: l10n.gallerySelectionLocalSummary(count, sizeText),
      selectAll: _selectAllLocal,
      allSelected: count > 0 && count == _historyManager.items.length,
      actions: [
        _selectionAction(
          icon: Icons.auto_awesome_motion_outlined,
          label: SequenceText.of(context).compose,
          onPressed:
              _orderedSelectedLocalItems()
                      .where((item) => !item.isVideo)
                      .length >=
                  2
              ? _openSelectedLocalSequence
              : null,
        ),
        _selectionAction(
          icon: Icons.auto_awesome_mosaic_outlined,
          label: l10n.galleryCollageButton,
          onPressed: count > 0 ? _handleCollageFromLocal : null,
          primary: true,
        ),
        _selectionAction(
          icon: Icons.delete_outline_rounded,
          label: l10n.commonDelete,
          color: context.zc.danger,
          onPressed: count > 0 ? _handleLocalDeleteSelected : null,
        ),
        _selectionAction(
          icon: Icons.close_rounded,
          label: l10n.commonCancel,
          onPressed: clearSelection,
        ),
      ],
    );
  }

  Widget _selectionAction({
    Key? key,
    required IconData icon,
    required String label,
    required VoidCallback? onPressed,
    Color? color,
    bool primary = false,
  }) {
    final zc = context.zc;
    final foreground = color ?? (primary ? zc.onAccent : zc.textPrimary);
    return IconButton(
      key: key,
      tooltip: label,
      onPressed: onPressed,
      icon: Icon(icon, size: 19),
      style: IconButton.styleFrom(
        foregroundColor: foreground,
        backgroundColor: primary ? zc.accent : null,
        disabledBackgroundColor: primary ? zc.accent.withAlpha(26) : null,
        fixedSize: const Size.square(44),
        minimumSize: const Size.square(44),
        padding: EdgeInsets.zero,
        visualDensity: VisualDensity.standard,
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
      ),
    );
  }

  Widget _buildSelectionDock({
    required String summary,
    required List<Widget> actions,
    VoidCallback? selectAll,
    bool allSelected = false,
  }) {
    final zc = context.zc;
    final l10n = context.l10n;
    return LayoutBuilder(
      builder: (context, constraints) {
        final wide = constraints.maxWidth >= kAdaptiveRailBreakpoint;
        return Align(
          alignment: wide ? Alignment.bottomRight : Alignment.bottomCenter,
          child: Padding(
            padding: EdgeInsets.fromLTRB(12, 0, wide ? 20 : 12, 12),
            child: ConstrainedBox(
              constraints: BoxConstraints(maxWidth: wide ? 440 : 400),
              child: ZGlass.floating(
                key: const ValueKey('gallery_selection_glass'),
                padding: const EdgeInsets.all(5),
                child: Row(
                  children: [
                    if (selectAll != null)
                      _selectionAction(
                        icon: allSelected
                            ? Icons.deselect_outlined
                            : Icons.select_all_rounded,
                        label: allSelected
                            ? l10n.galleryActionDeselect
                            : l10n.galleryActionSelectAll,
                        onPressed: selectAll,
                      )
                    else
                      const SizedBox(width: 10),
                    Expanded(
                      child: Tooltip(
                        message: summary,
                        child: Text(
                          summary,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: context.zt.caption.copyWith(
                            color: zc.textPrimary,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 4),
                    ...actions,
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  /// 历史导出 (本地相册已下载照片) 视图
  Widget _buildHistoryExportView() {
    final zc = context.zc;
    final l10n = context.l10n;
    if (_historyManager.isLoading) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            CircularProgressIndicator(
              valueColor: AlwaysStoppedAnimation(zc.accent),
            ),
            const SizedBox(height: 12),
            Text(
              l10n.galleryScanningExported,
              style: TextStyle(color: zc.textSecondary, fontSize: 12),
            ),
          ],
        ),
      );
    }

    final items = _historyManager.items;
    if (items.isEmpty) {
      return ZEmptyState(
        icon: Icons.photo_library_outlined,
        title: l10n.galleryEmptyExportedTitle,
        subtitle: l10n.galleryEmptyExportedSubtitle,
        glass: true,
        action: ZButton(
          label: l10n.galleryRefreshPhoneAlbum,
          icon: Icons.refresh,
          onTap: () => _historyManager.refresh(),
        ),
      );
    }

    final sections = _exportedSections;
    final flatItems = _exportedGalleryData.flatItemsFor(_exportedZoomTier);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // 简洁统计条（刷新入口保留在 AppBar，避免重复）
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 6, 14, 2),
          child: Row(
            children: [
              Icon(Icons.photo_library_outlined, size: 13, color: zc.accent),
              const SizedBox(width: 6),
              Text(
                l10n.galleryExportedHeaderCount(flatItems.length),
                style: TextStyle(color: zc.textSecondary, fontSize: 11),
              ),
            ],
          ),
        ),

        // 按日期/月/年分组、支持双指连续缩放的 1:1 照片墙
        Expanded(
          child: _buildPinchableGalleryBody<ExportedMediaItem>(
            gridKey: _historyGridKey,
            data: _exportedGalleryData,
            movingTile: (item, tier) => ExportedMediaImage(
              key: ValueKey(item.mediaUri ?? item.file.path),
              item: item,
              fit: item.isVideo ? BoxFit.contain : BoxFit.cover,
              cacheWidth: tier.thumbCacheWidth,
              showVideoOverlay: false,
              retryGeneration: _exportPreviewGeneration,
            ),
            currentTier: _exportedZoomTier,
            onRefresh: _refreshExportedPreviews,
            buildScrollView: (crossAxisCount, vw, vh) {
              final tier = _exportedZoomTier;
              final curSections = sections;
              final curFlat = flatItems;
              final pad = _gridPaddingFor(tier, isCamera: false);
              return CustomScrollView(
                key: const PageStorageKey<String>('exported_history_grid'),
                physics: (_isPinching || _pinchSettleActive)
                    ? const NeverScrollableScrollPhysics()
                    : const AlwaysScrollableScrollPhysics(),
                controller: _historyScrollController,
                slivers: [
                  if (pad.top > 0)
                    SliverToBoxAdapter(child: SizedBox(height: pad.top)),
                  for (var s = 0; s < curSections.length; s++) ...[
                    SliverToBoxAdapter(
                      child: _buildDateSectionHeader(
                        day: curSections[s].day,
                        tier: tier,
                        count: curSections[s].items.length,
                        isSelectionMode: _isLocalSelectionMode,
                        allSelectedInDay: curSections[s].items.every(
                          (e) => _selectedLocalFileNames.contains(e.fileName),
                        ),
                        onToggleDay: () =>
                            _toggleSelectLocalDay(curSections[s].items),
                      ),
                    ),
                    SliverPadding(
                      padding: EdgeInsets.symmetric(horizontal: pad.left),
                      sliver: SliverGrid(
                        gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                          crossAxisCount: crossAxisCount,
                          crossAxisSpacing: tier.spacing,
                          mainAxisSpacing: tier.spacing,
                          childAspectRatio:
                              GalleryScreenState._historyCardAspect,
                        ),
                        delegate: SliverChildBuilderDelegate((
                          context,
                          localIdx,
                        ) {
                          final section = curSections[s];
                          final item = section.items[localIdx];
                          final globalIndex = section.startIndex + localIdx;
                          return _buildExportedItemCard(
                            item,
                            globalIndex,
                            curFlat,
                            tier: tier,
                            viewportWidth: vw,
                            viewportHeight: vh,
                          );
                        }, childCount: curSections[s].items.length),
                      ),
                    ),
                    if (s < curSections.length - 1)
                      SliverToBoxAdapter(
                        child: SizedBox(height: tier.sectionBottomGap),
                      ),
                  ],
                  SliverToBoxAdapter(child: SizedBox(height: pad.bottom)),
                ],
              );
            },
          ),
        ),
      ],
    );
  }

  /// 本地已导出照片卡片（紧凑 1:1 纯图，不显示文件名、大小及重复的「已导出」角标）。
  Widget _buildExportedItemCard(
    ExportedMediaItem item,
    int index,
    List<ExportedMediaItem> flatItems, {
    required GalleryZoomTier tier,
    required double viewportWidth,
    required double viewportHeight,
    bool isPreview = false,
  }) {
    final zc = context.zc;
    final l10n = context.l10n;
    final isDense = tier.isDenseOverview;
    final sequence = _localSequenceCovers[item];
    final sequenceExpanded = _expandedLocalSequences.contains(item.favoriteKey);
    final isSelected =
        !isPreview &&
        !isDense &&
        _selectedLocalFileNames.contains(item.fileName);
    return RepaintBoundary(
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: isPreview
            ? null
            : () {
                if (_isPinching || _pinchSettleActive) return;
                if (isDense) {
                  _zoomToDayCompactAt(index, viewportWidth, viewportHeight);
                  return;
                }
                if (!_isLocalSelectionMode) {
                  if (sequence != null && !sequenceExpanded) {
                    _openExportedSequence(sequence);
                    return;
                  }
                  if (_showsInspector) {
                    _refresh(() => _inspectedExport = item.fileName);
                  } else {
                    _openFullScreenLocalPreview(index, flatItems);
                  }
                  return;
                }
                HapticFeedback.selectionClick();
                _refresh(() {
                  if (isSelected) {
                    _selectedLocalFileNames.remove(item.fileName);
                    if (_selectedLocalFileNames.isEmpty) {
                      _isLocalSelectionMode = false;
                    }
                  } else {
                    _selectedLocalFileNames.add(item.fileName);
                  }
                });
              },
        onLongPressStart: (isPreview || isDense)
            ? null
            : (_) => _beginDragSelect(index),
        onLongPressEnd: (isPreview || isDense) ? null : (_) => _endDragSelect(),
        onLongPressCancel: (isPreview || isDense) ? null : _endDragSelect,
        child: Container(
          key: isPreview ? null : ValueKey('exported_${item.fileName}'),
          decoration: BoxDecoration(
            color: zc.surfaceHigh,
            borderRadius: BorderRadius.circular(tier.cornerRadius),
            border:
                isSelected ||
                    (!isPreview &&
                        !isDense &&
                        _showsInspector &&
                        !_isLocalSelectionMode &&
                        _inspectedExport == item.fileName)
                ? Border.all(color: zc.accent, width: 2)
                : null,
          ),
          clipBehavior: Clip.antiAlias,
          child: Stack(
            fit: StackFit.expand,
            children: [
              _elasticThumbnail(
                ExportedMediaImage(
                  item: item,
                  fit: item.isVideo ? BoxFit.contain : BoxFit.cover,
                  cacheWidth: tier.thumbCacheWidth,
                  showVideoOverlay: !isDense,
                  retryGeneration: _exportPreviewGeneration,
                  errorBuilder: (_, __, ___) => Center(
                    child: Icon(
                      Icons.broken_image,
                      size: isDense ? 14 : 28,
                      color: zc.textSecondary,
                    ),
                  ),
                ),
              ),

              if (!isPreview &&
                  !isDense &&
                  !_isLocalSelectionMode &&
                  sequence != null)
                _sequenceToggle(
                  expanded: sequenceExpanded,
                  onCompose: () => _openExportedSequence(sequence),
                  onTap: () => _refresh(() {
                    _clearGalleryZoom();
                    if (!_expandedLocalSequences.remove(item.favoriteKey)) {
                      _expandedLocalSequences.add(item.favoriteKey);
                    }
                    _exportedSectionCache = null;
                  }),
                ),
              if (isSelected) ColoredBox(color: zc.accent.withAlpha(48)),
              if (!isPreview)
                Positioned(
                  right: isDense ? 2 : 4,
                  bottom: isDense ? 2 : 4,
                  child: ListenableBuilder(
                    listenable: AppSettings.instance,
                    builder: (context, _) {
                      if (!AppSettings.instance.isGalleryPhotoFavorite(
                        item.favoriteKey,
                      )) {
                        return const SizedBox.shrink();
                      }
                      return Semantics(
                        label: l10n.galleryFavoritePhoto,
                        selected: true,
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            color: ZSwatch.pureBlack.withAlpha(156),
                            shape: BoxShape.circle,
                          ),
                          child: Padding(
                            padding: EdgeInsets.all(isDense ? 2 : 4),
                            child: Icon(
                              Icons.favorite_rounded,
                              size: isDense ? 8 : 12,
                              color: ZSwatch.pureWhite,
                            ),
                          ),
                        ),
                      );
                    },
                  ),
                ),

              // 密集总览态（按月/按年）隐藏所有角标，画面纯净清爽
              if (!isDense) ...[
                // 左上角仅对 RAW 显示克制微标；普通 JPG/PNG 画面完全干净
                if (item.isRaw)
                  Positioned(top: 4, left: 4, child: _buildOverlayBadge('RAW')),

                // 左下角视频播放微标或编辑态微标
                if (item.isVideo)
                  Positioned(
                    bottom: 4,
                    left: 4,
                    child: _buildOverlayBadge(
                      'VIDEO',
                      icon: Icons.play_arrow_rounded,
                    ),
                  )
                else if (item.isOverwritten || item.isSavedAsCopy)
                  Positioned(
                    bottom: 4,
                    left: 4,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 4,
                        vertical: 1.5,
                      ),
                      decoration: BoxDecoration(
                        color: item.isOverwritten ? zc.info : zc.accent,
                        borderRadius: BorderRadius.circular(3),
                      ),
                      child: Text(
                        item.isOverwritten
                            ? l10n.galleryBadgeOverwrite
                            : l10n.galleryBadgeSaveAs,
                        style: TextStyle(
                          color: zc.onAccent,
                          fontSize: 8.5,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  ),

                // 右上角多选复选圈
                if (!isPreview && _isLocalSelectionMode)
                  Positioned(
                    top: 5,
                    right: 5,
                    child: Container(
                      width: 22,
                      height: 22,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: isSelected
                            ? zc.accent
                            : ZSwatch.pureBlack.withAlpha(110),
                        border: Border.all(
                          color: isSelected
                              ? zc.accent
                              : ZSwatch.pureWhite.withAlpha(220),
                          width: 1.4,
                        ),
                      ),
                      child: isSelected
                          ? Icon(Icons.check, size: 14, color: zc.onAccent)
                          : null,
                    ),
                  ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildOverlayBadge(String label, {IconData? icon, Color? fg}) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 4.5, vertical: 1.5),
      decoration: BoxDecoration(
        color: ZSwatch.pureBlack.withAlpha(135),
        borderRadius: BorderRadius.circular(3),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 11, color: fg ?? ZSwatch.pureWhite),
            const SizedBox(width: 2),
          ],
          Text(
            label,
            style: TextStyle(
              color: fg ?? ZSwatch.pureWhite,
              fontSize: 8.5,
              fontWeight: FontWeight.w700,
              letterSpacing: 0.2,
            ),
          ),
        ],
      ),
    );
  }

  /// 单个相机同名照片卡片（紧凑 1:1 纯图，无文件名与大小）
  Widget _buildMediaGroupCard(
    CameraMediaGroup group,
    bool isSelected,
    int index,
    List<CameraMediaGroup> visibleGroups, {
    required GalleryZoomTier tier,
    required double viewportWidth,
    required double viewportHeight,
    bool isPreview = false,
  }) {
    final zc = context.zc;
    final l10n = context.l10n;
    final isDense = tier.isDenseOverview;
    final sequence = _sequenceCovers[group];
    final sequenceExpanded = _expandedSequences.contains(sequence?.record.id);
    final isExported = !isDense && _historyManager.isExported(group.baseName);
    final isPartial =
        !isDense &&
        !isExported &&
        group.isRawAndJpeg &&
        (_historyManager.isExported('${group.baseName}.JPG') ||
            _historyManager.isExported('${group.baseName}.NEF'));

    return RepaintBoundary(
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: isPreview
            ? null
            : () {
                if (_isPinching || _pinchSettleActive) return;
                if (isDense) {
                  _zoomToDayCompactAt(index, viewportWidth, viewportHeight);
                  return;
                }
                if (_isSelectionMode) {
                  _toggleSelectGroup(group.cardKey);
                } else if (sequence != null && !sequenceExpanded) {
                  _openCameraSequence(sequence);
                } else if (_showsInspector) {
                  _refresh(() => _inspectedCameraItem = group.cardKey);
                } else if (group.isVideo) {
                  _openVideoEditor(group);
                } else {
                  _openFullScreenPreview(visibleGroups, index);
                }
              },
        onLongPressStart: (isPreview || isDense)
            ? null
            : (_) => _beginDragSelect(index),
        onLongPressEnd: (isPreview || isDense) ? null : (_) => _endDragSelect(),
        onLongPressCancel: (isPreview || isDense) ? null : _endDragSelect,
        child: Container(
          key: isPreview ? null : ValueKey(group.baseName),
          decoration: BoxDecoration(
            color: zc.surfaceHigh,
            borderRadius: BorderRadius.circular(tier.cornerRadius),
            border:
                isSelected ||
                    (!isPreview &&
                        !isDense &&
                        _showsInspector &&
                        !_isSelectionMode &&
                        _inspectedCameraItem == group.cardKey)
                ? Border.all(color: zc.accent, width: 2)
                : null,
          ),
          clipBehavior: Clip.antiAlias,
          child: Stack(
            fit: StackFit.expand,
            children: [
              // 核心缩略图展示 (铺满 1:1 正方形卡片)
              _elasticThumbnail(
                _buildThumbnailImage(
                  group.primaryItem,
                  cacheWidth: tier.thumbCacheWidth,
                  isDense: isDense,
                ),
              ),

              if (isSelected) ColoredBox(color: zc.accent.withAlpha(48)),
              if (sequence != null &&
                  !isDense &&
                  !isPreview &&
                  !_isSelectionMode)
                _cameraSequenceToggle(sequence),

              // 密集总览态（按月 / 按年）隐藏全部角标
              if (!isDense) ...[
                // 左上角仅对非纯 JPG 显示克制微标签 (JPG+RAW, RAW, MP4)
                if (!group.isJpegOnly)
                  Positioned(
                    top: 4,
                    left: 4,
                    child: _buildOverlayBadge(
                      group.formatBadge,
                      icon: group.isVideo ? Icons.play_arrow_rounded : null,
                    ),
                  ),

                // 右上角圆形复选圈：仅多选模式下出现
                if (!isPreview && _isSelectionMode)
                  Positioned(
                    top: 5,
                    right: 5,
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: () => _toggleSelectGroup(group.cardKey),
                      child: Container(
                        width: 22,
                        height: 22,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: isSelected
                              ? zc.accent
                              : ZSwatch.pureBlack.withAlpha(110),
                          border: Border.all(
                            color: isSelected
                                ? zc.accent
                                : ZSwatch.pureWhite.withAlpha(220),
                            width: 1.4,
                          ),
                        ),
                        child: isSelected
                            ? Icon(Icons.check, size: 14, color: zc.onAccent)
                            : null,
                      ),
                    ),
                  ),

                // 右下角仅在已同步 / 部分同步时显示克制指示，未同步保持纯净无字
                if (isExported)
                  Positioned(
                    bottom: 4,
                    right: 4,
                    child: Container(
                      width: 18,
                      height: 18,
                      decoration: BoxDecoration(
                        color: ZSwatch.pureBlack.withAlpha(140),
                        shape: BoxShape.circle,
                      ),
                      child: Icon(
                        Icons.check_rounded,
                        size: 12,
                        color: ZyncPalette.dark.success,
                      ),
                    ),
                  )
                else if (isPartial)
                  Positioned(
                    bottom: 4,
                    left: 4,
                    child: _buildOverlayBadge(
                      l10n.galleryBadgePartial,
                      fg: ZyncPalette.dark.warning,
                    ),
                  ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  /// 相机缩略图。
  Widget _buildThumbnailImage(
    CameraFileItem file, {
    BoxFit fit = BoxFit.cover,
    int? cacheWidth,
    bool isDense = false,
    bool isReflow = false,
  }) {
    final zc = context.zc;
    final cacheKey = cameraCacheKey(file.storageId, file.handle);
    final cached = _thumbCache[cacheKey];
    final cacheW = fit == BoxFit.cover ? (cacheWidth ?? 360) : null;
    if (cached != null && cached.isNotEmpty) {
      return _buildCameraImage(
        cached,
        file,
        fit,
        cacheWidth: cacheW,
        isDense: isDense,
      );
    }
    // An intermediate layout may briefly expose hundreds of extra tiles.
    // Reuse cached or in-flight thumbs and let the final grid fetch the rest.
    final future = isReflow ? _thumbFutures[cacheKey] : _resolveThumb(file);
    if (future == null) return ColoredBox(color: zc.surfaceHigh);
    return FutureBuilder<Uint8List>(
      future: future,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.done &&
            snapshot.hasData &&
            snapshot.data!.isNotEmpty) {
          return _buildCameraImage(
            snapshot.data!,
            file,
            fit,
            cacheWidth: cacheW,
            fadeIn: !isReflow && !_zoomBusy && !ZMotion.isDisabled(context),
            isDense: isDense,
          );
        }
        if (snapshot.connectionState == ConnectionState.waiting) {
          return ColoredBox(
            color: zc.surfaceHigh,
            child: isDense || isReflow
                ? null
                : Center(
                    child: SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(
                        strokeWidth: 1.8,
                        valueColor: AlwaysStoppedAnimation(zc.accent),
                      ),
                    ),
                  ),
          );
        }
        return _buildFallbackIcon(file, isDense: isDense);
      },
    );
  }

  /// 统一图片渲染入口。
  Widget _buildCameraImage(
    Uint8List bytes,
    CameraFileItem file,
    BoxFit fit, {
    int? cacheWidth,
    bool fadeIn = false,
    bool isDense = false,
  }) {
    // 相机 GetThumb 缩略图本身通常只有 160x120 或 320x240（约 5~40KB），
    // 若强制传入 cacheWidth: 360 会触发解码器反向插值放大并偶发步长花屏；
    // 仅当字节体积较大（如高清大图 > 120KB）或密集视图降采样时才启用 cacheWidth。
    final effectiveCacheWidth =
        (cacheWidth != null && (bytes.length >= 120 * 1024 || isDense))
        ? cacheWidth
        : null;
    return Image.memory(
      bytes,
      fit: fit,
      cacheWidth: effectiveCacheWidth,
      width: double.infinity,
      height: double.infinity,
      gaplessPlayback: true,
      frameBuilder: fadeIn
          ? (context, child, frame, wasSynchronouslyLoaded) {
              if (wasSynchronouslyLoaded) return child;
              return AnimatedOpacity(
                opacity: frame == null ? 0.0 : 1.0,
                duration: const Duration(milliseconds: 140),
                curve: Curves.easeOut,
                child: child,
              );
            }
          : null,
      errorBuilder: (_, __, ___) {
        _evictCorruptedThumb(file, bytes);
        return _buildFallbackIcon(file, isDense: isDense);
      },
    );
  }

  Widget _buildFallbackIcon(CameraFileItem file, {bool isDense = false}) {
    final zc = context.zc;
    return Center(
      child: Icon(
        file.isVideo ? Icons.videocam : Icons.photo,
        size: isDense ? 16 : 38,
        color: file.isRaw ? zc.accent : zc.textSecondary,
      ),
    );
  }
}
