import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/cupertino.dart' show CupertinoIcons;
import 'package:flutter/material.dart';

import '../../../app/l10n.dart';
import '../../../core/api/lan_discovery.dart';
import '../../../shared/widgets/glass.dart';

/// 认证模块色板（严格对齐已确认的视觉规范与 SynoTheme）。
abstract final class AuthPalette {
  static Color primary(bool dark) =>
      dark ? const Color(0xff1978fa) : const Color(0xff096aec);
  static Color inputFill(bool dark) =>
      dark ? const Color(0xff2a2b30) : const Color(0xffeaedf3);
  static Color inputFocusFill(bool dark) =>
      dark ? const Color(0xff303239) : Colors.white;
  static Color focusRing(bool dark) =>
      dark ? const Color(0xff5aa6ff) : const Color(0xff096aec);
  static Color hint(bool dark) =>
      dark ? const Color(0xff85858e) : const Color(0xff8e8e96);
  static Color avatar(bool dark) =>
      dark ? const Color(0xff455063) : const Color(0xff566376);
  static Color errorBg(bool dark) =>
      dark ? const Color(0x24ff6864) : const Color(0xfffdeff0);
  static Color okBg(bool dark) =>
      dark ? const Color(0x2434c759) : const Color(0xffebf6ef);
  static Color okInk(bool dark) =>
      dark ? const Color(0xff72e092) : const Color(0xff157347);
  static Color switchOff(bool dark) =>
      dark ? const Color(0xff3f4048) : const Color(0xffd5d8e0);
}

/// 轻柔冷雾背景画布，替代旧版浓重丝带 `_Silk`。
class AuthMistScaffold extends StatelessWidget {
  final Widget body;
  final PreferredSizeWidget? appBar;

  const AuthMistScaffold({
    super.key,
    required this.body,
    this.appBar,
  });

  @override
  Widget build(BuildContext context) {
    final dark = isNight(context);
    final highContrast = MediaQuery.highContrastOf(context);
    return GlassScaffold(
      vivid: false,
      appBar: appBar,
      body: DecoratedBox(
        decoration: BoxDecoration(
          gradient: highContrast
              ? null
              : RadialGradient(
                  center: const Alignment(0, -1.06),
                  radius: 0.92,
                  colors: dark
                      ? const [Color(0x38246cd6), Color(0x001d1d20)]
                      : const [Color(0x9ec4deff), Color(0x00f4f4f8)],
                  stops: const [0, 0.72],
                ),
        ),
        child: body,
      ),
    );
  }
}

/// 40×40 悬浮圆形液态玻璃按钮（与 GlassBar 胶囊风格一致）。
class AuthGlassCircleButton extends StatelessWidget {
  final IconData icon;
  final String tooltip;
  final VoidCallback? onPressed;

  const AuthGlassCircleButton({
    super.key,
    required this.icon,
    required this.tooltip,
    required this.onPressed,
  });

