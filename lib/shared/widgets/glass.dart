import 'glass_lens.dart';
import 'dart:ui' as ui;
import 'package:flutter/cupertino.dart'
    show CupertinoIcons, CupertinoSlidingSegmentedControl;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

bool isNight(BuildContext context) =>
    Theme.of(context).brightness == Brightness.dark;
Duration glassMotion(BuildContext context, [int ms = 240]) =>
    MediaQuery.disableAnimationsOf(context)
        ? Duration.zero
        : Duration(milliseconds: ms);

/// Page gutters, large surfaces and compact rows share the same rhythm.
abstract final class GlassLayout {
  static const gutter = 18.0;
  static const gap = 16.0;
  static const rowGap = 12.0;
  static const page = EdgeInsets.fromLTRB(gutter, gap, gutter, 28);
  static const list = EdgeInsets.fromLTRB(gutter, rowGap, gutter, gap);
  static const inset = EdgeInsets.all(18);
  static const row = EdgeInsets.only(bottom: rowGap);
  static const rowPadding = EdgeInsets.symmetric(horizontal: 16, vertical: 13);
}

BoxDecoration glassSurface(BuildContext context,
    {double radius = 24, bool raised = false, bool? night}) {
  final dark = night ?? isNight(context);
  final contrast = MediaQuery.highContrastOf(context);
  return BoxDecoration(
      borderRadius: BorderRadius.circular(radius),
      gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: dark
              ? [
                  Color(contrast
                      ? 0xff243b55
                      : raised
                          ? 0xb4375070
                          : 0xd62a425f),
                  Color(contrast
                      ? 0xff0e203a
                      : raised
                          ? 0x9a10223e
                          : 0xbc142644)
                ]
              : [
                  Color(contrast
                      ? 0xffffffff
                      : raised
                          ? 0x94ffffff
                          : 0xd9ffffff),
                  Color(contrast
                      ? 0xfff1f7ff
                      : raised
                          ? 0x67eff7ff
                          : 0x89f4faff)
                ]),
      border: Border.all(
          color: dark
              ? Colors.white.withValues(alpha: .19)
              : Colors.white.withValues(alpha: .82),
          width: .9),
      boxShadow: [
        BoxShadow(
            color: dark
                ? Colors.black.withValues(alpha: .15)
                : const Color(0x1c204478),
            blurRadius: raised ? 24 : 16,
            spreadRadius: -4,
            offset: Offset(0, raised ? 8 : 5))
      ]);
}

class GlassPanel extends StatelessWidget {
  const GlassPanel(
      {super.key,
      required this.child,
      this.padding = EdgeInsets.zero,
      this.margin = EdgeInsets.zero,
      this.radius = 24,
      this.blur = false,
      this.onTap,
      this.night});
  final Widget child;
  final EdgeInsetsGeometry padding, margin;
  final double radius;
  final bool blur;
  final bool? night;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final shape = BorderRadius.circular(radius);
    // Moving layers may expose transparent pixels to the Android backdrop shader.
    final moving = Scrollable.maybeOf(context) != null;
    final decor = glassSurface(context,
        radius: radius, raised: blur && !moving, night: night);
    Widget content = DecoratedBox(
        decoration: BoxDecoration(
            gradient: decor.gradient,
            border: decor.border,
            borderRadius: shape),
        child: Material(
            type: MaterialType.transparency,
            child: onTap == null
                ? Padding(padding: padding, child: child)
                : InkWell(
                    onTap: onTap,
                    borderRadius: shape,
                    child: Padding(padding: padding, child: child))));
    if (!MediaQuery.highContrastOf(context)) {
      if (blur) {
        content =
            GlassLens(radius: radius, sampleBackdrop: !moving, child: content);
      } else {
        content = CustomPaint(
            foregroundPainter: _GlassEdge(radius, night ?? isNight(context)),
            child: content);
      }
      if (!blur && !moving && BackdropGroup.of(context) != null) {
        content = BackdropFilter.grouped(
            filter: ui.ImageFilter.blur(sigmaX: 6, sigmaY: 6), child: content);
      }
    }
    final panel = Padding(
        padding: margin,
        child: DecoratedBox(
            decoration:
                BoxDecoration(boxShadow: decor.boxShadow, borderRadius: shape),
            child: ClipRRect(borderRadius: shape, child: content)));
    return onTap == null || MediaQuery.disableAnimationsOf(context)
        ? panel
        : _PressFeedback(child: panel);
  }
}

