import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

/// The launcher renderer and the animated reveal share the 512 × 512 master.
abstract final class ZBrand {
  static const tile = Color(0xFF111318);
  static const launch = Color(0xFF090C10);
  static const focus = Color(0xFFF5F1E8);
  static const word = Color(0xFFE6F1ED);
  static const spectrum = [
    Color(0xFFC4F9E5),
    Color(0xFF72DCD1),
    Color(0xFF78B9E8),
    Color(0xFFA18BEF),
  ];
  static const stops = [0.0, .42, .72, 1.0];
  static const center = Offset(256, 256);
  static final _arc =
      (Path()
            ..moveTo(256, 120)
            ..arcToPoint(
              const Offset(386, 240),
              radius: const Radius.circular(136),
            ))
          .computeMetrics()
          .first;
  static final _ink = ui.Gradient.linear(
    const Offset(126, 116),
    const Offset(398, 402),
    spectrum,
    stops,
  );
  static final _contrastInk = ui.Gradient.linear(
    const Offset(126, 116),
    const Offset(398, 402),
    const [
      Color(0xFF226B5D),
      Color(0xFF257270),
      Color(0xFF406E99),
      Color(0xFF6852A3),
    ],
    stops,
  );
  static final plate = RRect.fromRectAndRadius(
    const Rect.fromLTWH(0, 0, 512, 512),
    const Radius.circular(116),
  );

  static void drawArcs(
    Canvas canvas, {
    double turn = 0,
    double opacity = 1,
    double Function(int segment)? progress,
    bool glow = false,
    bool darkInk = false,
  }) {
    final stroke = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 42
      ..strokeCap = StrokeCap.round
      ..shader = darkInk ? _contrastInk : _ink
      ..color = word.withValues(alpha: opacity);
    final halo = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 42
      ..strokeCap = StrokeCap.round
      ..color = const Color(0xFF79DCD2).withValues(alpha: .22 * opacity)
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 7);
    for (var i = 0; i < 3; i++) {
      final length = (progress?.call(i) ?? 1) * 270;
      if (length <= 0) continue;
      final path = _arc.extractPath(0, math.min(_arc.length, length));
      canvas.save();
      canvas.translate(256, 256);
      canvas.rotate(turn + 2 * math.pi * i / 3);
      canvas.translate(-256, -256);
      if (glow) canvas.drawPath(path, halo);
      canvas.drawPath(path, stroke);
      canvas.restore();
    }
  }

  static final glyphs = [
    Path()
      ..moveTo(4, 4)
      ..lineTo(74, 4)
      ..lineTo(4, 84)
      ..lineTo(74, 84),
    Path()
      ..moveTo(116, 4)
      ..lineTo(151, 43)
      ..lineTo(186, 4)
      ..moveTo(151, 43)
      ..lineTo(151, 84),
    Path()
      ..moveTo(228, 84)
      ..lineTo(228, 4)
      ..lineTo(298, 84)
      ..lineTo(298, 4),
    Path()
      ..moveTo(420, 16)
      ..arcToPoint(
        const Offset(420, 72),
        radius: const Radius.circular(42),
        largeArc: true,
        clockwise: false,
      ),
  ];
}

class ZWordmark extends StatelessWidget {
  const ZWordmark({super.key, this.width = 82, this.color});
  final double width;
  final Color? color;
  @override
  Widget build(BuildContext context) => Semantics(
    label: 'Zync',
    child: CustomPaint(
      size: Size(width, width * 88 / 424),
      painter: _WordmarkPainter(color ?? ZBrand.word),
    ),
  );
}

class _WordmarkPainter extends CustomPainter {
  const _WordmarkPainter(this.color);
  final Color color;
  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 424);
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 8
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    for (final path in ZBrand.glyphs) {
      canvas.drawPath(path, paint);
    }
  }

  @override
  bool shouldRepaint(_WordmarkPainter oldDelegate) =>
      oldDelegate.color != color;
}
