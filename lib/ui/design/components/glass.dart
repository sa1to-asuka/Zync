import 'dart:ui' show ImageFilter, FragmentProgram, FragmentShader;

import 'package:flutter/material.dart';

import '../../../core/settings/app_settings.dart';
import '../palette.dart';
import '../tokens.dart';

/// Zync 4.0 单层裁剪液态玻璃容器。
///
/// 仅用于顶层导航、悬浮工具坞、编辑器浮层与模态面板，绝不对网格单格或列表行逐个使用。
/// 自动响应 `AppSettings.instance.liquidGlassEnabled` 与系统高对比度无障碍模式，
/// 关闭或高对比度时平滑降级为通透纯色暗房表面，零额外模糊开销。
class ZGlass extends StatelessWidget {
  const ZGlass({
    super.key,
    required this.child,
    this.dark = false,
    this.radius = 24,
    this.borderRadius,
    this.padding = EdgeInsets.zero,
    this.blur = true,
    this.sigma = 16,
    this.showShadow = true,
    this.tintColor,
    this.tintAlpha,
    this.borderColor,
  }) : _floating = false;

  const ZGlass.floating({
    super.key,
    required this.child,
    this.dark = false,
    this.padding = const EdgeInsets.all(ZSpace.xs),
  }) : _floating = true,
       radius = 999,
       borderRadius = null,
       blur = true,
       sigma = 12,
       showShadow = false,
       tintColor = null,
       tintAlpha = null,
       borderColor = null;

  final Widget child;
  final bool dark;
  final double radius;
  final BorderRadius? borderRadius;
  final EdgeInsetsGeometry padding;
  final bool blur;
  final double sigma;
  final bool showShadow;
  final Color? tintColor;
  final int? tintAlpha;
  final Color? borderColor;
  final bool _floating;

  static bool shouldUseGlass(BuildContext context, {bool blur = true}) {
    if (!blur) return false;
    final media = MediaQuery.maybeOf(context);
    if (media != null && media.highContrast) return false;
    return AppSettings.instance.liquidGlassEnabled;
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: AppSettings.instance,
      builder: (context, _) {
        final palette = dark ? ZyncPalette.dark : context.zc;
        final useBlur = shouldUseGlass(context, blur: blur);
        final corners = borderRadius ?? BorderRadius.circular(radius);
        final baseTint = tintColor ?? palette.glassTint;
        final opacity =
            tintAlpha ??
            (_floating
                ? (palette.isDark ? 108 : 122)
                : (palette.isDark ? 196 : 192));

        final surface = DecoratedBox(
          decoration: BoxDecoration(
            color: useBlur
                ? baseTint.withAlpha(opacity)
                : palette.glassSurfaceOpaque,
          ),
          child: Padding(padding: padding, child: child),
        );
        Widget clipped = ClipRRect(
          borderRadius: corners,
          child: CustomPaint(
            foregroundPainter: _GlassRim(
              corners,
              borderColor ??
                  (useBlur ? palette.glassBorderTop : palette.outline),
              borderColor ??
                  (useBlur ? palette.glassBorderBottom : palette.outline),
            ),
            child: useBlur
                ? _Lens(radius: corners.topLeft.x, sigma: sigma, child: surface)
                : surface,
          ),
        );
        if (showShadow) {
          clipped = DecoratedBox(
            decoration: BoxDecoration(
              borderRadius: corners,
              boxShadow: palette.glassShadow,
            ),
            child: clipped,
          );
        }
        return clipped;
      },
    );
  }
}

/// 悬浮液态玻璃胶囊操作坞：支持窄屏横向与宽屏/平板右侧竖向停靠。
class ZGlassDock extends StatelessWidget {
  const ZGlassDock({
    super.key,
    required this.child,
    this.dark = false,
    this.vertical = false,
    this.padding,
    this.radius,
  });

  final Widget child;
  final bool dark;
  final bool vertical;
  final EdgeInsetsGeometry? padding;
  final double? radius;