/// Static highlights use the local bounds only, including inside scroll views.
class _GlassEdge extends CustomPainter {
  const _GlassEdge(this.radius, this.dark);
  final double radius;
  final bool dark;
  @override
  void paint(Canvas canvas, Size size) {
    if (size.shortestSide < 5) return;
    final rect = Offset.zero & size;
    final rim = RRect.fromRectAndRadius(rect, Radius.circular(radius));
    final light = Colors.white.withValues(alpha: dark ? .35 : .9);
    canvas.drawRRect(
        rim.deflate(.85),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.35
          ..shader = LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [light, Colors.white10, Colors.transparent, light],
              stops: const [0, .35, .62, 1]).createShader(rect));
    canvas.drawRRect(
        rim.deflate(2),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.6
          ..shader = LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [
                dark ? Colors.white10 : Colors.white38,
                Colors.transparent,
                const Color(0x10065aa5)
              ]).createShader(rect));
  }

  @override
  bool shouldRepaint(_GlassEdge old) =>
      old.radius != radius || old.dark != dark;
}

/// The InkWell owns the gesture. End the visual press as soon as scrolling starts.
class _PressFeedback extends StatefulWidget {
  const _PressFeedback({required this.child});
  final Widget child;
  @override
  State<_PressFeedback> createState() => _PressFeedbackState();
}

class _PressFeedbackState extends State<_PressFeedback> {
  Offset? start;
  void release() {
    if (start != null) setState(() => start = null);
  }

  @override
  Widget build(BuildContext context) => Listener(
      onPointerDown: (event) => setState(() => start = event.position),
      onPointerMove: (event) {
        if (start != null && (event.position - start!).distance > 8) release();
      },
      onPointerUp: (_) => release(),
      onPointerCancel: (_) => release(),
      child: AnimatedScale(
          scale: start == null ? 1 : .985,
          curve: Curves.easeOutCubic,
          duration: glassMotion(context, start == null ? 200 : 85),
          child: widget.child));
}

/// Compact, symmetric header for pushed pages.
class GlassBar extends StatelessWidget implements PreferredSizeWidget {
  const GlassBar(
      {super.key,
      required this.title,
      this.leading,
      this.actions = const [],
      this.night = false});
  final Widget title;
  final Widget? leading;
  final List<Widget> actions;
  final bool night;
  @override
  Size get preferredSize => const Size.fromHeight(62);
  @override
  Widget build(BuildContext context) {
    final dark = night || isNight(context);
    Widget capsule(Widget child) => GlassPanel(
        blur: true,
        night: dark,
        radius: 26,
        child: IconTheme.merge(
            data: IconThemeData(
                color: dark
                    ? Colors.white
                    : Theme.of(context).colorScheme.onSurface),
            child: child));
    return AppBar(
        toolbarHeight: 62,
        leadingWidth: 64,
        titleSpacing: 8,
        systemOverlayStyle:
            dark ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark,
        foregroundColor: dark ? Colors.white : null,
        titleTextStyle: Theme.of(context)
            .appBarTheme
            .titleTextStyle
            ?.copyWith(color: dark ? Colors.white : null),
        title: title,
        leading: Padding(
            padding: const EdgeInsets.only(left: GlassLayout.gutter),
            child: Center(child: capsule(leading ?? const BackButton()))),
        actions: [
          if (actions.isNotEmpty)
            Padding(
                padding: const EdgeInsets.only(right: GlassLayout.gutter),
                child: Center(
                    child: capsule(Row(
                        mainAxisSize: MainAxisSize.min, children: actions))))
        ]);
  }
}

class GlassSegments<T extends Object> extends StatelessWidget {
  const GlassSegments(
      {super.key,
      required this.groupValue,
      required this.children,
      required this.onValueChanged});
  final T groupValue;
  final Map<T, Widget> children;
  final ValueChanged<T?> onValueChanged;
  @override
  Widget build(BuildContext context) {
    final dark = isNight(context);
    return CupertinoSlidingSegmentedControl<T>(
        groupValue: groupValue,
        backgroundColor:
            dark ? const Color(0xb2182a47) : const Color(0x33ffffff),
        thumbColor: dark ? const Color(0xff38567d) : Colors.white,
        padding: const EdgeInsets.all(4),
        onValueChanged: (value) {
          if (value == null || value == groupValue) return;
          HapticFeedback.selectionClick();
          onValueChanged(value);
        },
        children: {
          for (final entry in children.entries)
            entry.key: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 34),
                child: Center(widthFactor: 1, child: entry.value))
        });
  }
}

