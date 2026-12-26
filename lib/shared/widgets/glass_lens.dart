import 'dart:ui' as ui;
import 'package:flutter/material.dart';

/// A single shared program, with separate uniforms per mounted lens.
ui.FragmentProgram? _program;
Future<void> prepareGlass() async {
  if (!ui.ImageFilter.isShaderFilterSupported) return;
  try {
    _program = await ui.FragmentProgram.fromAsset('shaders/glass.frag');
  } catch (_) {
    debugPrint('Glass shader unavailable, using blur');
  }
}

class GlassLens extends StatefulWidget {
  const GlassLens(
      {super.key,
      required this.radius,
      required this.child,
      this.sampleBackdrop = true});
  final bool sampleBackdrop;
  final double radius;
  final Widget child;
  @override
  State<GlassLens> createState() => _GlassLensState();
}

class _GlassLensState extends State<GlassLens>
    with SingleTickerProviderStateMixin {
  late final _shader = _program?.fragmentShader();
  final _point = ValueNotifier<Offset?>(null);
  late final _glint = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 120),
      reverseDuration: const Duration(milliseconds: 420));
  @override
  void dispose() {
    _shader?.dispose();
    _point.dispose();
    _glint.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ratio = MediaQuery.devicePixelRatioOf(context);
    final shader = widget.sampleBackdrop ? _shader : null;
    final reduced = MediaQuery.disableAnimationsOf(context);
    ui.ImageFilter filter = ui.ImageFilter.blur(sigmaX: 11, sigmaY: 11);
    if (shader != null) {
      shader
        ..setFloat(2, widget.radius * ratio)
        ..setFloat(3, ratio);
      filter = ui.ImageFilter.compose(
          outer: ui.ImageFilter.shader(shader), inner: filter);
    }
    final surface = CustomPaint(
      foregroundPainter: _Catchlight(widget.radius, _point, _glint),
      child: widget.child,
    );
    return Listener(
        onPointerDown: reduced
            ? null
            : (e) {
                _point.value = e.localPosition;
                _glint.forward();
              },
        onPointerMove: reduced ? null : (e) => _point.value = e.localPosition,
        onPointerCancel: (_) => _glint.reverse(),
        onPointerUp: (_) => _glint.reverse(),
        child: widget.sampleBackdrop
            ? BackdropFilter(filter: filter, child: surface)
            : surface);
  }
}

class _Catchlight extends CustomPainter {
  final double radius;
  final ValueNotifier<Offset?> point;
  final Animation<double> intensity;
  _Catchlight(this.radius, this.point, this.intensity)
      : super(repaint: Listenable.merge([point, intensity]));
  @override
  void paint(Canvas c, Size s) {
    if (s.shortestSide < 6) return;
    final box = Offset.zero & s;
    final rr = RRect.fromRectAndRadius(box, Radius.circular(radius));
    final rim = Paint()..style = PaintingStyle.stroke;
    rim
      ..strokeWidth = 3.8
      ..shader = const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            Color(0x64ffffff),
            Color(0x0affffff),
            Color(0x015277b8),
            Color(0x43ffffff)
          ],
          stops: [
            0,
            .36,
            .68,
            1
          ]).createShader(box);
    c.drawRRect(rr.deflate(2.4), rim);
    rim
      ..strokeWidth = 1.45
      ..shader = const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            Colors.white,
            Colors.white24,
            Colors.white70,
            Colors.white10,
            Colors.white
          ],
          stops: [
            0,
            .31,
            .51,
            .75,
            1
          ]).createShader(box);
    c.drawRRect(rr.deflate(.9), rim);
    if (point.value == null || intensity.value == 0) return;
    final p = point.value!;
    c.drawRRect(
        rr,
        Paint()
          ..shader = ui.Gradient.radial(p, 95, [
            Colors.white.withValues(alpha: .13 * intensity.value),
            Colors.transparent
          ]));
    rim
      ..strokeWidth = 3.0
      ..shader = ui.Gradient.radial(p, 130, [
        Colors.white.withValues(alpha: intensity.value),
        Colors.transparent
      ]);
    c.drawRRect(rr.deflate(1.6), rim);
  }

  @override
  bool shouldRepaint(_Catchlight old) =>
      old.radius != radius || old.point != point;
}
