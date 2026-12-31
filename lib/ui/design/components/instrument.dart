import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../brand.dart';
import '../palette.dart';
import '../tokens.dart';

/// Camera identity panel. Only the instrument surface is tinted, never a preview.
class ZInstrument extends StatelessWidget {
  const ZInstrument({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(18),
  });
  final Widget child;
  final EdgeInsetsGeometry padding;
  @override
  Widget build(BuildContext context) {
    final p = context.zc;
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(28),
        color: p.surface,
        border: Border.all(color: p.outlineVariant),
        boxShadow: p.cardShadow,
      ),
      child: Padding(padding: padding, child: child),
    );
  }
}

class ZLensDial extends StatelessWidget {
  const ZLensDial({super.key, this.size = 76});
  final double size;
  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: CustomPaint(
      size: Size.square(size),
      painter: _DialPainter(context.zc),
    ),
  );
}

class _DialPainter extends CustomPainter {
  const _DialPainter(this.palette);
  final ZyncPalette palette;
  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 100);
    canvas.translate(50, 50);
    final ink = Paint()..strokeCap = StrokeCap.round;
    canvas.drawCircle(Offset.zero, 40, ink..color = palette.surfaceHigh);
    canvas.drawCircle(Offset.zero, 36, ink..color = ZBrand.tile);
    for (var tick = 0; tick < 60; tick++) {
      final major = tick % 5 == 0;
      ink
        ..color = major ? palette.accent : palette.textSecondary.withAlpha(108)
        ..strokeWidth = major ? 1.8 : .85;
      canvas.drawLine(Offset(0, major ? -43 : -46), const Offset(0, -49), ink);
      canvas.rotate(math.pi / 30);
    }
    canvas.scale(.17);
    canvas.translate(-256, -256);
    ZBrand.drawArcs(canvas);
    canvas.drawCircle(ZBrand.center, 15, Paint()..color = ZBrand.focus);
  }

  @override
  bool shouldRepaint(_DialPainter old) => old.palette != palette;
}

/// Same sliding lens and touch targets for fixed and scrollable workspaces.
class ZWorkspaceTabs extends StatelessWidget {
  const ZWorkspaceTabs({
    super.key,
    required this.controller,
    required this.tabs,
    this.scrollable = false,
    this.labelPadding = const EdgeInsets.symmetric(horizontal: 14),
  });
  final TabController controller;
  final List<Widget> tabs;
  final bool scrollable;
  final EdgeInsetsGeometry labelPadding;
  @override
  Widget build(BuildContext context) {
    final p = context.zc;
    return Container(
      margin: const EdgeInsets.fromLTRB(
        ZSpace.md,
        ZSpace.sm,
        ZSpace.md,
        ZSpace.sm,
      ),
      decoration: BoxDecoration(
        color: p.surfaceHigh,
        borderRadius: ZRadius.brPill,
        border: Border.all(color: p.outlineVariant, width: ZStroke.hairline),
      ),
      child: ClipRRect(
        borderRadius: ZRadius.brPill,
        child: TabBar(
          controller: controller,
          isScrollable: scrollable,
          tabAlignment: scrollable ? TabAlignment.start : TabAlignment.fill,
          dividerHeight: 0,
          indicatorSize: TabBarIndicatorSize.tab,
          indicatorPadding: const EdgeInsets.all(3),
          indicator: BoxDecoration(
            borderRadius: ZRadius.brPill,
            color: p.accentContainer,
          ),
          labelPadding: labelPadding,
          labelColor: p.accent,
          unselectedLabelColor: p.textSecondary,
          labelStyle: context.zt.label.copyWith(fontWeight: FontWeight.w700),
          tabs: tabs,
        ),
      ),
    );
  }
}
