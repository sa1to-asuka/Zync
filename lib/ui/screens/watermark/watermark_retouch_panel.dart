part of '../watermark_screen.dart';

/// 第 4 工作台「精修消除」面板：
/// - 无裁剪 4 等分顶部子工具栏（人像精修 / 魔法消除 / 手推液化 / 抠图虚化）；
/// - 14 项人像精修参数（美肤匀净 / 五官精雕 / 骨相美型）+ 5 套一键人像预设；
/// - 多尺度 PatchMatch 无痕点修 + LaMa AI 深度消除（支持画笔/套索 & 双指缩放）；
/// - 手推液化（推拉/收缩/膨胀）与按需端侧抠图（MODNet 25MB / BiRefNet 109MB）。
extension _WatermarkScreenRetouchPanel on WatermarkScreenState {
  Widget _buildRetouchPanel() {
    final zc = context.zc;
    final l10n = context.l10n;
    return Column(
      children: [
        // Row 1: 4 等分全宽子工具栏，窄屏下 4 个按钮同时完整可见，无截断无横向滚动冲突
        Container(
          padding: const EdgeInsets.fromLTRB(10, 7, 10, 5),
          decoration: BoxDecoration(
            color: zc.surface,
            border: Border(bottom: BorderSide(color: zc.outline, width: 0.5)),
          ),
          child: Row(
            children: [
              Expanded(
                child: _retouchToolPill(
                  tool: RetouchSubTool.portrait,
                  icon: Icons.face_retouching_natural,
                  label: l10n.retouchSubPortrait,
                ),
              ),
              const SizedBox(width: 5),
              Expanded(
                child: _retouchToolPill(
                  tool: RetouchSubTool.erase,
                  icon: Icons.auto_fix_high,
                  label: l10n.retouchSubErase,
                ),
              ),
              const SizedBox(width: 5),
              Expanded(
                child: _retouchToolPill(
                  tool: RetouchSubTool.liquify,
                  icon: Icons.gesture,
                  label: l10n.retouchSubLiquify,
                ),
              ),
              const SizedBox(width: 5),
              Expanded(
                child: _retouchToolPill(
                  tool: RetouchSubTool.matte,
                  icon: Icons.blur_on,
                  label: l10n.retouchSubMatte,
                ),
              ),
            ],
          ),
        ),
        // Row 2: 紧凑操作栏（撤销 / 重做 / 重置 / AI 模型管理 + 下载指示）
        Container(
          height: 34,
          padding: const EdgeInsets.symmetric(horizontal: 10),
          decoration: BoxDecoration(
            color: zc.surface,
            border: Border(bottom: BorderSide(color: zc.outline, width: 0.6)),
          ),
          child: Row(
            children: [
              Expanded(
                child: ListenableBuilder(
                  listenable: RetouchModelManager.instance,
                  builder: (ctx, _) {
                    final activeDl = RetouchModelManager
                        .instance.downloads.values
                        .where((e) => e.isActive)
                        .toList();
                    if (activeDl.isNotEmpty) {
                      final ev = activeDl.first;
                      final pct = (ev.progress * 100).round().clamp(0, 100);
                      final spd = ev.speedLabel.isNotEmpty ? ' · ${ev.speedLabel}' : '';
                      return Text(
                        '${l10n.retouchModelDownloading(pct)}$spd',
                        style: TextStyle(fontSize: 10.5, color: zc.accent),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      );
                    }
                    return Text(
                      switch (_retouchSubTool) {
                        RetouchSubTool.portrait =>
                          l10n.retouchPortraitSummary,
                        RetouchSubTool.erase => _retouchEraseEngine ==
                                EraseEngine.fastTelea
                            ? l10n.retouchEraseEngineFast
                            : l10n.retouchEraseEngineAi,
                        RetouchSubTool.liquify => l10n.retouchSubLiquify,
                        RetouchSubTool.matte => _retouchMatteModel ==
                                RetouchModelId.modnet
                            ? 'MODNet · 24.7 MB'
                            : 'BiRefNet · 109.2 MB',
                      },
                      style: TextStyle(fontSize: 10.5, color: zc.textSecondary),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    );
                  },
                ),
              ),
              IconButton(
                visualDensity: VisualDensity.compact,
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
                iconSize: 17,
                tooltip: l10n.commonUndo,
                onPressed: _retouchHistory.canUndo ? _undoRetouch : null,
                icon: const Icon(Icons.undo),
              ),
              IconButton(
                visualDensity: VisualDensity.compact,
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
                iconSize: 17,
                tooltip: l10n.commonRedo,
                onPressed: _retouchHistory.canRedo ? _redoRetouch : null,
                icon: const Icon(Icons.redo),
              ),
              IconButton(
                visualDensity: VisualDensity.compact,
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
                iconSize: 17,
                tooltip: l10n.commonReset,
                onPressed: (_retouchState.isActive ||
                        _pendingAiEraseOps.isNotEmpty)
                    ? _resetRetouch
                    : null,
                icon: const Icon(Icons.restart_alt),
              ),
              InkWell(
                onTap: _openRetouchModelManagerSheet,
                borderRadius: BorderRadius.circular(ZRadius.pill),
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: zc.surfaceHigh,
                    borderRadius: BorderRadius.circular(ZRadius.pill),
                    border: Border.all(color: zc.outline),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.download_for_offline_outlined,
                          size: 13, color: zc.accent),
                      const SizedBox(width: 4),
                      Text(
                        l10n.retouchModelsManage,
                        style: TextStyle(
                          fontSize: 10.5,
                          fontWeight: FontWeight.w600,
                          color: zc.textPrimary,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
        Expanded(
          child: switch (_retouchSubTool) {
            RetouchSubTool.portrait => _buildRetouchPortraitSubPanel(),
            RetouchSubTool.erase => _buildRetouchEraseSubPanel(),
            RetouchSubTool.liquify => _buildRetouchLiquifySubPanel(),
            RetouchSubTool.matte => _buildRetouchMatteSubPanel(),
          },
        ),
      ],
    );
  }

  Widget _retouchToolPill({
    required RetouchSubTool tool,
    required IconData icon,
    required String label,
  }) {
    final zc = context.zc;
    final selected = _retouchSubTool == tool;
    return InkWell(
      onTap: () {
        _finishPortraitSlider();
        final leavingMask = _editingSkinMask && tool != RetouchSubTool.portrait;
        _updateState(() {
          if (leavingMask) _closeSkinMask();
          _retouchSubTool = tool;
          _portraitShowBefore = false;
        });
        if (leavingMask) _scheduleRetouchPreview(immediate: true);
        if (tool == RetouchSubTool.portrait) {
          _ensureRetouchFaceScan();
        }
      },
      borderRadius: BorderRadius.circular(ZRadius.sm),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 5),
        decoration: BoxDecoration(
          color: selected ? zc.accentContainer : zc.surfaceHigh,
          borderRadius: BorderRadius.circular(ZRadius.sm),
          border: Border.all(
            color: selected ? zc.accent : zc.outline,
            width: selected ? 1.1 : 0.7,
          ),
        ),
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon,
                  size: 13.5, color: selected ? zc.accent : zc.textSecondary),
              const SizedBox(width: 3.5),
              Text(
                label,
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                  color: selected ? zc.accent : zc.textPrimary,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildRetouchPortraitSubPanel() {
    final zc = context.zc;
    final l10n = context.l10n;
    final strings = PortraitText(context);
    final mesh = _retouchFaceMesh;
    final facesCount = mesh?.faces.length ?? 0;
    final hasFace = facesCount > 0;
    final target = _retouchState.portraitTarget;
    final selection = mesh?.forPortraitTarget(target).faces.firstOrNull;
    final canAdjust = hasFace && (target == null || selection != null);
    if (_editingSkinMask) {
      return ListView(
        padding: const EdgeInsets.all(12),
        children: [
          Row(
            children: [
              Expanded(child: Text(strings.skinSelection)),
              TextButton(
                onPressed: _toggleSkinMask,
                child: Text(strings.done),
              ),
            ],
          ),
          Text(
            !_buildingSkinMask && _skinMaskOverlay == null
                ? strings.maskUnavailable
                : strings.maskHint,
            style: TextStyle(color: zc.textSecondary, fontSize: 12),
          ),
          if (_buildingSkinMask)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 6),
              child: LinearProgressIndicator(),
            ),
          Wrap(
            spacing: 6,
            children: [
              ChoiceChip(
                label: Text(strings.protect),
                selected: !_restoringSkinMask,
                onSelected: (_) => setState(() => _restoringSkinMask = false),
              ),
              ChoiceChip(
                label: Text(strings.restore),
                selected: _restoringSkinMask,
                onSelected: (_) => setState(() => _restoringSkinMask = true),
              ),
              TextButton(
                onPressed: _retouchState.skinMaskStrokes.isEmpty
                    ? null
                    : () => _updateRetouchState(
                        _retouchState.copyWith(skinMaskStrokes: const []),
                        immediate: true,
                      ),
                child: Text(strings.clearSelection),
              ),
            ],
          ),
          Text(strings.brushSize, style: TextStyle(color: zc.textSecondary)),
          Slider(
            value: _skinMaskBrushRadius,
            min: .008,
            max: .09,
            divisions: 20,
            semanticFormatterCallback: (value) => '${(value * 200).round()}%',
            onChanged: (value) => setState(() => _skinMaskBrushRadius = value),
          ),
        ],
      );
    }
    final faces = [
      for (final face in mesh?.faces ?? const <RetouchDetectedFace>[])
        if (face.bounds case final bounds?) (face: face, bounds: bounds),
    ]..sort((a, b) => a.bounds.center.dx.compareTo(b.bounds.center.dx));
    Widget portraitSlider({
      required String label,
      required double value,
      required ValueChanged<double> change,
      bool enabled = true,
    }) => _retouchSlider(
      label: label,
      value: value,
      enabled: enabled,
      onChanged: change,
      onChangeStart: (_) => _startPortraitSlider(),
      onChangeEnd: (_) => _finishPortraitSlider(),
    );

    final presets = <(RetouchPortraitPreset, String)>[
      (RetouchPortraitPreset.reset, strings.reset),
      (RetouchPortraitPreset.naturalTexture, l10n.retouchPresetNatural),
      (RetouchPortraitPreset.coolPorcelain, l10n.retouchPresetPorcelain),
      (RetouchPortraitPreset.sculptedCamera, l10n.retouchPresetSculpted),
      (RetouchPortraitPreset.menClean, l10n.retouchPresetMenClean),
    ];

    return ListView(
      padding: const EdgeInsets.fromLTRB(14, 8, 14, 14),
      children: [
        // 人脸 468 点网格识别状态条
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
          decoration: BoxDecoration(
            color: hasFace ? zc.accentContainer.withAlpha(80) : zc.surfaceHigh,
            borderRadius: BorderRadius.circular(ZRadius.sm),
            border: Border.all(color: hasFace ? zc.accent : zc.outline),
          ),
          child: Row(
            children: [
              if (_retouchDetectingFaces)
                SizedBox(
                  width: 13,
                  height: 13,
                  child: CircularProgressIndicator(
                    strokeWidth: 1.8,
                    color: zc.accent,
                  ),
                )
              else
                Icon(
                  hasFace ? Icons.face_retouching_natural : Icons.face_outlined,
                  size: 14,
                  color: hasFace ? zc.accent : zc.textSecondary,
                ),
              const SizedBox(width: 7),
              Expanded(
                child: Text(
                  _retouchDetectingFaces
                      ? l10n.retouchFaceDetecting
                      : hasFace
                          ? l10n.retouchFaceDetected(facesCount)
                          : (Platform.isAndroid
                              ? l10n.retouchFaceNone
                              : l10n.retouchFaceUnavailable),
                  style: TextStyle(
                    fontSize: 10.5,
                    color: hasFace ? zc.textPrimary : zc.textSecondary,
                  ),
                ),
              ),
              if (Platform.isAndroid && !_retouchDetectingFaces)
                TextButton(
                  style: TextButton.styleFrom(
                    visualDensity: VisualDensity.compact,
                    padding: const EdgeInsets.symmetric(horizontal: 6),
                    minimumSize: const Size(0, 24),
                  ),
                  onPressed: () => _ensureRetouchFaceScan(force: true),
                  child: Text(
                    l10n.retouchRedetectFace,
                    style: const TextStyle(fontSize: 10.5),
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: 8),
        if (faces.length > 1 || target != null) ...[
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              spacing: 6,
              children: [
                ChoiceChip(
                  label: Text(strings.everyone),
                  selected: target == null,
                  onSelected: (_) => _selectPortraitTarget(null),
                ),
                for (final (index, entry) in faces.indexed)
                  ChoiceChip(
                    key: ValueKey('retouch_target_${index + 1}'),
                    label: Text(strings.face(index + 1)),
                    avatar: const Icon(Icons.face_outlined, size: 15),
                    selected: target != null && identical(entry.face, selection),
                    onSelected: (_) => _selectPortraitTarget(entry.bounds),
                  ),
              ],
            ),
          ),
          if (!canAdjust && target != null && !_retouchDetectingFaces)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: Text(strings.missingTarget, style: TextStyle(color: zc.textSecondary)),
            ),
        ],
        Row(
          children: [
            Expanded(
              child: portraitSlider(
                label: strings.intensity,
                value: _retouchState.portraitIntensity,
                enabled: canAdjust && _retouchState.isPortraitActive,
                change: (value) => _updateRetouchState(
                  _retouchState.copyWith(portraitIntensity: value),
                ),
              ),
            ),
            const SizedBox(width: 6),
            IconButton(
              key: const ValueKey('retouch_compare_toggle'),
              tooltip: _portraitShowBefore ? strings.showAfter : strings.showBefore,
              isSelected: _portraitShowBefore,
              icon: const Icon(Icons.compare_outlined),
              selectedIcon: const Icon(Icons.compare),
              onPressed: !_retouchState.isActive
                  ? null
                  : () => setState(() => _portraitShowBefore = !_portraitShowBefore),
            ),
          ],
        ),
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton.icon(
            key: const ValueKey('retouch_skin_mask_open'),
            icon: const Icon(Icons.brush_outlined, size: 17),
            onPressed: canAdjust && !_editController.previewPending
                ? _toggleSkinMask
                : null,
            label: Text(strings.skinSelection),
          ),
        ),
        // 一键人像预设栏
        SizedBox(
          height: 30,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            itemCount: presets.length,
            separatorBuilder: (_, __) => const SizedBox(width: 6),
            itemBuilder: (_, idx) {
              final p = presets[idx];
              final selected = p.$1 == RetouchPortraitPreset.reset
                  ? !_retouchState.isPortraitActive
                  : _activePortraitPreset == p.$1;
              return ChoiceChip(
                visualDensity: VisualDensity.compact,
                materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                label: Text(p.$2, style: const TextStyle(fontSize: 11)),
                selected: selected,
                onSelected: !canAdjust && p.$1 != RetouchPortraitPreset.reset
                    ? null
                    : (_) {
                        _finishPortraitSlider();
                        final reset = p.$1 == RetouchPortraitPreset.reset;
                        _activePortraitPreset = reset ? null : p.$1;
                        var next = _retouchState.applyPortraitPreset(p.$1);
                        if (!reset && next.portraitIntensity <= 0.01) {
                          next = next.copyWith(portraitIntensity: 1);
                        }
                        _updateRetouchState(
                          next,
                          immediate: true,
                        );
                      },
              );
            },
          ),
        ),
        const SizedBox(height: 8),
        // 3 个精修分类标签（美肤匀净 / 五官精雕 / 骨相美型）
        Row(
          children: [
            for (final cat in <(PortraitRetouchCategory, String)>[
              (PortraitRetouchCategory.skin, l10n.retouchPortraitCatSkin),
              (PortraitRetouchCategory.feature, l10n.retouchPortraitCatFeature),
              (PortraitRetouchCategory.sculpt, l10n.retouchPortraitCatSculpt),
            ])
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 2),
                  child: InkWell(
                    onTap: () =>
                        _updateState(() => _portraitCategory = cat.$1),
                    borderRadius: BorderRadius.circular(ZRadius.sm),
                    child: Container(
                      padding: const EdgeInsets.symmetric(vertical: 5),
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: _portraitCategory == cat.$1
                            ? zc.accent
                            : zc.surfaceHigh,
                        borderRadius: BorderRadius.circular(ZRadius.sm),
                        border: Border.all(
                          color: _portraitCategory == cat.$1
                              ? zc.accent
                              : zc.outline,
                        ),
                      ),
                      child: Text(
                        cat.$2,
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: _portraitCategory == cat.$1
                              ? FontWeight.w700
                              : FontWeight.w500,
                          color: _portraitCategory == cat.$1
                              ? zc.onAccent
                              : zc.textPrimary,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: 6),
        if (_portraitCategory == PortraitRetouchCategory.skin) ...[
          portraitSlider(
            label: l10n.retouchSliderSkinSmooth,
            value: _retouchState.skinSmooth,
            enabled: canAdjust,
            change: (v) {
              _activePortraitPreset = null;
              _updateRetouchState(_retouchState.copyWith(skinSmooth: v));
            },
          ),
          portraitSlider(
            label: strings.blemishes,
            value: _retouchState.blemishFade,
            enabled: canAdjust,
            change: (value) {
              _activePortraitPreset = null;
              _updateRetouchState(_retouchState.copyWith(blemishFade: value));
            },
          ),
          portraitSlider(
            label: l10n.retouchSliderSkinWhiten,
            value: _retouchState.skinWhiten,
            enabled: canAdjust,
            change: (v) {
              _activePortraitPreset = null;
              _updateRetouchState(_retouchState.copyWith(skinWhiten: v));
            },
          ),
          portraitSlider(
            label: l10n.retouchSliderSkinRosy,
            value: _retouchState.skinRosy,
            enabled: canAdjust,
            change: (v) {
              _activePortraitPreset = null;
              _updateRetouchState(_retouchState.copyWith(skinRosy: v));
            },
          ),
          portraitSlider(
            label: l10n.retouchSliderShine,
            value: _retouchState.shineReduction,
            enabled: canAdjust,
            change: (v) {
              _activePortraitPreset = null;
              _updateRetouchState(_retouchState.copyWith(shineReduction: v));
            },
          ),
          portraitSlider(
            label: l10n.retouchSliderDenoise,
            value: _retouchState.denoise,
            enabled: canAdjust,
            change: (v) {
              _activePortraitPreset = null;
              _updateRetouchState(_retouchState.copyWith(denoise: v));
            },
          ),
        ] else if (_portraitCategory == PortraitRetouchCategory.feature) ...[
          portraitSlider(
            label: l10n.retouchSliderDarkCircle,
            value: _retouchState.darkCircle,
            enabled: canAdjust,
            change: (v) {
              _activePortraitPreset = null;
              _updateRetouchState(_retouchState.copyWith(darkCircle: v));
            },
          ),
          portraitSlider(
            label: l10n.retouchSliderNasolabial,
            value: _retouchState.nasolabial,
            enabled: canAdjust,
            change: (v) {
              _activePortraitPreset = null;
              _updateRetouchState(_retouchState.copyWith(nasolabial: v));
            },
          ),
          portraitSlider(
            label: l10n.retouchSliderEyeBrighten,
            value: _retouchState.eyeBrighten,
            enabled: canAdjust,
            change: (v) {
              _activePortraitPreset = null;
              _updateRetouchState(_retouchState.copyWith(eyeBrighten: v));
            },
          ),
          portraitSlider(
            label: l10n.retouchSliderTeethWhiten,
            value: _retouchState.teethWhiten,
            enabled: canAdjust,
            change: (v) {
              _activePortraitPreset = null;
              _updateRetouchState(_retouchState.copyWith(teethWhiten: v));
            },
          ),
          portraitSlider(
            label: l10n.retouchSliderLipEnhance,
            value: _retouchState.lipEnhance,
            enabled: canAdjust,
            change: (v) {
              _activePortraitPreset = null;
              _updateRetouchState(_retouchState.copyWith(lipEnhance: v));
            },
          ),
        ] else ...[
          portraitSlider(
            label: l10n.retouchSliderFaceSlim,
            value: _retouchState.faceSlim,
            enabled: canAdjust,
            change: (v) {
              _activePortraitPreset = null;
              _updateRetouchState(_retouchState.copyWith(faceSlim: v));
            },
          ),
          portraitSlider(
            label: l10n.retouchSliderChinShrink,
            value: _retouchState.chinShrink,
            enabled: canAdjust,
            change: (v) {
              _activePortraitPreset = null;
              _updateRetouchState(_retouchState.copyWith(chinShrink: v));
            },
          ),
          portraitSlider(
            label: l10n.retouchSliderEyeEnlarge,
            value: _retouchState.eyeEnlarge,
            enabled: canAdjust,
            change: (v) {
              _activePortraitPreset = null;
              _updateRetouchState(_retouchState.copyWith(eyeEnlarge: v));
            },
          ),
          portraitSlider(
            label: l10n.retouchSliderNoseSlim,
            value: _retouchState.noseSlim,
            enabled: canAdjust,
            change: (v) {
              _activePortraitPreset = null;
              _updateRetouchState(_retouchState.copyWith(noseSlim: v));
            },
          ),
        ],
      ],
    );
  }

  Widget _buildRetouchEraseSubPanel() {
    final zc = context.zc;
    final l10n = context.l10n;
    const lamaSpec = RetouchModelId.lamaFast;

    return ListenableBuilder(
      listenable: RetouchModelManager.instance,
      builder: (ctx, _) {
        final lamaReady = RetouchModelManager.instance.isReady(lamaSpec.id);
        return ListView(
          padding: const EdgeInsets.fromLTRB(14, 10, 14, 14),
          children: [
            // 引擎选择
            Row(
              children: [
                Expanded(
                  child: ChoiceChip(
                    label: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(l10n.retouchEraseEngineFast,
                          style: const TextStyle(fontSize: 11)),
                    ),
                    selected: _retouchEraseEngine == EraseEngine.fastTelea,
                    onSelected: (_) => _updateState(() {
                      _retouchEraseEngine = EraseEngine.fastTelea;
                      _pendingAiEraseOps = const [];
                    }),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: ChoiceChip(
                    label: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(l10n.retouchEraseEngineAi,
                          style: const TextStyle(fontSize: 11)),
                    ),
                    selected: _retouchEraseEngine == EraseEngine.aiLama,
                    onSelected: (_) => _updateState(
                      () => _retouchEraseEngine = EraseEngine.aiLama,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            // 选区方式：画笔涂抹 vs 套索圈选
            Row(
              children: [
                ChoiceChip(
                  visualDensity: VisualDensity.compact,
                  avatar: const Icon(Icons.brush, size: 14),
                  label: Text(l10n.retouchEraseModeBrush,
                      style: const TextStyle(fontSize: 11)),
                  selected: _eraseSelectionMode == EraseSelectionMode.brush,
                  onSelected: (_) => _updateState(
                    () => _eraseSelectionMode = EraseSelectionMode.brush,
                  ),
                ),
                const SizedBox(width: 8),
                ChoiceChip(
                  visualDensity: VisualDensity.compact,
                  avatar: const Icon(Icons.polyline_outlined, size: 14),
                  label: Text(l10n.retouchEraseModeLasso,
                      style: const TextStyle(fontSize: 11)),
                  selected: _eraseSelectionMode == EraseSelectionMode.lasso,
                  onSelected: (_) => _updateState(
                    () => _eraseSelectionMode = EraseSelectionMode.lasso,
                  ),
                ),
              ],
            ),
            if (_retouchEraseEngine == EraseEngine.aiLama && !lamaReady) ...[
              const SizedBox(height: 8),
              _buildModelInlineCard(lamaSpec),
            ],
            if (_retouchEraseEngine == EraseEngine.aiLama &&
                _pendingAiEraseOps.isNotEmpty) ...[
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: ZButton(
                      size: ZButtonSize.sm,
                      variant: ZButtonVariant.filled,
                      icon: Icons.auto_fix_high,
                      label: l10n.retouchEraseApplyAi(_pendingAiEraseOps.length),
                      onTap: _applyPendingAiErase,
                    ),
                  ),
                  const SizedBox(width: 8),
                  ZButton(
                    size: ZButtonSize.sm,
                    variant: ZButtonVariant.outlined,
                    label: l10n.retouchEraseUndoStroke,
                    onTap: () => _updateState(() {
                      if (_pendingAiEraseOps.isNotEmpty) {
                        _pendingAiEraseOps = _pendingAiEraseOps.sublist(
                            0, _pendingAiEraseOps.length - 1);
                      }
                    }),
                  ),
                ],
              ),
            ],
            if (_eraseSelectionMode == EraseSelectionMode.brush) ...[
              const SizedBox(height: 6),
              _retouchSlider(
                label: l10n.retouchEraseBrushSize,
                value: (_retouchEraseBrushNorm - 0.01) / 0.09,
                displayPercent: '${(_retouchEraseBrushNorm * 100).round()}%',
                onChanged: (v) => _updateState(
                  () =>
                      _retouchEraseBrushNorm = 0.01 + v.clamp(0.0, 1.0) * 0.09,
                ),
              ),
            ],
            const SizedBox(height: 6),
            Row(
              children: [
                Icon(Icons.touch_app_outlined, size: 14, color: zc.accent),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    l10n.retouchEraseCanvasHint,
                    style: TextStyle(fontSize: 10.5, color: zc.textSecondary),
                  ),
                ),
              ],
            ),
          ],
        );
      },
    );
  }

  Widget _buildRetouchLiquifySubPanel() {
    final zc = context.zc;
    final l10n = context.l10n;
    return ListView(
      padding: const EdgeInsets.fromLTRB(14, 10, 14, 14),
      children: [
        Wrap(
          spacing: 8,
          runSpacing: 6,
          children: [
            ChoiceChip(
              label: Text(l10n.retouchLiquifyPush,
                  style: const TextStyle(fontSize: 11.5)),
              selected: _retouchLiquifyMode == LiquifyToolMode.push,
              onSelected: (_) => _updateState(
                  () => _retouchLiquifyMode = LiquifyToolMode.push),
            ),
            ChoiceChip(
              label: Text(l10n.retouchLiquifyPinch,
                  style: const TextStyle(fontSize: 11.5)),
              selected: _retouchLiquifyMode == LiquifyToolMode.pinch,
              onSelected: (_) => _updateState(
                  () => _retouchLiquifyMode = LiquifyToolMode.pinch),
            ),
            ChoiceChip(
              label: Text(l10n.retouchLiquifyBloat,
                  style: const TextStyle(fontSize: 11.5)),
              selected: _retouchLiquifyMode == LiquifyToolMode.bloat,
              onSelected: (_) => _updateState(
                  () => _retouchLiquifyMode = LiquifyToolMode.bloat),
            ),
          ],
        ),
        const SizedBox(height: 8),
        _retouchSlider(
          label: l10n.retouchLiquifyRadius,
          value: (_retouchLiquifyRadiusNorm - 0.05) / 0.25,
          displayPercent: '${(_retouchLiquifyRadiusNorm * 100).round()}%',
          onChanged: (v) => _updateState(
            () => _retouchLiquifyRadiusNorm = 0.05 + v.clamp(0.0, 1.0) * 0.25,
          ),
        ),
        _retouchSlider(
          label: l10n.retouchLiquifyStrength,
          value: _retouchLiquifyStrength,
          onChanged: (v) => _updateState(() => _retouchLiquifyStrength = v),
        ),
        const SizedBox(height: 6),
        Row(
          children: [
            Icon(Icons.swipe_outlined, size: 14, color: zc.accent),
            const SizedBox(width: 6),
            Expanded(
              child: Text(
                l10n.retouchLiquifyCanvasHint,
                style: TextStyle(fontSize: 10.5, color: zc.textSecondary),
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildRetouchMatteSubPanel() {
    final zc = context.zc;
    final l10n = context.l10n;
    final hasMask = (_retouchState.matteMaskPath?.isNotEmpty ?? false);

    return ListenableBuilder(
      listenable: RetouchModelManager.instance,
      builder: (ctx, _) {
        final modnetReady =
            RetouchModelManager.instance.isReady(RetouchModelId.modnet.id);
        final birefReady =
            RetouchModelManager.instance.isReady(RetouchModelId.birefnetTiny.id);
        final modelReady =
            RetouchModelManager.instance.isReady(_retouchMatteModel.id);

        return ListView(
          padding: const EdgeInsets.fromLTRB(14, 10, 14, 14),
          children: [
            // Row 1: 2 等分模型选择卡片，绝不溢出裁切
            Row(
              children: [
                Expanded(
                  child: _buildMatteModelChip(
                    model: RetouchModelId.modnet,
                    title: l10n.retouchMatteModnetTitle,
                    subtitle: l10n.retouchMatteModnetSub,
                    ready: modnetReady,
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: _buildMatteModelChip(
                    model: RetouchModelId.birefnetTiny,
                    title: l10n.retouchMatteBirefTitle,
                    subtitle: l10n.retouchMatteBirefSub,
                    ready: birefReady,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            // Row 2: 就绪时显示全宽一键抠图按钮；未就绪时显示实时下载卡
            if (!modelReady)
              _buildModelInlineCard(_retouchMatteModel)
            else
              ZButton(
                isBlock: true,
                size: ZButtonSize.sm,
                variant: ZButtonVariant.filled,
                label: _retouchRunningMatte
                    ? l10n.retouchMatteRunning
                    : l10n.retouchMatteRunBtn,
                icon: Icons.person_search_outlined,
                onTap: _retouchRunningMatte ? null : _runRetouchMatting,
              ),
            if (modelReady && hasMask) ...[
              const SizedBox(height: 8),
              Row(
                children: [
                  Icon(Icons.check_circle_outline, size: 14, color: zc.accent),
                  const SizedBox(width: 6),
                  Text(
                    l10n.retouchMatteReady,
                    style: TextStyle(fontSize: 11, color: zc.accent),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              _retouchSlider(
                label: l10n.retouchMatteBokeh,
                value: _retouchState.bokehStrength,
                onChanged: (v) =>
                    _updateRetouchState(_retouchState.copyWith(bokehStrength: v)),
              ),
              _retouchSlider(
                label: l10n.retouchMatteSubjectExp,
                value: (_retouchState.subjectExposure + 1.0) / 2.0,
                displayPercent:
                    '${(_retouchState.subjectExposure * 100).round()}%',
                onChanged: (v) => _updateRetouchState(
                  _retouchState.copyWith(subjectExposure: v * 2.0 - 1.0),
                ),
              ),
              _retouchSlider(
                label: l10n.retouchMatteBgExp,
                value: (_retouchState.bgExposure + 1.0) / 2.0,
                displayPercent: '${(_retouchState.bgExposure * 100).round()}%',
                onChanged: (v) => _updateRetouchState(
                  _retouchState.copyWith(bgExposure: v * 2.0 - 1.0),
                ),
              ),
              const SizedBox(height: 4),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  for (final mode in <(MatteBgMode, String)>[
                    (MatteBgMode.bokeh, l10n.retouchMatteBgBokeh),
                    (MatteBgMode.solidWhite, l10n.retouchMatteBgWhite),
                    (MatteBgMode.solidGray, l10n.retouchMatteBgGray),
                    (MatteBgMode.solidBlue, l10n.retouchMatteBgBlue),
                    (MatteBgMode.transparent, l10n.retouchMatteBgTransparent),
                  ])
                    ChoiceChip(
                      label:
                          Text(mode.$2, style: const TextStyle(fontSize: 11)),
                      selected: _retouchState.bgMode == mode.$1,
                      onSelected: (_) => _updateRetouchState(
                        _retouchState.copyWith(bgMode: mode.$1),
                      ),
                    ),
                ],
              ),
            ],
          ],
        );
      },
    );
  }

  Widget _buildMatteModelChip({
    required RetouchModelId model,
    required String title,
    required String subtitle,
    required bool ready,
  }) {
    final zc = context.zc;
    final selected = _retouchMatteModel == model;
    return InkWell(
      onTap: () => _updateState(() => _retouchMatteModel = model),
      borderRadius: BorderRadius.circular(ZRadius.md),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
        decoration: BoxDecoration(
          color: selected ? zc.accentContainer.withAlpha(110) : zc.surfaceHigh,
          borderRadius: BorderRadius.circular(ZRadius.md),
          border: Border.all(
            color: selected ? zc.accent : zc.outline,
            width: selected ? 1.2 : 0.8,
          ),
        ),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                      color: selected ? zc.accent : zc.textPrimary,
                    ),
                  ),
                  Text(
                    subtitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 10, color: zc.textSecondary),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 4),
            Icon(
              ready ? Icons.check_circle : Icons.cloud_download_outlined,
              size: 15,
              color: ready ? zc.accent : zc.textTertiary,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildModelInlineCard(RetouchModelId model) {
    final zc = context.zc;
    final l10n = context.l10n;
    final mgr = RetouchModelManager.instance;
    final ev = mgr.downloadFor(model.id);
    final downloading = ev?.isActive ?? false;
    final connecting = ev?.status == 'connecting';
    final pct = ((ev?.progress ?? 0) * 100).round().clamp(0, 100);
    final speed = ev?.speedLabel ?? '';

    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: zc.surfaceHigh,
        borderRadius: BorderRadius.circular(ZRadius.sm),
        border: Border.all(color: zc.outline),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  '${model.displayName} · ${l10n.retouchModelNotDownloaded(model.approxSizeMb, model.license)}',
                  style: TextStyle(fontSize: 11, color: zc.textSecondary),
                ),
              ),
              if (!downloading)
                ZButton(
                  size: ZButtonSize.sm,
                  variant: ZButtonVariant.tonal,
                  label: l10n.retouchModelDownloadBtn,
                  onTap: () => mgr.startDownload(model.id),
                )
              else
                ZButton(
                  size: ZButtonSize.sm,
                  variant: ZButtonVariant.outlined,
                  label: l10n.commonCancel,
                  onTap: () => mgr.cancelDownload(model.id),
                ),
            ],
          ),
          if (downloading) ...[
            const SizedBox(height: 6),
            LinearProgressIndicator(
              value: (!connecting && ev!.progress > 0) ? ev.progress : null,
            ),
            const SizedBox(height: 4),
            Text(
              connecting
                  ? l10n.retouchModelConnecting
                  : '${l10n.retouchModelDownloading(pct)}${speed.isNotEmpty ? ' · $speed' : ''}',
              style: TextStyle(fontSize: 10.5, color: zc.textTertiary),
            ),
          ],
        ],
      ),
    );
  }

  Widget _retouchSlider({
    required String label,
    required double value,
    required ValueChanged<double> onChanged,
    bool enabled = true,
    String? displayPercent,
    ValueChanged<double>? onChangeStart,
    ValueChanged<double>? onChangeEnd,
  }) {
    final zc = context.zc;
    final v = value.clamp(0.0, 1.0);
    return Opacity(
      opacity: enabled ? 1.0 : 0.45,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 1),
        child: Row(
          children: [
            SizedBox(
              width: 82,
              child: Tooltip(
                message: label,
                child: Text(
                  label,
                  style: TextStyle(fontSize: 11.5, color: zc.textPrimary),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ),
            Expanded(
              child: SliderTheme(
                data: SliderTheme.of(context).copyWith(
                  trackHeight: 2.5,
                  thumbShape:
                      const RoundSliderThumbShape(enabledThumbRadius: 7),
                  overlayShape:
                      const RoundSliderOverlayShape(overlayRadius: 13),
                ),
                child: Slider(
                  value: v,
                  onChanged: enabled ? onChanged : null,
                  onChangeStart: enabled ? onChangeStart : null,
                  onChangeEnd: enabled ? onChangeEnd : null,
                ),
              ),
            ),
            SizedBox(
              width: 38,
              child: Text(
                displayPercent ?? '${(v * 100).round()}%',
                textAlign: TextAlign.right,
                style: TextStyle(
                  fontSize: 11,
                  color: zc.textSecondary,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _openRetouchModelManagerSheet() async {
    await RetouchModelManager.instance.ensureInitialized();
    if (!mounted) return;
    final zc = context.zc;
    final l10n = context.l10n;
    await showZSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (ctx) => ListenableBuilder(
        listenable: RetouchModelManager.instance,
        builder: (ctx, _) => SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 14, 20, 20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Center(
                  child: Container(
                    width: 36,
                    height: 4,
                    margin: const EdgeInsets.only(bottom: 12),
                    decoration: BoxDecoration(
                      color: zc.outline,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
                Text(
                  l10n.retouchModelManagerTitle,
                  style: ctx.zt.titleMedium
                      .copyWith(fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 4),
                Text(
                  l10n.retouchModelManagerSubtitle,
                  style: ctx.zt.caption.copyWith(color: zc.textSecondary),
                ),
                const SizedBox(height: 12),
                for (final m in RetouchModelId.values) ...[
                  _buildManagerModelTile(ctx, m),
                  const SizedBox(height: 8),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildManagerModelTile(BuildContext ctx, RetouchModelId model) {
    final zc = ctx.zc;
    final l10n = ctx.l10n;
    final mgr = RetouchModelManager.instance;
    final ready = mgr.isReady(model.id);
    final ev = mgr.downloadFor(model.id);
    final downloading = ev?.isActive ?? false;
    final connecting = ev?.status == 'connecting';
    final pct = ((ev?.progress ?? 0) * 100).round().clamp(0, 100);
    final speed = ev?.speedLabel ?? '';

    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: zc.surfaceHigh,
        borderRadius: BorderRadius.circular(ZRadius.md),
        border: Border.all(color: ready ? zc.accent : zc.outline),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      model.displayName,
                      style: TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 13,
                        color: zc.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '${model.approxSizeMb} MB · ${model.license}',
                      style: TextStyle(fontSize: 11, color: zc.textSecondary),
                    ),
                  ],
                ),
              ),
              if (ready)
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: zc.accentContainer,
                    borderRadius: BorderRadius.circular(ZRadius.pill),
                  ),
                  child: Text(
                    l10n.retouchModelDownloadedBadge,
                    style: TextStyle(
                      fontSize: 10.5,
                      fontWeight: FontWeight.w700,
                      color: zc.accent,
                    ),
                  ),
                ),
            ],
          ),
          if (downloading) ...[
            const SizedBox(height: 8),
            LinearProgressIndicator(
              value: (!connecting && ev!.progress > 0) ? ev.progress : null,
            ),
            const SizedBox(height: 4),
            Text(
              connecting
                  ? l10n.retouchModelConnecting
                  : '${l10n.retouchModelDownloading(pct)}${speed.isNotEmpty ? ' · $speed' : ''}',
              style: TextStyle(fontSize: 10.5, color: zc.textSecondary),
            ),
          ],
          const SizedBox(height: 8),
          Row(
            children: [
              if (!ready && !downloading)
                ZButton(
                  size: ZButtonSize.sm,
                  variant: ZButtonVariant.filled,
                  label: l10n.retouchModelDownloadBtn,
                  onTap: () => mgr.startDownload(model.id),
                ),
              if (downloading)
                ZButton(
                  size: ZButtonSize.sm,
                  variant: ZButtonVariant.outlined,
                  label: l10n.commonCancel,
                  onTap: () => mgr.cancelDownload(model.id),
                ),
              const SizedBox(width: 8),
              if (!downloading)
                ZButton(
                  size: ZButtonSize.sm,
                  variant: ZButtonVariant.tonal,
                  label: l10n.retouchModelImportBtn,
                  onTap: () => _importRetouchModel(model.id),
                ),
              const Spacer(),
              if (ready)
                TextButton(
                  onPressed: () => mgr.deleteModel(model.id),
                  child: Text(
                    l10n.retouchModelDeleteBtn,
                    style: TextStyle(fontSize: 11.5, color: zc.danger),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

/// 预览画布手绘消除（画笔/套索/待确认AI掩膜）与液化叠加层 painter。
class _RetouchStrokeOverlayPainter extends CustomPainter {
  final Rect imageRect;
  final List<Offset> activeEraseStroke;
  final Color? activeStrokeColor;
  final bool activeIsLasso;
  final double eraseRadiusNorm;
  final List<EraseStrokeOp> pendingAiEraseOps;
  final Offset? liquifyStart;
  final Offset? liquifyCurrent;
  final double liquifyRadiusNorm;

  const _RetouchStrokeOverlayPainter({
    required this.imageRect,
    required this.activeEraseStroke,
    this.activeStrokeColor,
    required this.activeIsLasso,
    required this.eraseRadiusNorm,
    required this.pendingAiEraseOps,
    required this.liquifyStart,
    required this.liquifyCurrent,
    required this.liquifyRadiusNorm,
  });

  void _paintStrokeOp(
    Canvas canvas,
    List<Offset> pts,
    double radiusNorm,
    bool isLasso,
    Color color,
  ) {
    if (pts.isEmpty) return;
    final minDim = math.min(imageRect.width, imageRect.height);
    if (isLasso && pts.length >= 3) {
      final path = Path()
        ..moveTo(imageRect.left + pts.first.dx * imageRect.width,
            imageRect.top + pts.first.dy * imageRect.height);
      for (var i = 1; i < pts.length; i++) {
        path.lineTo(imageRect.left + pts[i].dx * imageRect.width,
            imageRect.top + pts[i].dy * imageRect.height);
      }
      path.close();
      canvas.drawPath(
        path,
        Paint()
          ..color = color.withAlpha(110)
          ..style = PaintingStyle.fill,
      );
      canvas.drawPath(
        path,
        Paint()
          ..color = color.withAlpha(220)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.6,
      );
      return;
    }

    final strokePaint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..strokeWidth = math.max(5.0, radiusNorm * minDim * 2.0);
    final path = Path();
    final p0 = Offset(imageRect.left + pts.first.dx * imageRect.width,
        imageRect.top + pts.first.dy * imageRect.height);
    path.moveTo(p0.dx, p0.dy);
    for (var i = 1; i < pts.length; i++) {
      path.lineTo(imageRect.left + pts[i].dx * imageRect.width,
          imageRect.top + pts[i].dy * imageRect.height);
    }
    if (pts.length == 1) {
      canvas.drawCircle(
          p0, strokePaint.strokeWidth * 0.5, Paint()..color = color);
    } else {
      canvas.drawPath(path, strokePaint);
    }
  }

  @override
  void paint(Canvas canvas, Size size) {
    for (final op in pendingAiEraseOps) {
      _paintStrokeOp(
        canvas,
        op.toOffsets(),
        op.brushRadiusNorm,
        op.isLasso,
        ZRetouchSwatch.maskPending,
      );
    }
    _paintStrokeOp(
      canvas,
      activeEraseStroke,
      eraseRadiusNorm,
      activeIsLasso,
      activeStrokeColor ?? ZRetouchSwatch.maskActive,
    );

    if (liquifyStart != null && liquifyCurrent != null) {
      final minDim = math.min(imageRect.width, imageRect.height);
      final s = Offset(
        imageRect.left + liquifyStart!.dx * imageRect.width,
        imageRect.top + liquifyStart!.dy * imageRect.height,
      );
      final c = Offset(
        imageRect.left + liquifyCurrent!.dx * imageRect.width,
        imageRect.top + liquifyCurrent!.dy * imageRect.height,
      );
      final r = math.max(10.0, liquifyRadiusNorm * minDim);
      canvas.drawCircle(
        c,
        r,
        Paint()
          ..color = ZRetouchSwatch.liquifyRing
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.5,
      );
      canvas.drawLine(
        s,
        c,
        Paint()
          ..color = ZRetouchSwatch.liquifyVector
          ..strokeWidth = 2.0
          ..strokeCap = StrokeCap.round,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _RetouchStrokeOverlayPainter old) =>
      old.imageRect != imageRect ||
      old.activeEraseStroke != activeEraseStroke ||
      old.activeStrokeColor != activeStrokeColor ||
      old.activeIsLasso != activeIsLasso ||
      old.eraseRadiusNorm != eraseRadiusNorm ||
      old.pendingAiEraseOps != pendingAiEraseOps ||
      old.liquifyStart != liquifyStart ||
      old.liquifyCurrent != liquifyCurrent ||
      old.liquifyRadiusNorm != liquifyRadiusNorm;
}

/// 精修涂抹 / 液化时的右上角或左上角 2.5x 实时放大镜浮窗。
class _RetouchMagnifierPainter extends CustomPainter {
  final ui.Image image;
  final Offset pointerNorm;
  final bool showBrushRing;
  final double brushRadiusNorm;

  const _RetouchMagnifierPainter({
    required this.image,
    required this.pointerNorm,
    required this.showBrushRing,
    required this.brushRadiusNorm,
  });

  @override
  void paint(Canvas canvas, Size size) {
    const double loupeSize = 104.0;
    const double pad = 12.0;
    final placeTopRight = pointerNorm.dx < 0.38 && pointerNorm.dy < 0.38;
    final cx = placeTopRight ? size.width - pad - loupeSize / 2 : pad + loupeSize / 2;
    const cy = pad + loupeSize / 2;
    final center = Offset(cx, cy);
    final rect = Rect.fromCenter(center: center, width: loupeSize, height: loupeSize);

    // Shadow
    canvas.drawCircle(
      center.translate(0, 2),
      loupeSize / 2,
      Paint()
        ..color = ZRetouchSwatch.loupeShadow
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 6),
    );

    canvas.save();
    canvas.clipPath(Path()..addOval(rect));
    canvas.drawRect(rect, Paint()..color = ZRetouchSwatch.loupeBg);

    final iw = image.width.toDouble();
    final ih = image.height.toDouble();
    final minSrc = math.min(iw, ih);
    final halfSrc = (minSrc * 0.14).clamp(24.0, minSrc * 0.45);
    final px = pointerNorm.dx * iw;
    final py = pointerNorm.dy * ih;
    final srcRect = Rect.fromCenter(
      center: Offset(px, py),
      width: halfSrc * 2,
      height: halfSrc * 2,
    );
    canvas.drawImageRect(image, srcRect, rect, Paint()..filterQuality = FilterQuality.medium);

    if (showBrushRing) {
      final ringR = (brushRadiusNorm * minSrc / (halfSrc * 2)) * loupeSize;
      canvas.drawCircle(
        center,
        ringR.clamp(4.0, loupeSize * 0.45),
        Paint()
          ..color = ZRetouchSwatch.brushRing
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.6,
      );
    }
    // Crosshair dot
    canvas.drawCircle(center, 2.2, Paint()..color = ZRetouchSwatch.loupeCrosshair);
    canvas.restore();

    canvas.drawCircle(
      center,
      loupeSize / 2,
      Paint()
        ..color = ZRetouchSwatch.loupeRim
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.0,
    );
  }

  @override
  bool shouldRepaint(covariant _RetouchMagnifierPainter old) =>
      old.image != image ||
      old.pointerNorm != pointerNorm ||
      old.showBrushRing != showBrushRing ||
      old.brushRadiusNorm != brushRadiusNorm;
}
