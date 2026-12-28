import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../../core/settings/app_settings.dart';
import 'brand.dart';
import 'palette.dart';
import 'tokens.dart';

/// Reveals the shell on cold starts according to the user's appearance settings.
class BrandSplash extends StatefulWidget {
  const BrandSplash({super.key, required this.child});
  final Widget child;
  @override
  State<BrandSplash> createState() => _BrandSplashState();
}

class _BrandSplashState extends State<BrandSplash>
    with SingleTickerProviderStateMixin {
  late final _clock = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 4300),
  );
  bool _done = false;
  bool _started = false;
  void _finish() {
    if (!mounted || _done) return;
    _clock.stop();
    setState(() => _done = true);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_done) return;
    if (ZMotion.isDisabled(context)) {
      _clock.stop();
      _done = true;
    } else if (!_started) {
      if (!AppSettings.instance.claimSplashAnimation(DateTime.now())) {
        _done = true;
        return;
      }
      _started = true;
      _clock.forward().whenComplete(_finish);
    }
  }

  @override
  void dispose() {
    _clock.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_done) return widget.child;
    return Semantics(
      label: 'Zync',
      button: true,
      child: GestureDetector(
        onTap: _finish,
        behavior: HitTestBehavior.opaque,
        child: RepaintBoundary(
          child: CustomPaint(
            painter: _Aperture(_clock, context.zc),
            size: Size.infinite,
          ),
        ),
      ),
    );
  }
}

class _Aperture extends CustomPainter {
  _Aperture(this.clock, this.palette) : super(repaint: clock);
  final Animation<double> clock;
  final ZyncPalette palette;
  static const _out = Cubic(.16, 1, .3, 1);
  static const _lift = Cubic(.65, 0, .35, 1);
  double phase(double start, double length, [Curve curve = Curves.ease]) =>
      curve.transform(((clock.value * 4.3 - start) / length).clamp(0.0, 1.0));
  @override
  void paint(Canvas canvas, Size size) {
    final scale = math.min(size.width / 1080, size.height / 1500);
    if (scale <= 0) return;
    final dark = palette.isDark;
    final ink = dark ? ZBrand.word : palette.textPrimary;
    final accent = dark ? ZBrand.spectrum[1] : palette.accent;
    final focalPoint = dark ? ZBrand.focus : palette.accentStrong;
    canvas.translate(size.width / 2, size.height / 2);
    canvas.scale(scale);
    final bounds = Rect.fromCenter(
      center: Offset.zero,
      width: size.width / scale,
      height: size.height / scale,
    );
    canvas.save();
    canvas.translate(0, -160);
    canvas.scale(1, 1160 / 880);
    canvas.drawPaint(
      Paint()
        ..shader = ui.Gradient.radial(
          Offset.zero,
          880,
          dark
              ? const [Color(0xFF182129), Color(0xFF10151B), ZBrand.launch]
              : [palette.surface, palette.bg, palette.bg],
          const [0, .52, 1],
        ),
    );
    canvas.restore();
    final aura = phase(0, 2.2, _out);
    canvas.drawRect(
      bounds,
      Paint()
        ..shader = ui.Gradient.radial(
          const Offset(0, -160),
          430 * (.72 + .28 * aura),
          [
            accent.withValues(alpha: .13 * aura),
            palette.accent.withValues(alpha: .05 * aura),
            accent.withValues(alpha: 0),
          ],
          const [0, .48, 1],
        ),
    );
    final pulse = phase(1.05, 1.5, _out);
    canvas.drawCircle(
      Offset.zero,
      300 * (.45 + .75 * pulse),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5
        ..color = accent.withValues(
          alpha: .24 * phase(1.05, .375) * (1 - phase(1.425, 1.125)),
        ),
    );
    canvas.save();
    canvas.translate(0, -160 * phase(2.05, .9, _lift));
    final mark = phase(.05, .8);
    canvas.scale(.92 + .08 * mark);
    final tile = phase(2.35, .65, _out);
    canvas.save();
    canvas.scale(.92 + .08 * tile);
    canvas.translate(-256, -256);
    canvas.drawRRect(
      ZBrand.plate,
      Paint()
        ..color = (dark ? ZBrand.tile : palette.surface).withValues(
          alpha: tile,
        ),
    );
    canvas.drawRRect(
      ZBrand.plate,
      Paint()
        ..style = PaintingStyle.stroke
        ..color = ink.withValues(alpha: .08 * tile),
    );
    canvas.restore();
    canvas.translate(-256, -256);
    ZBrand.drawArcs(
      canvas,
      opacity: mark,
      glow: dark,
      darkInk: !dark,
      turn: -math.pi * 24 / 180 * (1 - phase(.15, 1.65, _out)),
      progress: (i) => phase(.25 + i * .18, 1.15, _lift),
    );
    final focus = phase(1.25, .52, _out);
    canvas.drawCircle(
      ZBrand.center,
      22,
      Paint()
        ..color = focalPoint.withValues(
          alpha: .5 * phase(1.25, .455) * (1 - phase(1.705, .845)),
        )
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 12),
    );
    canvas.drawCircle(
      ZBrand.center,
      15 * (focus * 1.5 - .5 * phase(1.77, .28)),
      Paint()..color = focalPoint.withValues(alpha: focus),
    );
    canvas.restore();
    final word = phase(2.75, 1.1, _out);
    if (word == 0) return;
    canvas.save();
    canvas.translate(-212, 145 + 18 * (1 - word));
    for (var i = 0; i < ZBrand.glyphs.length; i++) {
      final letter = phase(2.8 + .12 * i, .85);
      final glyphPaint = Paint()
        ..color = ink.withValues(alpha: word * letter)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 8
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round;
      if (letter < 1) {
        glyphPaint.maskFilter = MaskFilter.blur(
          BlurStyle.normal,
          9 * (1 - letter),
        );
      }
      canvas.drawPath(ZBrand.glyphs[i], glyphPaint);
    }
    canvas.restore();
    final line = phase(3.35, .8);
    if (line == 0) return;
    final left = Offset(-110 * line, 285), right = Offset(110 * line, 285);
    canvas.drawLine(
      left,
      right,
      Paint()
        ..strokeWidth = 1
        ..shader = ui.Gradient.linear(
          left,
          right,
          [
            ink.withValues(alpha: 0),
            ink.withValues(alpha: .48 * line),
            ink.withValues(alpha: 0),
          ],
          const [0, .5, 1],
        ),
    );
    final tag = phase(3.45, .8);
    final caption = TextPainter(
      text: TextSpan(
        text: 'ZEAL · YOU · NARRATIVE · CAPTURE',
        style: TextStyle(
          fontFamily: 'Roboto',
          fontSize: 18,
          letterSpacing: 4,
          color: palette.textSecondary.withValues(alpha: .82 * tag),
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    caption.paint(
      canvas,
      Offset(
        -caption.width / 2,
        337 -
            caption.computeDistanceToActualBaseline(TextBaseline.alphabetic) +
            8 * (1 - tag),
      ),
    );
    caption.dispose();
  }

  @override
  bool shouldRepaint(_Aperture oldDelegate) =>
      oldDelegate.clock != clock || oldDelegate.palette != palette;
}
