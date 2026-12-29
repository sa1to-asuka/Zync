import 'package:flutter/material.dart';

import '../../engine/transfer/download_manager.dart';
import '../../l10n/l10n.dart';
import '../../protocol/connection_recovery_controller.dart';
import '../design/design.dart';
import '../widgets/adaptive_layout.dart';

/// Shared UI for every camera transfer. The same [DownloadManager] drives the
/// app-bar badge, foreground notification and this queue.
class TransferCenterScreen extends StatelessWidget {
  const TransferCenterScreen({super.key, required this.manager, this.recovery});

  final DownloadManager manager;
  final ConnectionRecoveryController? recovery;

  @override
  Widget build(BuildContext context) {
    final zc = context.zc;
    final l10n = context.l10n;
    return AnimatedBuilder(
      animation: Listenable.merge([manager, if (recovery != null) recovery!]),
      builder: (context, _) {
        final tasks = manager.tasks;
        return Scaffold(
          backgroundColor: zc.bg,
          appBar: AppBar(title: Text(l10n.transferCenterTitle)),
          body: tasks.isEmpty
              ? ZEmptyState(
                  icon: ZIcons.transfer,
                  title: l10n.transferEmptyTitle,
                  subtitle: l10n.transferEmptySubtitle,
                )
              : LayoutBuilder(
                  builder: (context, constraints) {
                    final overview = [
                      _buildReconnectBanner(context),
                      _buildSummary(context),
                    ];
                    final sections = _buildSections(context);
                    if (context.zb.isTwoPane &&
                        constraints.maxWidth >= kAdaptiveTwoPaneBreakpoint) {
                      return Row(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          SizedBox(
                            width: (constraints.maxWidth * .38).clamp(
                              320.0,
                              480.0,
                            ),
                            child: ListView(children: overview),
                          ),
                          const VerticalDivider(width: 1),
                          Expanded(
                            child: ListView(
                              padding: const EdgeInsets.only(bottom: ZSpace.xl),
                              children: sections,
                            ),
                          ),
                        ],
                      );
                    }
                    return AdaptiveContent(
                      child: ListView(
                        padding: const EdgeInsets.only(bottom: ZSpace.xl),
                        children: [
                          ...overview,
                          Divider(height: 1, color: zc.outlineVariant),
                          ...sections,
                        ],
                      ),
                    );
                  },
                ),
        );
      },
    );
  }

  Widget _buildReconnectBanner(BuildContext context) {
    final zc = context.zc;
    final zt = context.zt;
    final device = recovery;
    if (device == null) return const SizedBox.shrink();
    final lang = L10n.current.localeName;
    final waiting = manager.waitingReconnectCount;

    final String? text;
    late final Color color;
    late final IconData icon;
    switch (device.phase) {
      case RecoveryPhase.waitingForNetwork:
      case RecoveryPhase.probing:
      case RecoveryPhase.reconnecting:
      case RecoveryPhase.restoringSession:
        text = EngineL10n.recoveryBanner(
          lang,
          EngineL10n.recoveryPhase(lang, device.phase.name),
          device.attempt,
        );
        color = zc.warning;
        icon = Icons.sync_rounded;
      case RecoveryPhase.connected:
        text = EngineL10n.recoverySucceeded(lang);
        color = zc.accent;
        icon = Icons.check_circle_outline;
      case RecoveryPhase.exhausted:
        text = EngineL10n.recoveryExhausted(lang, device.lastError);
        color = zc.danger;
        icon = Icons.error_outline;
      case RecoveryPhase.idle:
        if (waiting == 0) return const SizedBox.shrink();
        text = EngineL10n.transferWaitingReconnect(lang);
        color = zc.warning;
        icon = Icons.cloud_off_outlined;
    }
    return Padding(
      padding: const EdgeInsets.fromLTRB(ZSpace.lg, ZSpace.md, ZSpace.lg, 0),
      child: ZCard(
        padding: const EdgeInsets.symmetric(
          horizontal: ZSpace.md,
          vertical: ZSpace.sm + 2,
        ),
        child: Row(
          children: <Widget>[
            Icon(icon, size: 18, color: color),
            const SizedBox(width: ZSpace.sm),
            Expanded(
              child: Text(text, style: zt.caption.copyWith(color: color)),
            ),
            if (waiting > 0) ZTag(text: '$waiting', color: color),
          ],
        ),
      ),
    );
  }

  Widget _buildSummary(BuildContext context) {
    final zc = context.zc;
    final zt = context.zt;
    final l10n = context.l10n;
    final failed = manager.failedCount;
    final queued = manager.queuedCount;
    final active = manager.activeCount;
    final totalBytes = manager.totalTransferBytes;
    final transferred = manager.transferredBytes;
    final eta = manager.remainingTime;

    return Padding(
      padding: const EdgeInsets.fromLTRB(
        ZSpace.lg,
        ZSpace.md,
        ZSpace.lg,
        ZSpace.md,
      ),
      child: ZGlass(
        radius: 26,
        padding: const EdgeInsets.all(ZSpace.lg),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Wrap(
              spacing: ZSpace.sm,
              runSpacing: ZSpace.xs,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: <Widget>[
                Text(
                  '${manager.completedCount} / ${manager.totalCount}',
                  style: zt.numeric.copyWith(
                    fontSize: 24,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                if (active > 0)
                  ZTag(
                    text: l10n.transferActiveCount(active),
                    color: zc.accent,
                  ),
                if (queued > 0)
                  ZTag(
                    text: l10n.transferQueuedCount(queued),
                    color: zc.textSecondary,
                  ),
                if (failed > 0)
                  ZTag(
                    text: l10n.transferFailedCount(failed),
                    color: zc.danger,
                  ),
                if (manager.isManualPaused || manager.pausedCount > 0)
                  ZTag(text: l10n.transferPausedTag, color: zc.warning),
              ],
            ),
            const SizedBox(height: ZSpace.sm),
            Text(
              '${l10n.queueTransferred} ${_formatBytes(transferred)} / '
              '${_formatBytes(totalBytes)}',
              style: zt.numericSmall.copyWith(color: zc.textSecondary),
            ),
            const SizedBox(height: ZSpace.xs),
            Text(
              '${l10n.queueSpeed} ${_formatRate(manager.bytesPerSecond)}'
              '  ·  ${l10n.queueRemaining} ${_formatDuration(eta)}',
              style: zt.numericSmall.copyWith(color: zc.textSecondary),
            ),
            const SizedBox(height: ZSpace.md),
            ClipRRect(
              borderRadius: ZRadius.brXs,
              child: TweenAnimationBuilder<double>(
                duration: ZMotion.of(context, ZMotion.short),
                curve: ZMotion.standard,
                tween: Tween<double>(begin: 0, end: manager.progress),
                builder: (context, value, _) => LinearProgressIndicator(
                  value: value,
                  minHeight: 8,
                  backgroundColor: zc.surfaceHighest,
                  valueColor: AlwaysStoppedAnimation<Color>(zc.accent),
                ),
              ),
            ),
            if (manager.powerPauseReason.isNotEmpty) ...<Widget>[
              const SizedBox(height: ZSpace.sm),
              Text(
                manager.powerPauseReason,
                style: zt.caption.copyWith(color: zc.warning),
              ),
            ],
            const SizedBox(height: ZSpace.md),
            Wrap(
              spacing: ZSpace.sm,
              runSpacing: ZSpace.sm,
              children: <Widget>[
                ZButton(
                  label: manager.isManualPaused
                      ? l10n.transferResumeAll
                      : l10n.transferPauseAll,
                  icon: manager.isManualPaused ? ZIcons.play : ZIcons.pause,
                  variant: ZButtonVariant.outlined,
                  size: ZButtonSize.sm,
                  onTap: manager.toggleManualPause,
                ),
                ZButton(
                  label: l10n.transferRetryFailed,
                  icon: ZIcons.refresh,
                  variant: ZButtonVariant.outlined,
                  size: ZButtonSize.sm,
                  onTap: failed > 0 ? manager.retryAllFailed : null,
                ),
                ZButton(
                  label: l10n.transferClearCompleted,
                  icon: Icons.cleaning_services_outlined,
                  variant: ZButtonVariant.outlined,
                  size: ZButtonSize.sm,
                  onTap: manager.completedCount > 0
                      ? manager.clearCompleted
                      : null,
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  List<Widget> _buildSections(BuildContext context) {
    final l10n = context.l10n;
    final active = manager.activeTasks;
    final waiting = manager.waitingTasks;
    final failed = manager.tasks
        .where((task) => task.status == DownloadTaskStatus.failed)
        .toList(growable: false);
    final completed = manager.tasks
        .where((task) => task.status == DownloadTaskStatus.completed)
        .toList(growable: false);
    final canceled = manager.tasks
        .where((task) => task.status == DownloadTaskStatus.canceled)
        .toList(growable: false);
    final sections = <Widget>[];

    if (active.isNotEmpty) {
      sections
        ..add(_sectionHeader(context, l10n.queueActive, active.length))
        ..addAll(active.map((task) => _taskPadding(context, task)));
    }
    if (waiting.isNotEmpty) {
      sections.add(_sectionHeader(context, l10n.queueWaiting, waiting.length));
      sections.add(
        ReorderableListView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          padding: EdgeInsets.zero,
          itemCount: waiting.length,
          onReorderItem: manager.reorderWaiting,
          itemBuilder: (context, index) {
            final task = waiting[index];
            return ReorderableDelayedDragStartListener(
              key: ValueKey<String>('waiting-${task.id}'),
              index: index,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(
                  ZSpace.lg,
                  ZSpace.sm,
                  ZSpace.lg,
                  0,
                ),
                child: _buildTaskTile(context, task, showDragHandle: true),
              ),
            );
          },
        ),
      );
    }
    if (failed.isNotEmpty) {
      sections
        ..add(_sectionHeader(context, l10n.queueFailed, failed.length))
        ..addAll(failed.map((task) => _taskPadding(context, task)));
    }
    if (completed.isNotEmpty) {
      sections
        ..add(_sectionHeader(context, l10n.queueDone, completed.length))
        ..addAll(completed.map((task) => _taskPadding(context, task)));
    }
    if (canceled.isNotEmpty) {
      sections
        ..add(
          _sectionHeader(
            context,
            l10n.transferStatusCancelled,
            canceled.length,
          ),
        )
        ..addAll(canceled.map((task) => _taskPadding(context, task)));
    }
    return sections;
  }

  Widget _sectionHeader(BuildContext context, String title, int count) {
    final zt = context.zt;
    final zc = context.zc;
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        ZSpace.lg,
        ZSpace.lg,
        ZSpace.lg,
        ZSpace.xs,
      ),
      child: Row(
        children: <Widget>[
          Text(title, style: zt.labelLarge.copyWith(color: zc.textSecondary)),
          const SizedBox(width: ZSpace.xs),
          Text(
            '$count',
            style: zt.numericSmall.copyWith(color: zc.textTertiary),
          ),
        ],
      ),
    );
  }

  Widget _taskPadding(BuildContext context, DownloadTask task) => Padding(
    padding: const EdgeInsets.fromLTRB(ZSpace.lg, ZSpace.sm, ZSpace.lg, 0),
    child: _buildTaskTile(context, task),
  );

  Widget _buildTaskTile(
    BuildContext context,
    DownloadTask task, {
    bool showDragHandle = false,
  }) {
    final zc = context.zc;
    final zt = context.zt;
    final l10n = context.l10n;
    final file = task.fileItem;
    final lang = L10n.current.localeName;
    final statusText = switch (task.status) {
      DownloadTaskStatus.queued => l10n.transferStatusQueued,
      DownloadTaskStatus.downloading => l10n.transferStatusDownloadingPct(
        (task.progress * 100).round(),
      ),
      DownloadTaskStatus.paused => l10n.transferPausedTag,
      DownloadTaskStatus.completed => l10n.transferStatusCompleted,
      DownloadTaskStatus.failed => l10n.transferStatusFailedReason(
        task.error ?? l10n.commonUnknownError,
      ),
      DownloadTaskStatus.canceled => l10n.transferStatusCancelled,
      DownloadTaskStatus.pausedWaitingReconnect =>
        EngineL10n.transferWaitingReconnect(lang),
    };
    final badge = file.isRaw
        ? 'RAW'
        : file.isVideo
        ? 'VIDEO'
        : 'JPG';
    final showProgress =
        task.status == DownloadTaskStatus.downloading ||
        task.status == DownloadTaskStatus.paused ||
        task.downloadedBytes > 0;

    return ZCard(
      padding: const EdgeInsets.symmetric(
        horizontal: ZSpace.md,
        vertical: ZSpace.sm + 2,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              ZTag(text: badge, color: zc.accent),
              if (showDragHandle) ...<Widget>[
                const SizedBox(width: ZSpace.xs),
                Icon(Icons.drag_indicator, size: 18, color: zc.textTertiary),
              ],
              const SizedBox(width: ZSpace.sm),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      file.fileName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: zt.body.copyWith(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      '${_formatBytes(task.downloadedBytes)} / '
                      '${_formatBytes(task.totalBytes)}  ·  $statusText',
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: zt.numericSmall.copyWith(
                        color: task.status == DownloadTaskStatus.failed
                            ? zc.danger
                            : zc.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: ZSpace.xs),
              _buildTaskActions(context, task),
            ],
          ),
          if (showProgress) ...<Widget>[
            const SizedBox(height: ZSpace.xs + 2),
            ClipRRect(
              borderRadius: ZRadius.brXs,
              child: LinearProgressIndicator(
                value: task.progress.clamp(0.0, 1.0),
                minHeight: 4,
                backgroundColor: zc.surfaceHighest,
                valueColor: AlwaysStoppedAnimation<Color>(
                  task.status == DownloadTaskStatus.failed
                      ? zc.danger
                      : zc.accent,
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildTaskActions(BuildContext context, DownloadTask task) {
    final l10n = context.l10n;
    final buttons = <Widget>[];

    void add(IconData icon, String tooltip, VoidCallback? onTap) {
      buttons.add(
        ZIconButton(
          icon: icon,
          tooltip: tooltip,
          size: 32,
          iconSize: 17,
          onTap: onTap,
        ),
      );
    }

    switch (task.status) {
      case DownloadTaskStatus.queued:
        add(Icons.vertical_align_top, l10n.queueNext, () {
          manager.prioritizeTask(task);
        });
        add(ZIcons.pause, l10n.queuePause, () {
          manager.pauseTask(task);
        });
        add(Icons.close, l10n.commonCancel, () {
          manager.cancelTask(task);
        });
      case DownloadTaskStatus.downloading:
        if (task.cancelRequested) {
          add(Icons.hourglass_bottom_rounded, l10n.commonCancel, null);
        } else {
          add(ZIcons.pause, l10n.queuePause, () {
            manager.pauseTask(task);
          });
          add(Icons.close, l10n.commonCancel, () {
            manager.cancelTask(task);
          });
        }
      case DownloadTaskStatus.paused:
        add(ZIcons.play, l10n.queueResume, () {
          manager.resumeTask(task);
        });
        add(Icons.close, l10n.commonCancel, () {
          manager.cancelTask(task);
        });
      case DownloadTaskStatus.pausedWaitingReconnect:
        add(ZIcons.refresh, l10n.commonRetry, () {
          manager.retryTask(task);
        });
        add(Icons.close, l10n.commonCancel, () {
          manager.cancelTask(task);
        });
      case DownloadTaskStatus.failed:
        add(ZIcons.refresh, l10n.commonRetry, () {
          manager.retryTask(task);
        });
        add(Icons.close, l10n.commonRemove, () {
          manager.removeTask(task);
        });
      case DownloadTaskStatus.completed:
      case DownloadTaskStatus.canceled:
        add(Icons.close, l10n.commonRemove, () {
          manager.removeTask(task);
        });
    }
    return Row(mainAxisSize: MainAxisSize.min, children: buttons);
  }

  static String _formatBytes(int bytes) {
    if (bytes >= 1024 * 1024 * 1024) {
      return '${(bytes / (1024 * 1024 * 1024)).toStringAsFixed(1)} GB';
    }
    if (bytes >= 1024 * 1024) {
      return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
    }
    if (bytes >= 1024) return '${(bytes / 1024).toStringAsFixed(0)} KB';
    return '$bytes B';
  }

  static String _formatRate(double bytesPerSecond) {
    if (bytesPerSecond <= 0) return '0 KB/s';
    return '${_formatBytes(bytesPerSecond.round())}/s';
  }

  static String _formatDuration(Duration? duration) {
    if (duration == null) return '--';
    final seconds = duration.inSeconds;
    if (seconds < 60) return '${seconds}s';
    final minutes = seconds ~/ 60;
    final remainder = seconds % 60;
    if (minutes < 60) {
      return '${minutes}m ${remainder.toString().padLeft(2, '0')}s';
    }
    final hours = minutes ~/ 60;
    return '${hours}h ${(minutes % 60).toString().padLeft(2, '0')}m';
  }
}