  @override
  Widget build(BuildContext context) {
    final dark = isNight(context);
    return Semantics(
      button: true,
      enabled: onPressed != null,
      label: tooltip,
      child: Tooltip(
        message: tooltip,
        child: SizedBox.square(
          dimension: 40,
          child: GlassPanel(
            blur: true,
            radius: 22,
            onTap: onPressed,
            child: Center(
              child: Icon(
                icon,
                size: 19,
                color: dark
                    ? Colors.white
                        .withValues(alpha: onPressed == null ? .45 : 1)
                    : Theme.of(context)
                        .colorScheme
                        .onSurface
                        .withValues(alpha: onPressed == null ? .4 : 1),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// 克制的液态玻璃光环容器，用于托举品牌图标与验证盾牌。
class AuthGlassHalo extends StatelessWidget {
  final Widget child;
  final double size;

  const AuthGlassHalo({
    super.key,
    required this.child,
    this.size = 82,
  });

  @override
  Widget build(BuildContext context) {
    final dark = isNight(context);
    final highContrast = MediaQuery.highContrastOf(context);
    return Center(
      child: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(size * 0.32),
          gradient: highContrast
              ? null
              : RadialGradient(
                  center: const Alignment(-0.4, -0.5),
                  radius: 1.0,
                  colors: dark
                      ? const [Color(0x3d7bb8ff), Color(0x4c2a364c)]
                      : const [Color(0xdcffffff), Color(0x6bdcecff)],
                ),
          color: highContrast ? GlassLayout.card(dark) : null,
          border: Border.all(
            color: dark
                ? Colors.white.withValues(alpha: highContrast ? .28 : .14)
                : Colors.white.withValues(alpha: highContrast ? 1 : .85),
          ),
          boxShadow: highContrast
              ? null
              : [
                  BoxShadow(
                    color: dark
                        ? const Color(0x4d000000)
                        : const Color(0x1212264a),
                    blurRadius: 20,
                    offset: const Offset(0, 8),
                  ),
                ],
        ),
        child: Center(child: child),
      ),
    );
  }
}

/// 圆形蓝色复选框（飞牛风格）。
class AuthCircleCheckbox extends StatelessWidget {
  final bool value;
  final String label;
  final ValueChanged<bool>? onChanged;

  const AuthCircleCheckbox({
    super.key,
    required this.value,
    required this.label,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final dark = isNight(context);
    final primary = AuthPalette.primary(dark);
    final enabled = onChanged != null;
    return Semantics(
      checked: value,
      button: true,
      enabled: enabled,
      label: label,
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: enabled ? () => onChanged!(!value) : null,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 44),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 4),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                AnimatedContainer(
                  duration: glassMotion(context, 160),
                  width: 19,
                  height: 19,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: value ? primary : Colors.transparent,
                    border: Border.all(
                      color: value ? primary : AuthPalette.hint(dark),
                      width: 1.5,
                    ),
                  ),
                  child: value
                      ? const Icon(
                          CupertinoIcons.checkmark_alt,
                          size: 13,
                          color: Colors.white,
                        )
                      : null,
                ),
                const SizedBox(width: 9),
                Flexible(
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w500,
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// 直接落于画布上的无边框柔和填充输入框样式。
InputDecoration authInputDecoration(
  BuildContext context, {
  required String hintText,
  String? labelText,
  String? helperText,
  Widget? suffixIcon,
  String? errorText,
  bool focused = false,
}) {
  final dark = isNight(context);
  final theme = Theme.of(context);
  OutlineInputBorder outline(Color color, [double width = 1.5]) =>
      OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: width == 0
            ? BorderSide.none
            : BorderSide(color: color, width: width),
      );
  return InputDecoration(
    hintText: hintText,
    labelText: labelText,
    helperText: helperText,
    errorText: errorText,
    errorMaxLines: 3,
    filled: true,
    fillColor: focused
        ? AuthPalette.inputFocusFill(dark)
        : AuthPalette.inputFill(dark),
    contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 15),
    hintStyle: TextStyle(
      color: AuthPalette.hint(dark),
      fontSize: 15,
      fontWeight: FontWeight.w400,
    ),
    border: outline(Colors.transparent, 0),
    enabledBorder: outline(Colors.transparent, 0),
    focusedBorder: outline(AuthPalette.focusRing(dark)),
    errorBorder: outline(theme.colorScheme.error),
    focusedErrorBorder: outline(theme.colorScheme.error),
    suffixIcon: suffixIcon,
    suffixIconColor: theme.colorScheme.onSurfaceVariant,
  );
}

/// 精绘液态玻璃质感底部抽屉外壳。
Future<T?> showAuthGlassSheet<T>({
  required BuildContext context,
  required String Function(BuildContext sheetContext) title,
  required Widget Function(BuildContext sheetContext) builder,
  Widget? trailing,
}) {
  return showModalBottomSheet<T>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    elevation: 0,
    showDragHandle: false,
    builder: (sheetContext) {
      final dark = isNight(sheetContext);
      final highContrast = MediaQuery.highContrastOf(sheetContext);
      final bottom = MediaQuery.viewInsetsOf(sheetContext).bottom;
      final maxHeight = MediaQuery.sizeOf(sheetContext).height * 0.85;
      final sheetContent = DecoratedBox(
        decoration: BoxDecoration(
          gradient: highContrast
              ? null
              : LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: dark
                      ? const [Color(0xc932333a), Color(0xc4222328)]
                      : const [Color(0xd9ffffff), Color(0xccf6f8fd)],
                ),
          color: highContrast ? GlassLayout.card(dark) : null,
          border: Border(
            top: BorderSide(
              color: dark
                  ? Colors.white.withValues(alpha: highContrast ? .28 : .14)
                  : Colors.white.withValues(alpha: highContrast ? 1 : .9),
            ),
          ),
          boxShadow: const [
            BoxShadow(
              color: Color(0x24000000),
              blurRadius: 28,
              offset: Offset(0, -8),
            ),
          ],
        ),
        child: SafeArea(
          top: false,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const SizedBox(height: 10),
              Center(
                child: Container(
                  width: 38,
                  height: 4.5,
                  decoration: BoxDecoration(
                    color: AuthPalette.hint(dark).withValues(alpha: .42),
                    borderRadius: BorderRadius.circular(99),
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(22, 12, 14, 12),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        title(sheetContext),
                        style: Theme.of(sheetContext)
                            .textTheme
                            .titleMedium
                            ?.copyWith(fontWeight: FontWeight.w700),
                      ),
                    ),
                    if (trailing != null) trailing,
                  ],
                ),
              ),
              Flexible(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(22, 0, 22, 24),
                  child: builder(sheetContext),
                ),
              ),
            ],
          ),
        ),
      );
      return Padding(
        padding: EdgeInsets.only(bottom: bottom),
        child: ConstrainedBox(
          constraints: BoxConstraints(maxHeight: maxHeight),
          child: ClipRRect(
            borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
            child: highContrast
                ? sheetContent
                : BackdropFilter(
                    filter: ui.ImageFilter.blur(sigmaX: 22, sigmaY: 22),
                    child: sheetContent,
                  ),
          ),
        ),
      );
    },
  );
}