class GlassScaffold extends StatelessWidget {
  const GlassScaffold(
      {super.key,
      required this.body,
      this.appBar,
      this.bottomNavigationBar,
      this.extendBody = false,
      this.vivid = false});
  final Widget body;
  final PreferredSizeWidget? appBar;
  final Widget? bottomNavigationBar;
  final bool extendBody, vivid;
  @override
  Widget build(BuildContext context) {
    final dark = isNight(context);
    return AnnotatedRegion<SystemUiOverlayStyle>(
        value: (dark ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark)
            .copyWith(
                statusBarColor: Colors.transparent,
                systemNavigationBarColor: Colors.transparent,
                systemNavigationBarIconBrightness:
                    dark ? Brightness.light : Brightness.dark),
        child: Stack(fit: StackFit.expand, children: [
          RepaintBoundary(child: CustomPaint(painter: _Silk(dark, vivid))),
          Scaffold(
              backgroundColor: Colors.transparent,
              appBar: appBar,
              extendBody: extendBody,
              bottomNavigationBar: bottomNavigationBar,
              body: BackdropGroup(
                  child: GestureDetector(
                      excludeFromSemantics: true,
                      behavior: HitTestBehavior.translucent,
                      onTap: () => FocusScope.of(context).unfocus(),
                      child: body)))
        ]));
  }
}

/// The large Bézier contours are painted once per theme and viewport.
class _Silk extends CustomPainter {
  const _Silk(this.dark, this.vivid);
  final bool dark, vivid;
  @override
  void paint(Canvas c, Size size) {
    final w = size.width, h = size.height;
    final rect = Offset.zero & size;
    c.drawRect(
        rect,
        Paint()
          ..shader = LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: dark
                      ? const [
                          Color(0xff0b203e),
                          Color(0xff081324),
                          Color(0xff121d39)
                        ]
                      : const [
                          Color(0xffd1e7fc),
                          Color(0xfff2f6ff),
                          Color(0xffe0e8ff)
                        ])
              .createShader(rect));
    void glow(double x, double y, double radius, Color color) {
      final at = Offset(w * x, h * y);
      c.drawRect(
          rect,
          Paint()
            ..shader = ui.Gradient.radial(
                at, size.longestSide * radius, [color, color.withAlpha(0)]));
    }

    glow(
        .9, .16, .42, dark ? const Color(0x884453a4) : const Color(0x9bcabfff));
    glow(.05, .28, .42,
        dark ? const Color(0x601784ae) : const Color(0x8088edff));
    glow(.7, .83, .4, dark ? const Color(0x55284cc5) : const Color(0x6696c5ff));
    c.save();
    // Transform the geometry before tessellation to keep curves smooth on Impeller.
    final transform = Matrix4.diagonal3Values(w, h, 1).storage;
    Offset screen(Offset unit) => Offset(unit.dx * w, unit.dy * h);
    void sweep(Path path, List<Color> colors, Offset a, Offset b) {
      final factor = vivid ? .9 : .48;
      path = path.transform(transform);
      c.drawPath(
          path,
          Paint()
            ..shader = ui.Gradient.linear(
                screen(a),
                screen(b),
                [
                  for (final color in colors)
                    color.withValues(alpha: color.a * factor)
                ],
                colors.length == 3 ? const [0, .5, 1] : null));
      c.drawPath(
          path,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = .95
            ..shader =
                ui.Gradient.linear(Offset(.05 * w, 0), Offset(.95 * w, 0), [
              Colors.white10,
              Colors.white.withValues(alpha: dark ? .24 : factor * .52),
              Colors.white10
            ], const [
              0,
              .5,
              1
            ]));
    }

