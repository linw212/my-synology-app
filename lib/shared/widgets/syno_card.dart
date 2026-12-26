import 'glass.dart';
import 'package:flutter/material.dart';

/// 通用卡片组件
class SynoCard extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry? padding;
  final EdgeInsetsGeometry? margin;
  final VoidCallback? onTap;
  final Color? color;

  const SynoCard({
    super.key,
    required this.child,
    this.padding,
    this.margin,
    this.onTap,
    this.color,
  });

  @override
  Widget build(BuildContext context) {
    return GlassPanel(
      margin: margin ?? EdgeInsets.zero,
      onTap: onTap,
      padding: padding ?? GlassLayout.inset,
      child: color == null ? child : ColoredBox(color: color!, child: child),
    );
  }
}