/// 正在连接 / 校验会话页面（参考飞牛连接屏 + 双盘位液态玻璃 NAS 插画）。
class AuthConnectingScreen extends StatefulWidget {
  final String? username;
  final String? target;
  final String? subtitle;
  final VoidCallback? onCancel;

  const AuthConnectingScreen({
    super.key,
    this.username,
    this.target,
    this.subtitle,
    this.onCancel,
  });

  @override
  State<AuthConnectingScreen> createState() => _AuthConnectingScreenState();
}

class _AuthConnectingScreenState extends State<AuthConnectingScreen>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1800),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      _controller.stop();
      _controller.value = 0.25;
    } else if (!_controller.isAnimating) {
      _controller.repeat();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final dark = isNight(context);
    final theme = Theme.of(context);
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    final user = widget.username?.trim() ?? '';
    final target = widget.target?.trim() ?? '';
    final hasBridge = user.isNotEmpty || target.isNotEmpty;

    return AuthMistScaffold(
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, constraints) => SingleChildScrollView(
            padding: const EdgeInsets.symmetric(horizontal: 26, vertical: 24),
            child: ConstrainedBox(
              constraints: BoxConstraints(
                minHeight: math.max(0, constraints.maxHeight - 48),
              ),
              child: IntrinsicHeight(
                child: Column(
                  children: [
                    const SizedBox(height: 28),
                    Text(
                      context.tr('正在连接...'),
                      style: theme.textTheme.titleLarge?.copyWith(
                        fontSize: 22,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      widget.subtitle ?? context.tr('正在校验会话'),
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: AuthPalette.hint(dark),
                      ),
                    ),
                    const Spacer(),
                    const SizedBox(height: 28),
                    RepaintBoundary(
                      child: AnimatedBuilder(
                        animation: _controller,
                        builder: (context, _) => CustomPaint(
                          size: const Size(196, 164),
                          painter: _NasDevicePainter(
                            dark: dark,
                            phase: _controller.value,
                            animate: !reduceMotion,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 44),
                    if (hasBridge)
                      ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 320),
                        child: Row(
                          children: [
                            Expanded(
                              child: Text(
                                user,
                                textAlign: TextAlign.right,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: theme.textTheme.titleSmall?.copyWith(
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                            Padding(
                              padding:
                                  const EdgeInsets.symmetric(horizontal: 14),
                              child: _WaveDots(
                                phase: _controller,
                                color: AuthPalette.primary(dark),
                                animate: !reduceMotion,
                              ),
                            ),
                            Expanded(
                              child: Text(
                                target,
                                textAlign: TextAlign.left,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: theme.textTheme.titleSmall?.copyWith(
                                  fontWeight: FontWeight.w600,
                                  fontFeatures: const [
                                    FontFeature.tabularFigures(),
                                  ],
                                ),
                              ),
                            ),
                          ],
                        ),
                      )
                    else
                      _WaveDots(
                        phase: _controller,
                        color: AuthPalette.primary(dark),
                        animate: !reduceMotion,
                      ),
                    const SizedBox(height: 28),
                    const Spacer(),
                    if (widget.onCancel != null)
                      TextButton(
                        onPressed: widget.onCancel,
                        style: TextButton.styleFrom(
                          foregroundColor: theme.colorScheme.onSurface,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 24,
                            vertical: 12,
                          ),
                        ),
                        child: Text(
                          context.tr('退出登录'),
                          style: const TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    const SizedBox(height: 8),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _WaveDots extends StatelessWidget {
  final Animation<double> phase;
  final Color color;
  final bool animate;

  const _WaveDots({
    required this.phase,
    required this.color,
    required this.animate,
  });

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: phase,
      builder: (context, _) {
        return SizedBox(
          height: 26,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: List.generate(5, (index) {
              final wave = animate
                  ? math.sin((phase.value * 2 * math.pi) - (index * 0.62))
                  : math.sin(index * 0.78);
              final dy = animate
                  ? -wave * 4.5
                  : (index == 2
                      ? -3.0
                      : (index == 1 || index == 3 ? -1.0 : 1.5));
              final alpha =
                  animate ? (0.48 + (wave + 1) * 0.26).clamp(0.4, 1.0) : 0.85;
              return Padding(
                padding: const EdgeInsets.symmetric(horizontal: 3.5),
                child: Transform.translate(
                  offset: Offset(0, dy),
                  child: Container(
                    width: 6.5,
                    height: 6.5,
                    decoration: BoxDecoration(
                      color: color.withValues(alpha: alpha),
                      shape: BoxShape.circle,
                    ),
                  ),
                ),
              );
            }),
          ),
        );
      },
    );
  }
}

class _NasDevicePainter extends CustomPainter {
  final bool dark;
  final double phase;
  final bool animate;

  const _NasDevicePainter({
    required this.dark,
    required this.phase,
    required this.animate,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final footColor = dark ? const Color(0xff1c2028) : const Color(0xff2b323d);
    final shadowPaint = Paint()
      ..color = dark ? const Color(0x55000000) : const Color(0x2012264a)
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 14);
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        const Rect.fromLTWH(24, 138, 148, 18),
        const Radius.circular(10),
      ),
      shadowPaint,
    );

    final footPaint = Paint()..color = footColor;
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        const Rect.fromLTWH(34, 142, 18, 9),
        const Radius.circular(3),
      ),
      footPaint,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        const Rect.fromLTWH(144, 142, 18, 9),
        const Radius.circular(3),
      ),
      footPaint,
    );

    const shellRect = Rect.fromLTWH(16, 14, 164, 132);
    final shellRRect =
        RRect.fromRectAndRadius(shellRect, const Radius.circular(16));
    canvas.drawRRect(
      shellRRect,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: dark
              ? const [Color(0xff434c5a), Color(0xff2a303a)]
              : const [Color(0xff525d6d), Color(0xff38414f)],
        ).createShader(shellRect),
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        shellRect.deflate(0.75),
        const Radius.circular(15.25),
      ),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.4
        ..color = Colors.white.withValues(alpha: dark ? .14 : .18),
    );

    // 双盘位凹槽
    const bayRect = Rect.fromLTWH(30, 28, 108, 104);
    canvas.drawRRect(
      RRect.fromRectAndRadius(bayRect, const Radius.circular(10)),
      Paint()..color = dark ? const Color(0x800c1016) : const Color(0x701a212c),
    );
    canvas.drawLine(
      const Offset(84, 34),
      const Offset(84, 126),
      Paint()
        ..strokeWidth = 1.4
        ..color = Colors.white.withValues(alpha: .08),
    );

    // 底部通风细线
    final ventPaint = Paint()..color = Colors.white.withValues(alpha: .12);
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        const Rect.fromLTWH(42, 114, 30, 2.5),
        const Radius.circular(1.2),
      ),
      ventPaint,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        const Rect.fromLTWH(96, 114, 30, 2.5),
        const Radius.circular(1.2),
      ),
      ventPaint,
    );

    // 蚀刻云盘符号
    final etch = Paint()..color = Colors.white.withValues(alpha: .14);
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        const Rect.fromLTWH(64, 60, 44, 21),
        const Radius.circular(10.5),
      ),
      etch,
    );
    canvas.drawCircle(const Offset(77, 62), 11, etch);
    canvas.drawCircle(const Offset(93, 60), 9.5, etch);
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        const Rect.fromLTWH(64, 88, 39, 4.8),
        const Radius.circular(2.4),
      ),
      Paint()..color = Colors.white.withValues(alpha: .16),
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        const Rect.fromLTWH(64, 96, 39, 4.8),
        const Radius.circular(2.4),
      ),
      Paint()..color = Colors.white.withValues(alpha: .11),
    );

    // 烟熏液态玻璃前面板与斜向高光
    const glassRect = Rect.fromLTWH(26, 24, 116, 112);
    final glassRRect =
        RRect.fromRectAndRadius(glassRect, const Radius.circular(12));
    canvas.drawRRect(
      glassRRect,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: dark
              ? const [Color(0x33a0c8ff), Color(0x14789bc8), Color(0xb8181e28)]
              : const [Color(0x47dceafc), Color(0x14789bc8), Color(0x9e303c4e)],
          stops: const [0, 0.45, 1],
        ).createShader(glassRect),
    );
    canvas.drawRRect(
      glassRRect,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1
        ..color = Colors.white.withValues(alpha: .28),
    );
    canvas.save();
    canvas.clipRRect(glassRRect);
    final sheenPath = Path()
      ..moveTo(27, 25)
      ..lineTo(106, 25)
      ..lineTo(27, 104)
      ..close();
    canvas.drawPath(
      sheenPath,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            Colors.white.withValues(alpha: .26),
            Colors.white.withValues(alpha: 0),
          ],
        ).createShader(const Rect.fromLTWH(27, 25, 80, 80)),
    );
    canvas.restore();

    // 右侧控制条
    canvas.drawLine(
      const Offset(150, 22),
      const Offset(150, 138),
      Paint()
        ..strokeWidth = 1
        ..color = Colors.white.withValues(alpha: .08),
    );

    // 3 颗青蓝色呼吸状态 LED
    for (var i = 0; i < 3; i++) {
      final pulse = animate
          ? 0.45 + 0.55 * (0.5 + 0.5 * math.sin(phase * 2 * math.pi - i * 0.7))
          : 0.9;
      canvas.drawCircle(
        Offset(164, 48.0 + i * 12.0),
        3,
        Paint()..color = const Color(0xff46e5ff).withValues(alpha: pulse),
      );
    }

    // USB 接口与电源键
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        const Rect.fromLTWH(160, 98, 8, 18),
        const Radius.circular(2),
      ),
      Paint()..color = const Color(0xa60f141c),
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        const Rect.fromLTWH(160, 98, 8, 18),
        const Radius.circular(2),
      ),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1
        ..color = Colors.white.withValues(alpha: .12),
    );
    canvas.drawCircle(
      const Offset(164, 126),
      3.4,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.2
        ..color = Colors.white.withValues(alpha: .22),
    );
  }

  @override
  bool shouldRepaint(_NasDevicePainter oldDelegate) =>
      oldDelegate.dark != dark ||
      oldDelegate.phase != phase ||
      oldDelegate.animate != animate;
}

