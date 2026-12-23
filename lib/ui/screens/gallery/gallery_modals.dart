part of '../gallery_screen.dart';

class _DownloadChoice {
  const _DownloadChoice(this.format, {required this.includeVideos});

  final SyncFormat format;
  final bool includeVideos;
}

extension _GalleryModals on GalleryScreenState {
  String _downloadItemKey(CameraFileItem item) {
    return '${item.storageId}|${item.fileName}|${item.captureDate}|${item.size}';
  }

  Future<Set<String>> _downloadedKeysFor(
    Iterable<DownloadGroupFormats> groups,
  ) async {
    final downloaded = <String>{};
    final history = ExportHistoryManager();
    for (final group in groups) {
      for (final item in <CameraFileItem?>[
        group.jpeg,
        group.raw,
        group.video,
      ].whereType<CameraFileItem>()) {
        try {
          final local = history.findExportedItem(
            item.fileName,
            sourceKey: ExportHistoryManager.sourceKey(
              item.storageId,
              item.fileName,
              item.size,
              item.captureDate,
            ),
          );
          if (local == null) continue;
          final file = await history.ensureLocalFile(local);
          if (await file.exists() && await file.length() == item.size) {
            downloaded.add(_downloadItemKey(item));
          }
        } catch (_) {
          // Missing or unreadable local files remain downloadable.
        }
      }
    }
    return downloaded;
  }

  Future<DownloadPlan?> _chooseDownloadPlan(
    List<CameraMediaGroup> groups,
  ) async {
    final formats = groups
        .map(
          (group) => DownloadGroupFormats(
            jpeg: group.jpegItem,
            raw: group.rawItem,
            video: group.videoItem,
          ),
        )
        .toList(growable: false);
    final downloaded = await _downloadedKeysFor(formats);
    if (!mounted) return null;
    final prefs = AppSettings.instance;
    final defaultValue = prefs.syncFormat;
    final hasVideo = formats.any((item) => item.video != null);
    var includeVideos = hasVideo;
    late SyncFormat selectedFormat;

    if (prefs.askFormat) {
      final choice = await showModalBottomSheet<_DownloadChoice>(
        context: context,
        isScrollControlled: true,
        backgroundColor: context.zc.surfaceElevated,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
        ),
        builder: (sheetContext) {
          return StatefulBuilder(
            builder: (context, setSheetState) {
              final summaries = summarizeDownloadPlans(
                formats,
                includeVideos: includeVideos,
                skipDownloaded: prefs.skipDownloaded,
                isDownloaded: (item) =>
                    downloaded.contains(_downloadItemKey(item)),
              );
              return _buildExportFormatSheet(
                context,
                summaries: summaries,
                groupCount: formats.length,
                defaultValue: defaultValue,
                includeVideos: includeVideos,
                hasVideos: hasVideo,
                onIncludeVideosChanged: (value) {
                  setSheetState(() => includeVideos = value);
                },
              );
            },
          );
        },
      );
      if (choice == null) return null;
      selectedFormat = choice.format;
      includeVideos = choice.includeVideos;
    } else {
      selectedFormat = defaultValue;
    }