  @override
  Widget build(BuildContext context) {
    return ZGlass(
      dark: dark,
      radius: radius ?? (vertical ? 24 : 28),
      padding:
          padding ??
          (vertical
              ? const EdgeInsets.symmetric(horizontal: 10, vertical: 12)
              : const EdgeInsets.symmetric(horizontal: 12, vertical: 8)),
      child: child,
    );
  }
}

/// 悬浮控制层平滑滑入/淡出容器。
///
/// 只平移和淡入控制栏本身，不影响底层相机取景或照片画布。
class ZReveal extends StatelessWidget {
  const ZReveal({
    super.key,
    required this.visible,
    required this.child,
    this.offset = const Offset(0, 0.14),
  });

  final bool visible;
  final Widget child;
  final Offset offset;

  @override
  Widget build(BuildContext context) {
    final duration = ZMotion.of(
      context,
      visible ? ZMotion.medium : ZMotion.short,
    );
    return IgnorePointer(
      ignoring: !visible,
      child: ExcludeSemantics(
        excluding: !visible,
        child: AnimatedSlide(
          duration: duration,
          offset: visible ? Offset.zero : offset,
          curve: visible
              ? ZMotion.emphasizedDecelerate
              : ZMotion.emphasizedAccelerate,
          child: AnimatedOpacity(
            duration: duration,
            opacity: visible ? 1.0 : 0.0,
            curve: ZMotion.standard,
            child: child,
          ),
        ),
      ),
    );
  }
}

/// A toolbar owns one blur surface for all its actions.
class ZGlassBar extends StatelessWidget {
  const ZGlassBar({super.key, required this.child, this.dark = false})
    : background = false;
  const ZGlassBar.background({super.key})
    : child = const SizedBox.expand(),
      dark = false,
      background = true;
  final Widget child;
  final bool dark;
  final bool background;
  @override
  Widget build(BuildContext context) => ZGlass(
    dark: dark,
    radius: background ? 0 : 28,
    showShadow: false,
    padding: background
        ? EdgeInsets.zero
        : const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
    child: child,
  );
}

/// One cached program, one sampler per independently clipped glass surface.
class _Lens extends StatefulWidget {
  const _Lens({required this.radius, required this.sigma, required this.child});
  final double radius;
  final double sigma;
  final Widget child;
  @override
  State<_Lens> createState() => _LensState();
}

class _LensState extends State<_Lens> {
  static final _program = FragmentProgram.fromAsset('shaders/liquid_edge.frag');
  FragmentShader? _shader;
  @override
  void initState() {
    super.initState();
    if (ImageFilter.isShaderFilterSupported) _prepare();
  }

  Future<void> _prepare() async {
    try {
      final program = await _program;
      if (mounted) setState(() => _shader = program.fragmentShader());
    } catch (error) {
      debugPrint('Glass shader unavailable: $error');
    }
  }

  @override
  void dispose() {
    _shader?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final shader = _shader;
    final density = MediaQuery.devicePixelRatioOf(context);
    final blur = ImageFilter.blur(sigmaX: widget.sigma, sigmaY: widget.sigma);
    ImageFilter filter = blur;
    if (shader != null && widget.radius > 0) {
      shader
        ..setFloat(2, widget.radius * density)
        ..setFloat(3, density);
      filter = ImageFilter.compose(
        outer: ImageFilter.shader(shader),
        inner: blur,
      );
    }
    return BackdropFilter(filter: filter, child: widget.child);
  }
}

class _GlassRim extends CustomPainter {
  const _GlassRim(this.corners, this.highlight, this.shade);
  final BorderRadius corners;
  final Color highlight, shade;
  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final bounds = Offset.zero & size;
    final light = LinearGradient(
      begin: Alignment.topLeft,
      end: Alignment.bottomRight,
      colors: [highlight, shade, shade, highlight],
      stops: const [0, .36, .72, 1],
    );
    canvas.drawRRect(
      corners.toRRect(bounds).scaleRadii().deflate(.5),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1
        ..shader = light.createShader(bounds),
    );
  }

  @override
  bool shouldRepaint(_GlassRim old) =>
      old.corners != corners ||
      old.highlight != highlight ||
      old.shade != shade;
}