/// 局域网 Synology NAS 设备发现底部抽屉。
Future<LanNasDevice?> showLanDiscoverySheet(
  BuildContext context, {
  required bool preferHttps,
  LanDiscoveryScanner? scanner,
  bool? supportedOverride,
}) {
  final supported = supportedOverride ?? SynologyLanDiscovery.isSupported;
  return showAuthGlassSheet<LanNasDevice>(
    context: context,
    title: (sheetCtx) => sheetCtx.tr('发现局域网内设备'),
    builder: (sheetContext) => _LanDiscoveryBody(
      preferHttps: preferHttps,
      supported: supported,
      scanner: scanner,
    ),
  );
}

class _LanDiscoveryBody extends StatefulWidget {
  final bool preferHttps;
  final bool supported;
  final LanDiscoveryScanner? scanner;

  const _LanDiscoveryBody({
    required this.preferHttps,
    required this.supported,
    this.scanner,
  });

  @override
  State<_LanDiscoveryBody> createState() => _LanDiscoveryBodyState();
}

class _LanDiscoveryBodyState extends State<_LanDiscoveryBody> {
  StreamSubscription<List<LanNasDevice>>? _sub;
  List<LanNasDevice> _devices = const [];
  bool _scanning = false;
  bool _hasScanned = false;