    // Keep the latest confirmed choice even while memory is disabled. The
    // getter still uses the fixed default until the user enables memory again,
    // but cancelling the next picker never loses that confirmed preference.
    prefs.updatePreferences(() => prefs.lastFormat = selectedFormat);
    final plan = buildDownloadPlan(
      formats,
      selectedFormat,
      includeVideos: includeVideos,
      skipDownloaded: prefs.skipDownloaded,
      isDownloaded: (item) => downloaded.contains(_downloadItemKey(item)),
    );
    if (mounted && plan.items.isEmpty) {
      showZToast(
        context,
        context.l10n.downloadPlanEmpty,
        tone: ZStatusTone.warning,
      );
      return null;
    }
    return plan;
  }

  /// Download mode panel. Every mode previews real selection count, byte size
  /// and locally skipped files before the user commits to it.
  Widget _buildExportFormatSheet(
    BuildContext ctx, {
    required List<DownloadPlanSummary> summaries,
    required int groupCount,
    required SyncFormat defaultValue,
    required bool includeVideos,
    required bool hasVideos,
    required ValueChanged<bool> onIncludeVideosChanged,
  }) {
    final zc = ctx.zc;
    final zt = ctx.zt;
    final l10n = ctx.l10n;
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(
              child: Container(
                width: 36,
                height: 4,
                decoration: BoxDecoration(
                  color: zc.outlineStrong,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            const SizedBox(height: 16),
            Text(l10n.galleryExportFormatTitle, style: zt.titleMedium),
            const SizedBox(height: 6),
            Text(
              l10n.galleryExportFormatPrompt(groupCount),
              style: zt.bodySmall.copyWith(color: zc.textSecondary),
            ),
            if (hasVideos) ...<Widget>[
              const SizedBox(height: 10),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(l10n.syncVideos, style: zt.body),
                value: includeVideos,
                onChanged: onIncludeVideosChanged,
              ),
            ],
            const SizedBox(height: 10),
            for (final summary in summaries) ...<Widget>[
              _buildDownloadModeTile(
                ctx,
                summary,
                selected: summary.format == defaultValue,
                includeVideos: includeVideos,
              ),
              const SizedBox(height: 8),
            ],
            Align(
              alignment: Alignment.centerRight,
              child: TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: Text(l10n.commonCancel),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildDownloadModeTile(
    BuildContext ctx,
    DownloadPlanSummary summary, {
    required bool selected,
    required bool includeVideos,
  }) {
    final zc = ctx.zc;
    final zt = ctx.zt;
    final l10n = ctx.l10n;
    final enabled = summary.itemCount > 0;
    final icon = switch (summary.format) {
      SyncFormat.jpeg => Icons.image_outlined,
      SyncFormat.raw => Icons.raw_on_outlined,
      SyncFormat.both => Icons.collections_outlined,
      SyncFormat.jpegFirst => Icons.low_priority_rounded,
      SyncFormat.missing => Icons.playlist_add_check_rounded,
    };
    return InkWell(
      onTap: enabled
          ? () => Navigator.pop(
              ctx,
              _DownloadChoice(summary.format, includeVideos: includeVideos),
            )
          : null,
      borderRadius: BorderRadius.circular(ZRadius.md),
      child: Opacity(
        opacity: enabled ? 1 : 0.48,
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: zc.surfaceHigh,
            borderRadius: BorderRadius.circular(ZRadius.md),
            border: Border.all(
              color: selected ? zc.accent : zc.outline,
              width: selected ? 1.3 : 0.8,
            ),
          ),
          child: Row(
            children: <Widget>[
              Icon(icon, color: selected ? zc.accent : zc.textSecondary),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(summary.format.label(l10n), style: zt.titleSmall),
                    const SizedBox(height: 3),
                    Text(
                      l10n.downloadPlanStats(
                        summary.itemCount,
                        _formatDownloadBytes(summary.totalBytes),
                        summary.skippedCount,
                      ),
                      style: zt.bodySmall.copyWith(color: zc.textTertiary),
                    ),
                  ],
                ),
              ),
              Icon(Icons.arrow_forward_ios, size: 14, color: zc.textTertiary),
            ],
          ),
        ),
      ),
    );
  }

  String _formatDownloadBytes(int bytes) {
    if (bytes >= 1024 * 1024 * 1024) {
      return '${(bytes / (1024 * 1024 * 1024)).toStringAsFixed(1)} GB';
    }
    if (bytes >= 1024 * 1024) {
      return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
    }
    if (bytes >= 1024) return '${(bytes / 1024).toStringAsFixed(0)} KB';
    return '$bytes B';
  }

  /// 阻塞式传输进度对话框 (避免用户并发冲突操作)
  void _showBlockingTransferDialog(
    List<CameraFileItem> files, {
    void Function(int completedCount)? onCompleted,
  }) {
    widget.downloadManager.enqueueAll(files);
    _backgroundPrefetchHold = true;

    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (ctx) {
        return PopScope(
          canPop: false,
          child: StatefulBuilder(
            builder: (dialogCtx, setDialogState) {
              return AnimatedBuilder(
                animation: widget.downloadManager,
                builder: (context, _) {
                  final zc = context.zc;
                  final zt = context.zt;
                  final l10n = context.l10n;
                  final dm = widget.downloadManager;
                  final task = dm.currentTask;

                  final fileHandles = files.map((f) => f.handle).toSet();
                  final completedInBatch = dm.tasks
                      .where(
                        (t) =>
                            fileHandles.contains(t.fileItem.handle) &&
                            t.status == DownloadTaskStatus.completed,
                      )
                      .length;
                  final failedInBatch = dm.tasks
                      .where(
                        (t) =>
                            fileHandles.contains(t.fileItem.handle) &&
                            t.status == DownloadTaskStatus.failed,
                      )
                      .length;
                  final isAllDone =
                      (completedInBatch + failedInBatch) >= files.length;

                  if (isAllDone) {
                    WidgetsBinding.instance.addPostFrameCallback((_) {
                      if (Navigator.canPop(dialogCtx)) {
                        Navigator.pop(dialogCtx);
                        if (onCompleted != null) onCompleted(completedInBatch);
                        if (this.context.mounted) {
                          showZToast(
                            this.context,
                            this.context.l10n.galleryExportBatchSuccessToast(
                              completedInBatch,
                            ),
                            tone: ZStatusTone.success,
                          );
                        }
                      }
                    });
                  }

                  final batchProgress = files.isNotEmpty
                      ? (completedInBatch / files.length).clamp(0.0, 1.0)
                      : 0.0;
                  final currentTaskProgress = task?.progress ?? 0.0;

                  return AlertDialog(
                    backgroundColor: zc.surfaceElevated,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(ZRadius.lg),
                      side: BorderSide(color: zc.outline, width: 0.8),
                    ),
                    title: Row(
                      children: [
                        SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(
                            strokeWidth: 2.5,
                            valueColor: AlwaysStoppedAnimation(zc.accent),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Text(
                            l10n.galleryExportingModalTitle,
                            style: zt.titleMedium,
                          ),
                        ),
                      ],
                    ),
                    content: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          l10n.galleryExportingSocketNotice,
                          style: zt.bodySmall.copyWith(color: zc.textSecondary),
                        ),
                        const SizedBox(height: 16),

                        // 当前文件与进度
                        if (task != null) ...[
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Expanded(
                                child: Text(
                                  task.fileItem.fileName,
                                  style: zt.labelLarge,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                              Text(
                                '${(currentTaskProgress * 100).toStringAsFixed(0)}%',
                                style: zt.mono.copyWith(color: zc.accent),
                              ),
                            ],
                          ),
                          const SizedBox(height: 6),
                          ClipRRect(
                            borderRadius: BorderRadius.circular(ZRadius.xs),
                            child: LinearProgressIndicator(
                              value: currentTaskProgress,
                              backgroundColor: zc.outline,
                              valueColor: AlwaysStoppedAnimation(zc.accent),
                              minHeight: 4,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            l10n.galleryExportingSingleSize(
                              task.fileItem.sizeFormatted,
                            ),
                            style: zt.caption.copyWith(color: zc.textTertiary),
                          ),
                          const SizedBox(height: 14),
                        ],

                        // 总体批次进度
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(
                              l10n.galleryExportingBatchProgress(
                                completedInBatch + 1,
                                files.length,
                              ),
                              style: zt.bodySmall,
                            ),
                            Text(
                              '${(batchProgress * 100).toStringAsFixed(0)}%',
                              style: zt.mono.copyWith(color: zc.textSecondary),
                            ),
                          ],
                        ),
                        const SizedBox(height: 6),
                        ClipRRect(
                          borderRadius: BorderRadius.circular(ZRadius.xs),
                          child: LinearProgressIndicator(
                            value: batchProgress,
                            backgroundColor: zc.outline,
                            valueColor: AlwaysStoppedAnimation(zc.success),
                            minHeight: 3,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          l10n.galleryExportingSavePath,
                          style: zt.caption.copyWith(color: zc.textTertiary),
                        ),
                      ],
                    ),
                    actions: [
                      TextButton(
                        onPressed: () {
                          dm.cancelAll();
                          Navigator.pop(dialogCtx);
                        },
                        child: Text(
                          l10n.galleryCancelRemainingTasks,
                          style: zt.labelLarge.copyWith(color: zc.danger),
                        ),
                      ),
                    ],
                  );
                },
              );
            },
          ),
        );
      },
    ).whenComplete(() {
      _backgroundPrefetchHold = false;
    });
  }

  Widget _buildDeleteScopeSheet(BuildContext ctx, int groupCount) {
    final zc = ctx.zc;
    final zt = ctx.zt;
    final l10n = ctx.l10n;
    final options = <(_DeleteScope, IconData, String, String)>[
      (
        _DeleteScope.localOnly,
        Icons.phone_android,
        l10n.galleryDeleteLocalOnlyTitle,
        l10n.galleryDeleteLocalOnlySub,
      ),
      (
        _DeleteScope.localAndCamera,
        Icons.sd_card,
        l10n.galleryDeleteBothTitle,
        l10n.galleryDeleteBothSub,
      ),
    ];
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(
              child: Container(
                width: 36,
                height: 4,
                decoration: BoxDecoration(
                  color: zc.outlineStrong,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            const SizedBox(height: 16),
            Text(
              l10n.galleryDeleteGroupsTitle(groupCount),
              style: zt.titleMedium,
            ),
            const SizedBox(height: 6),
            Text(
              l10n.galleryDeleteGroupsPrompt,
              style: zt.bodySmall.copyWith(color: zc.textSecondary),
            ),
            const SizedBox(height: 14),
            for (final (scope, icon, title, subtitle) in options)
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: InkWell(
                  borderRadius: BorderRadius.circular(ZRadius.md),
                  onTap: () => Navigator.pop(ctx, scope),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 13,
                    ),
                    decoration: BoxDecoration(
                      color: zc.surfaceHigh,
                      borderRadius: BorderRadius.circular(ZRadius.md),
                      border: Border.all(color: zc.outline),
                    ),
                    child: Row(
                      children: [
                        Icon(
                          icon,
                          color: scope == _DeleteScope.localAndCamera
                              ? zc.danger
                              : zc.accent,
                          size: 20,
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(title, style: zt.titleSmall),
                              const SizedBox(height: 2),
                              Text(
                                subtitle,
                                style: zt.bodySmall.copyWith(
                                  color: zc.textSecondary,
                                ),
                              ),
                            ],
                          ),
                        ),
                        Icon(
                          Icons.chevron_right,
                          color: zc.textTertiary,
                          size: 18,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildDeleteConfirmDialog(
    BuildContext ctx,
    int groupCount,
    _DeleteScope scope,
  ) {
    var dontAskAgain = false;
    return StatefulBuilder(
      builder: (context, setDialogState) {
        final zc = context.zc;
        final zt = context.zt;
        final l10n = context.l10n;
        return AlertDialog(
          backgroundColor: zc.surfaceElevated,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(ZRadius.lg),
            side: BorderSide(color: zc.outline, width: 0.8),
          ),
          title: Text(l10n.galleryConfirmDeleteTitle, style: zt.titleMedium),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                scope == _DeleteScope.localAndCamera
                    ? l10n.galleryConfirmDeleteBothBody(groupCount)
                    : l10n.galleryConfirmDeleteLocalBody(groupCount),
                style: zt.bodySmall,
              ),
              const SizedBox(height: 8),
              Text(
                l10n.galleryIrreversibleHint,
                style: zt.bodySmall.copyWith(
                  color: zc.danger,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 6),
              InkWell(
                onTap: () => setDialogState(() => dontAskAgain = !dontAskAgain),
                child: Row(
                  children: [
                    Checkbox(
                      value: dontAskAgain,
                      onChanged: (v) =>
                          setDialogState(() => dontAskAgain = v ?? false),
                    ),
                    Expanded(
                      child: Text(
                        l10n.galleryDontAskAgain,
                        style: zt.bodySmall.copyWith(color: zc.textSecondary),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: Text(l10n.commonNo),
            ),
            TextButton(
              onPressed: () {
                if (dontAskAgain) AppSettings.instance.setConfirmDelete(false);
                Navigator.pop(context, true);
              },
              child: Text(l10n.commonYes, style: TextStyle(color: zc.danger)),
            ),
          ],
        );
      },
    );
  }
}