    sweep(
        Path()
          ..moveTo(-.1, .46)
          ..cubicTo(.15, .47, .63, .04, 1.1, .13)
          ..lineTo(1.1, -.1)
          ..lineTo(-.1, -.1)
          ..close(),
        dark
            ? const [Color(0x06152c62), Color(0x993644c3), Color(0x9955eefa)]
            : const [Color(0x00ffffff), Color(0x803589ff), Color(0xa5e7fffe)],
        const Offset(.45, .07),
        const Offset(.6, .33));
    sweep(
        Path()
          ..moveTo(-.1, .11)
          ..cubicTo(.14, .09, .52, .37, 1.1, .24)
          ..lineTo(1.1, -.1)
          ..lineTo(-.1, -.1)
          ..close(),
        dark
            ? const [Color(0x004177ca), Color(0x7056b2ff)]
            : const [Color(0x00c5dfff), Color(0x95f7feff)],
        const Offset(.55, 0),
        const Offset(.5, .26));
    sweep(
        Path()
          ..moveTo(-.1, .87)
          ..cubicTo(.45, .69, .72, .95, 1.1, .46)
          ..lineTo(1.1, 1.1)
          ..lineTo(-.1, 1.1)
          ..close(),
        dark
            ? const [Color(0x805e75ff), Color(0x15679fef), Color(0xa107664f)]
            : const [Color(0xc38571ff), Color(0x8c549fff), Color(0xdaf6fcff)],
        const Offset(1, .56),
        const Offset(.6, 1.01));
    sweep(
        Path()
          ..moveTo(-.1, .58)
          ..cubicTo(.3, .75, .18, 1, 1.1, .84)
          ..lineTo(1.1, 1.1)
          ..lineTo(-.1, 1.1)
          ..close(),
        dark
            ? const [Color(0xb135bada), Color(0x441560ec), Color(0x703160ae)]
            : const [Color(0xc5b1fff9), Color(0xb434aeff), Color(0xb37d65ff)],
        const Offset(.37, .78),
        const Offset(.11, 1.06));
    sweep(
        Path()
          ..moveTo(-.1, 1.02)
          ..cubicTo(.3, .74, .76, 1.07, 1.1, .69)
          ..lineTo(1.1, 1.1)
          ..lineTo(-.1, 1.1)
          ..close(),
        dark
            ? const [Color(0x9222428b), Color(0x501da6ff)]
            : const [Color(0x84fafaff), Color(0x66496bff)],
        const Offset(.5, .87),
        const Offset(.56, 1.08));
    // Two layered, translucent ribbons passing behind the lens.
    for (final (start, fall, offset, hue) in [
      (.27, .38, .0, dark ? const Color(0xff2877da) : const Color(0xff1384fa)),
      (.66, .24, .16, dark ? const Color(0xff623ccc) : const Color(0xff6255ef))
    ]) {
      final path = Path()
        ..moveTo(-.15, start)
        ..cubicTo(.39, start + .01, .48, start + fall, 1.15,
            start + fall - .24 - offset)
        ..lineTo(1.15, start + fall - .13 - offset)
        ..cubicTo(.4, start + fall + .14, .43, start + .04, -.15, start + .19)
        ..close();
      sweep(
          path,
          [
            hue.withAlpha(vivid ? 170 : 74),
            hue.withAlpha(32),
            hue.withAlpha(vivid ? 192 : 90)
          ],
          const Offset(.02, 0),
          const Offset(.98, 0));
      c.drawPath(
          path.transform(transform),
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.45
            ..shader =
                ui.Gradient.linear(Offset(.09 * w, 0), Offset(.95 * w, 0), [
              Colors.white.withValues(alpha: dark ? .18 : .6),
              Colors.white10,
              Colors.white.withValues(alpha: dark ? .3 : .9)
            ], const [
              0,
              .55,
              1
            ]));
    }
    c.restore();
  }

  @override
  bool shouldRepaint(_Silk old) => old.dark != dark || old.vivid != vivid;
}