  @override
  void initState() {
    super.initState();
    if (widget.supported) _startScan();
  }

  @override
  void dispose() {
    _sub?.cancel();
    super.dispose();
  }

  void _startScan() {
    _sub?.cancel();
    setState(() {
      _scanning = true;
      _hasScanned = true;
      _devices = const [];
    });
    final scan = widget.scanner ?? SynologyLanDiscovery.scan;
    _sub = scan(timeout: const Duration(seconds: 4)).listen(
      (items) {
        if (!mounted) return;
        setState(() => _devices = items);
      },
      onError: (_) {
        if (!mounted) return;
        setState(() => _scanning = false);
      },
      onDone: () {
        if (!mounted) return;
        setState(() => _scanning = false);
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final dark = isNight(context);
    final theme = Theme.of(context);
    final primary = AuthPalette.primary(dark);

    if (!widget.supported) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 12),
        child: Column(
          children: [
            Icon(
              CupertinoIcons.wifi_exclamationmark,
              size: 40,
              color: AuthPalette.hint(dark),
            ),
            const SizedBox(height: 12),
            Text(
              context.tr('浏览器环境不支持局域网设备扫描'),
              textAlign: TextAlign.center,
              style: theme.textTheme.titleSmall,
            ),
            const SizedBox(height: 8),
            Text(
              context.tr('请手动输入 NAS 地址，或在移动端 App 中使用自动发现功能。'),
              textAlign: TextAlign.center,
              style: theme.textTheme.bodySmall,
            ),
          ],
        ),
      );
    }

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            if (_scanning) ...[
              SizedBox.square(
                dimension: 14,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: primary,
                ),
              ),
              const SizedBox(width: 8),
            ],
            Expanded(
              child: Text(
                _scanning
                    ? context.tr('正在搜索局域网内的群晖 NAS…')
                    : _devices.isEmpty
                        ? context.tr('未发现局域网内的群晖 NAS')
                        : context.english
                            ? 'Found ${_devices.length} device(s)'
                            : '已发现 ${_devices.length} 台设备',
                style: theme.textTheme.bodySmall,
              ),
            ),
            TextButton(
              onPressed: _startScan,
              child: Text(context.tr('重新扫描')),
            ),
          ],
        ),
        const SizedBox(height: 8),
        if (_devices.isEmpty && !_scanning && _hasScanned)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 20),
            child: Column(
              children: [
                Icon(
                  CupertinoIcons.desktopcomputer,
                  size: 40,
                  color: AuthPalette.hint(dark),
                ),
                const SizedBox(height: 12),
                Text(
                  context.tr('请确认手机与 NAS 处于同一局域网，且未开启 AP 隔离。'),
                  textAlign: TextAlign.center,
                  style: theme.textTheme.bodySmall,
                ),
              ],
            ),
          )
        else
          for (final device in _devices)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Material(
                color: GlassLayout.card(dark),
                borderRadius: BorderRadius.circular(18),
                clipBehavior: Clip.antiAlias,
                child: InkWell(
                  onTap: () => Navigator.of(context).pop(device),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 13,
                    ),
                    child: Row(
                      children: [
                        Container(
                          width: 42,
                          height: 42,
                          decoration: BoxDecoration(
                            color: primary.withValues(alpha: dark ? .18 : .1),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Icon(
                            CupertinoIcons.device_desktop,
                            size: 20,
                            color: dark ? const Color(0xff7bb8ff) : primary,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                device.model != null &&
                                        device.model!.isNotEmpty &&
                                        device.model != device.name
                                    ? '${device.name} · ${device.model}'
                                    : device.name,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: theme.textTheme.titleSmall?.copyWith(
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              const SizedBox(height: 3),
                              Text(
                                [
                                  device.address(https: widget.preferHttps),
                                  if (device.version != null) device.version!,
                                  device.source,
                                ].join(' · '),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: theme.textTheme.bodySmall?.copyWith(
                                  fontFeatures: const [
                                    FontFeature.tabularFigures(),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                        Icon(
                          CupertinoIcons.chevron_right,
                          size: 16,
                          color: AuthPalette.hint(dark),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
      ],
    );
  }
}
