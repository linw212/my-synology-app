import 'package:flutter/cupertino.dart' show CupertinoIcons;
import 'package:flutter/material.dart';
import '../../app/l10n.dart';
import 'glass.dart';

/// 页面和卡片共用。只接收已经分类过的提示。
class NasProblem extends StatelessWidget {
  final String message;
  final VoidCallback retry;
  final bool fullPage;
  const NasProblem(
      {super.key,
      required this.message,
      required this.retry,
      this.fullPage = false});

  @override
  Widget build(BuildContext context) {
    final card = GlassPanel(
      padding: const EdgeInsets.fromLTRB(20, 22, 20, 14),
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        const GlassGlyph(CupertinoIcons.cloud_bolt, Color(0xff2981ea),
            size: 42),
        const SizedBox(height: 14),
        Semantics(
            liveRegion: true,
            child: Text(context.tr(message),
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.bodyMedium)),
        const SizedBox(height: 8),
        TextButton.icon(
            onPressed: retry,
            icon: const Icon(CupertinoIcons.arrow_clockwise, size: 17),
            label: Text(context.tr('重试'))),
      ]),
    );
    if (!fullPage) return card;
    return Center(
        child: SingleChildScrollView(
            padding: const EdgeInsets.all(22),
            child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 420),
                child: card)));
  }
}
