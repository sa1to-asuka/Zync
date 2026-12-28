part of '../watermark_screen.dart';

extension _WatermarkScreenSpektrafilmPanel on WatermarkScreenState {
  Widget _buildSpektrafilmPanel() {
    _ensureSpektraCatalog();
    final zc = context.zc;
    final l = context.l10n;
    final isRaw = _rawSourcePath?.isNotEmpty ?? false;
    final stockHeight =
        114 + (MediaQuery.textScalerOf(context).scale(13) - 13) * 4;

    return Container(
      color: zc.bg,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(
                ZSpace.lg,
                ZSpace.md,
                ZSpace.lg,
                ZSpace.md,
              ),
              children: [
                if (_isFilmActive)
                  _buildActiveFilmHeader(l)
                else if (!isRaw)
                  _buildRawTip(l),
                _buildFilmSectionTitle(l.spektraStockSection, ZIcons.film),
                const SizedBox(height: ZSpace.xs),
                if (_spektraCatalogUnavailable)
                  _buildCatalogUnavailable(l)
                else if (_spektraStocks.isEmpty)
                  const SizedBox(
                    height: 114,
                    child: Center(child: CircularProgressIndicator()),
                  )
                else
                  SizedBox(height: stockHeight, child: _buildStockStrip()),
                const SizedBox(height: ZSpace.md),
                _buildFilmSectionTitle(
                  l.spektraPaperSection,
                  Icons.print_outlined,
                ),
                const SizedBox(height: ZSpace.xs),
                _buildPaperChips(),
                const SizedBox(height: ZSpace.md),
                ..._buildFilmParamSliders(l),
                const SizedBox(height: ZSpace.md),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildRawTip(AppLocalizations l) {
    final zc = context.zc;
    return Container(
      margin: const EdgeInsets.only(bottom: ZSpace.sm),
      padding: const EdgeInsets.symmetric(
        horizontal: ZSpace.md,
        vertical: ZSpace.sm,
      ),
      decoration: BoxDecoration(
        color: zc.surfaceHigh,
        borderRadius: ZRadius.brSm,
        border: Border.all(color: zc.outline),
      ),
      child: Row(
        children: [
          Icon(Icons.info_outline, size: 15, color: zc.info),
          const SizedBox(width: ZSpace.sm),
          Expanded(
            child: Text(
              l.spektraRawTip,
              style: TextStyle(color: zc.textSecondary, fontSize: 11),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCatalogUnavailable(AppLocalizations l) {
    final zc = context.zc;
    return Container(
      height: 114,
      alignment: Alignment.center,
      padding: const EdgeInsets.all(ZSpace.md),
      decoration: BoxDecoration(
        color: zc.surfaceHigh,
        borderRadius: ZRadius.brSm,
        border: Border.all(color: zc.outline),
      ),
      child: Text(
        l.spektraCatalogUnavailable,
        textAlign: TextAlign.center,
        style: TextStyle(color: zc.textTertiary, fontSize: 11),
      ),
    );
  }

  Widget _buildActiveFilmHeader(AppLocalizations l) {
    final zc = context.zc;
    final stockMatches = _spektraStocks.where(
      (item) => item.id == _spektrafilm.stockId,
    );
    final stockName = stockMatches.isEmpty ? '' : stockMatches.first.name;
    final paperMatches = _spektraPapers
        .where((paper) => paper.id == _spektrafilm.paperId)
        .toList();
    final paperName = _spektrafilm.directScan
        ? l.spektraDirectScan
        : (paperMatches.isEmpty ? null : paperMatches.first.name);
    final processing = _filmPreview?.isProcessing ?? false;
    return Container(
      margin: const EdgeInsets.only(bottom: ZSpace.sm),
      padding: const EdgeInsets.symmetric(
        horizontal: ZSpace.md,
        vertical: ZSpace.sm,
      ),
      decoration: BoxDecoration(
        color: zc.accentContainer,
        borderRadius: ZRadius.brSm,
      ),
      child: Row(
        children: [
          if (processing)
            SizedBox(
              width: 14,
              height: 14,
              child: CircularProgressIndicator(
                strokeWidth: 1.6,
                color: zc.accent,
              ),
            )
          else
            Icon(Icons.check_circle, size: 15, color: zc.accent),
          const SizedBox(width: ZSpace.sm),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  paperName == null || paperName.isEmpty
                      ? stockName
                      : '$stockName · $paperName',
                  style: TextStyle(
                    color: zc.accent,
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                Text(
                  l.spektraActiveHint,
                  style: TextStyle(color: zc.textTertiary, fontSize: 10),
                ),
              ],
            ),
          ),
          TextButton(
            onPressed: () => _disableSpektrafilm(),
            child: Text(l.spektraDisable),
          ),
        ],
      ),
    );
  }

  Widget _buildFilmSectionTitle(String title, IconData icon) {
    final zc = context.zc;
    return Row(
      children: [
        Icon(icon, size: 15, color: zc.textSecondary),
        const SizedBox(width: ZSpace.sm),
        Text(
          title,
          style: TextStyle(
            color: zc.textPrimary,
            fontSize: 12.5,
            fontWeight: FontWeight.w600,
          ),
        ),
      ],
    );
  }

  Widget _buildStockStrip() {
    return ListView.separated(
      scrollDirection: Axis.horizontal,
      itemCount: _spektraStocks.length,
      separatorBuilder: (_, __) => const SizedBox(width: ZSpace.sm),
      itemBuilder: (context, index) => _buildStockCard(_spektraStocks[index]),
    );
  }

  Widget _buildStockCard(SpektraStockInfo stock) {
    final zc = context.zc;
    final zt = context.zt;
    final selected = _spektrafilm.stockId == stock.id;
    final stockColor = switch (stock.vendor) {
      'Kodak' => ZFilmSwatch.kodak,
      'Fujifilm' => ZFilmSwatch.fujifilm,
      'CineStill' => ZFilmSwatch.cineStill,
      'Ilford' => ZFilmSwatch.ilford,
      _ => zc.textTertiary,
    };

    return SizedBox(
      width: 138,
      child: Semantics(
        selected: selected,
        child: Material(
          color: selected ? zc.accentContainer : zc.surface,
          shape: RoundedRectangleBorder(
            borderRadius: ZRadius.brMd,
            side: BorderSide(
              color: selected ? zc.accent : zc.outlineVariant,
              width: selected ? ZStroke.emphasis : ZStroke.hairline,
            ),
          ),
          child: InkWell(
            onTap: () => _activateFilmStock(stock.id),
            borderRadius: ZRadius.brMd,
            child: Padding(
              padding: const EdgeInsets.all(ZSpace.md),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Container(
                        width: 28,
                        height: 24,
                        decoration: BoxDecoration(
                          color: stockColor.withAlpha(zc.isDark ? 60 : 42),
                          borderRadius: ZRadius.brXs,
                        ),
                        child: Icon(
                          ZIcons.film,
                          size: 14,
                          color: zc.textPrimary,
                        ),
                      ),
                      const Spacer(),
                      if (selected)
                        Icon(ZIcons.checkCircle, size: 15, color: zc.accent),
                    ],
                  ),
                  const Spacer(),
                  Text(
                    stock.name,
                    style: zt.label,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: ZSpace.xs),
                  Text(
                    'ISO ${stock.iso}',
                    style: zt.numericSmall,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildPaperChips() {
    final zc = context.zc;
    final l = context.l10n;
    final papers = <SpektraPaperInfo>[
      const SpektraPaperInfo(id: kSpektraDirectScanPaperId, name: ''),
      ..._spektraPapers,
    ];
    return Wrap(
      spacing: ZSpace.sm,
      runSpacing: ZSpace.xs,
      children: [
        for (final paper in papers)
          Builder(
            builder: (context) {
              final selected =
                  _isFilmActive && _spektrafilm.paperId == paper.id;
              final isDirect = paper.id == kSpektraDirectScanPaperId;
              return ChoiceChip(
                label: Text(isDirect ? l.spektraDirectScan : paper.name),
                selected: selected,
                onSelected: (value) {
                  if (!value) return;
                  _setSpektrafilm(_spektrafilm.copyWith(paperId: paper.id));
                },
                selectedColor: zc.accentContainer,
                backgroundColor: zc.surface,
                labelStyle: TextStyle(
                  color: selected ? zc.accent : zc.textSecondary,
                  fontSize: 11,
                ),
                side: BorderSide(
                  color: selected ? zc.accent : zc.outline,
                  width: ZStroke.hairline,
                ),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16),
                ),
                showCheckmark: false,
              );
            },
          ),
      ],
    );
  }

  List<Widget> _buildFilmParamSliders(AppLocalizations l) {
    final s = _spektrafilm;
    String pct(double v) => '${(v * 100).round()}%';
    String ev(double v) => '${v >= 0 ? '+' : ''}${v.toStringAsFixed(1)}EV';
    const stops = [0.0, 0.125, 0.25, 0.5, 1.0, 2.0];
    Widget diffusion(
      String label,
      double strength,
      ValueChanged<double> change,
    ) {
      final names = [l.spektraOff, '⅛', '¼', '½', '1', '2'];
      final nearest = stops.reduce(
        (a, b) => (a - strength).abs() <= (b - strength).abs() ? a : b,
      );
      final index = stops.indexOf(nearest);
      return ZSlider(
        label: label,
        value: index.toDouble(),
        min: 0,
        max: 5,
        divisions: 5,
        defaultValue: 0,
        valueText: names[index],
        icon: Icons.blur_on,
        onChanged: (v) => change(stops[v.round()]),
      );
    }

    return [
      ZSlider(
        label: l.spektraIntensity,
        value: s.intensity,
        min: 0,
        max: 1,
        defaultValue: 1,
        divisions: 20,
        valueText: pct(s.intensity),
        icon: Icons.opacity,
        onChanged: (v) => _setSpektrafilm(s.copyWith(intensity: v)),
      ),
      ZSlider(
        label: l.spektraHalation,
        value: s.halation,
        min: 0,
        max: 1,
        defaultValue: 1,
        divisions: 20,
        valueText: pct(s.halation),
        icon: Icons.flare,
        onChanged: (v) => _setSpektrafilm(s.copyWith(halation: v)),
      ),
      ZSlider(
        label: l.spektraHalationRadius,
        value: s.halationRadius,
        min: 0.5,
        max: 3,
        defaultValue: 1,
        divisions: 25,
        valueText: s.halationRadius.toStringAsFixed(1),
        icon: Icons.blur_circular_outlined,
        onChanged: (v) => _setSpektrafilm(s.copyWith(halationRadius: v)),
      ),
      ZSlider(
        label: l.spektraGrain,
        value: s.grain,
        min: 0,
        max: 1,
        defaultValue: 1,
        divisions: 20,
        valueText: pct(s.grain),
        icon: Icons.grain,
        onChanged: (v) => _setSpektrafilm(s.copyWith(grain: v)),
      ),
      ZSlider(
        label: l.spektraGrainSize,
        value: s.grainRoughness,
        min: 0,
        max: 1,
        defaultValue: 0.45,
        divisions: 20,
        valueText: pct(s.grainRoughness),
        icon: Icons.blur_on,
        onChanged: (v) => _setSpektrafilm(s.copyWith(grainRoughness: v)),
      ),
      _buildFilmSectionTitle(l.spektraOptics, Icons.lens_blur),
      Wrap(
        spacing: ZSpace.sm,
        children: [
          for (final family in FilmDiffusion.values)
            ChoiceChip(
              label: Text(family.label),
              selected: family == s.diffusionFamily,
              showCheckmark: false,
              onSelected: (_) =>
                  _setSpektrafilm(s.copyWith(diffusionFamily: family)),
            ),
        ],
      ),
      diffusion(
        l.spektraCameraDiffusion,
        s.cameraDiffusion,
        (v) => _setSpektrafilm(s.copyWith(cameraDiffusion: v)),
      ),
      if (!s.directScan) ...[
        diffusion(
          l.spektraPrintDiffusion,
          s.enlargerDiffusion,
          (v) => _setSpektrafilm(s.copyWith(enlargerDiffusion: v)),
        ),
        ZSlider(
          label: l.spektraPrintEv,
          value: s.printExposureEv,
          min: -2,
          max: 2,
          divisions: 40,
          defaultValue: 0,
          valueText: ev(s.printExposureEv),
          icon: Icons.exposure,
          onChanged: (v) => _setSpektrafilm(s.copyWith(printExposureEv: v)),
        ),
        ZSlider(
          label: l.spektraGlare,
          value: s.glarePercent,
          min: 0,
          max: 1,
          divisions: 100,
          defaultValue: 0.03,
          valueText: '${s.glarePercent.toStringAsFixed(2)}%',
          icon: Icons.wb_sunny_outlined,
          onChanged: (v) => _setSpektrafilm(s.copyWith(glarePercent: v)),
        ),
        ZSlider(
          label: l.spektraEnlargerWarmth,
          value: s.enlargerWarmth,
          min: -100,
          max: 100,
          defaultValue: 0,
          divisions: 40,
          valueText: '${s.enlargerWarmth.round()}',
          icon: Icons.wb_incandescent_outlined,
          trackGradient: ZSwatch.wbTemperatureGradient,
          onChanged: (v) => _setSpektrafilm(s.copyWith(enlargerWarmth: v)),
        ),
        ZSlider(
          label: l.spektraEnlargerTint,
          value: s.enlargerTint,
          min: -100,
          max: 100,
          defaultValue: 0,
          divisions: 40,
          valueText: '${s.enlargerTint.round()}',
          icon: Icons.colorize_outlined,
          trackGradient: ZSwatch.wbTintGradient,
          onChanged: (v) => _setSpektrafilm(s.copyWith(enlargerTint: v)),
        ),
      ],
      ZSlider(
        label: l.spektraSharpness,
        value: s.unsharpAmount,
        min: 0,
        max: 2,
        divisions: 40,
        defaultValue: 0.7,
        valueText: pct(s.unsharpAmount),
        icon: Icons.details,
        onChanged: (v) => _setSpektrafilm(s.copyWith(unsharpAmount: v)),
      ),
      ZSlider(
        label: l.spektraExposure,
        value: s.filmExposure,
        min: -2,
        max: 2,
        defaultValue: 0,
        divisions: 40,
        valueText: ev(s.filmExposure),
        icon: Icons.exposure_outlined,
        onChanged: (v) => _setSpektrafilm(s.copyWith(filmExposure: v)),
      ),
    ];
  }
}