class NasMark extends StatelessWidget {
  const NasMark({super.key, this.size = 84});
  final double size;
  @override
  Widget build(BuildContext context) => Center(
      child: Container(
          width: size,
          height: size,
          decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(size * .285),
              border: Border.all(color: Colors.white70, width: 1.4),
              gradient: const LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [
                    Color(0xff77edff),
                    Color(0xff148bff),
                    Color(0xff3259ec),
                    Color(0xff958dff)
                  ]),
              boxShadow: const [
                BoxShadow(
                    color: Color(0x452163d9),
                    blurRadius: 24,
                    offset: Offset(0, 10))
              ]),
          child: Stack(alignment: Alignment.center, children: [
            Positioned(
                top: 1,
                left: size * .09,
                right: size * .09,
                child: Container(
                    height: size * .47,
                    decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(size * .24),
                        gradient: const LinearGradient(
                            begin: Alignment.topCenter,
                            end: Alignment.bottomCenter,
                            colors: [Colors.white38, Colors.white10])))),
            Positioned(
                top: size * .09,
                child: Icon(CupertinoIcons.cloud_fill,
                    color: Colors.white, size: size * .56)),
            for (final y in [.59, .72])
              Positioned(
                  top: size * y,
                  child: Container(
                      width: size * .55,
                      height: size * .09,
                      alignment: Alignment.centerRight,
                      padding: EdgeInsets.only(right: size * .05),
                      decoration: BoxDecoration(
                          color: Colors.white
                              .withValues(alpha: y < .7 ? .93 : .72),
                          borderRadius: BorderRadius.circular(12)),
                      child: Container(
                          height: size * .044,
                          width: size * .044,
                          decoration: const BoxDecoration(
                              color: Color(0xff006edb),
                              shape: BoxShape.circle))))
          ])));
}

class GlassGlyph extends StatelessWidget {
  const GlassGlyph(this.icon, this.color, {super.key, this.size = 36});
  final IconData icon;
  final Color color;
  final double size;
  @override
  Widget build(BuildContext context) => Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(size * .275),
          gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [
                Color.lerp(color, Colors.white, .32)!,
                color,
                Color.lerp(color, Colors.black, .08)!
              ]),
          border: Border.all(color: Colors.white30, width: .7),
          boxShadow: [
            BoxShadow(
                color: color.withValues(alpha: .18),
                offset: const Offset(0, 3),
                blurRadius: 8)
          ]),
      child: Icon(icon, color: Colors.white, size: size * .56));
}

class GlassHeading extends StatelessWidget {
  const GlassHeading(this.title,
      {super.key, this.actions = const [], this.leading});
  final String title;
  final List<Widget> actions;
  final Widget? leading;
  @override
  Widget build(BuildContext context) => Padding(
      padding: const EdgeInsets.fromLTRB(
          GlassLayout.gutter, 14, GlassLayout.gutter, 16),
      child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 46),
          child: Row(children: [
            if (leading != null) ...[leading!, const SizedBox(width: 8)],
            Expanded(
                child: Text(title,
                    style: leading == null
                        ? Theme.of(context).textTheme.headlineMedium
                        : Theme.of(context).textTheme.titleLarge,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis)),
            if (actions.isNotEmpty)
              GlassPanel(
                  blur: true,
                  radius: 28,
                  child: Row(mainAxisSize: MainAxisSize.min, children: actions))
          ])));
}

/// Bounded width and independently scrolling content keep actions above the keyboard.
class GlassAlert extends StatelessWidget {
  const GlassAlert(
      {super.key,
      required this.title,
      required this.content,
      required this.actions});
  final Widget title, content;
  final List<Widget> actions;
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Dialog(
        backgroundColor: Colors.transparent,
        elevation: 0,
        shape: const RoundedRectangleBorder(),
        insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 20),
        child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 380),
            child: GlassPanel(
                blur: true,
                radius: 30,
                padding: const EdgeInsets.fromLTRB(18, 22, 18, 14),
                child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Flexible(
                          child: SingleChildScrollView(
                              child: Column(
                                  crossAxisAlignment:
                                      CrossAxisAlignment.stretch,
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                            DefaultTextStyle(
                                style: theme.textTheme.titleMedium!.copyWith(
                                    fontSize: 18, fontWeight: FontWeight.w700),
                                textAlign: TextAlign.center,
                                child: title),
                            const SizedBox(height: 22),
                            DefaultTextStyle(
                                style: theme.textTheme.bodyMedium!,
                                textAlign: TextAlign.center,
                                child: content),
                            const SizedBox(height: 20),
                          ]))),
                      if (actions.length < 3)
                        Row(children: [
                          for (final action in actions)
                            Expanded(
                                child: Padding(
                                    padding: const EdgeInsets.symmetric(
                                        horizontal: 3),
                                    child: action))
                        ])
                      else
                        Wrap(alignment: WrapAlignment.center, children: actions)
                    ]))));
  }
}
