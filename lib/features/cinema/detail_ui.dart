part of 'page.dart';

String _formatBytes(int? bytes) {
  if (bytes == null || bytes <= 0) return '';
  if (bytes >= 1073741824) {
    return '${(bytes / 1073741824).toStringAsFixed(2)} GB';
  }
  if (bytes >= 1048576) {
    return '${(bytes / 1048576).toStringAsFixed(1)} MB';
  }
  if (bytes >= 1024) {
    return '${(bytes / 1024).round()} KB';
  }
  return '$bytes B';
}

String _formatUnixDate(int? timestamp) {
  if (timestamp == null || timestamp <= 0) return '';
  final ms = timestamp > 100000000000 ? timestamp : timestamp * 1000;
  if (ms > 8640000000000000) return '';
  final date = DateTime.fromMillisecondsSinceEpoch(ms).toLocal();
  final y = date.year.toString().padLeft(4, '0');
  final m = date.month.toString().padLeft(2, '0');
  final d = date.day.toString().padLeft(2, '0');
  return '$y-$m-$d';
}

String _formatDurationLabel(BuildContext context, int ms) {
  if (ms <= 0) return '';
  final totalSeconds = ms ~/ 1000;
  final h = totalSeconds ~/ 3600;
  final m = (totalSeconds % 3600) ~/ 60;
  final s = totalSeconds % 60;
  if (context.english) {
    if (h > 0) return '${h}h ${m}m';
    if (m > 0) return '${m}m ${s}s';
    return '${s}s';
  }
  if (h > 0) return '$h 小时 $m 分钟';
  if (m > 0) return '$m 分钟 $s 秒';
  return '$s 秒';
}

class _CinemaMetaBlock extends StatelessWidget {
  const _CinemaMetaBlock({
    this.rating,
    required this.metaLine,
    this.badges = const [],
  });

  final String? rating;
  final List<String> metaLine;
  final List<String> badges;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final dark = isNight(context);
    final ratingColor =
        dark ? const Color(0xffffbe4f) : const Color(0xffc97d00);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (rating != null)
          Padding(
            padding: const EdgeInsets.only(bottom: 4),
            child: Text(
              '$rating ${context.tr("分")}',
              style: theme.textTheme.titleSmall?.copyWith(
                color: ratingColor,
                fontWeight: FontWeight.w700,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ),
        if (metaLine.isNotEmpty)
          Text(
            metaLine.join(' / '),
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
              height: 1.45,
            ),
          ),
        if (badges.isNotEmpty) ...[
          const SizedBox(height: 10),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final badge in badges)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 7,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(6),
                    border: Border.all(
                      color: theme.colorScheme.outlineVariant,
                      width: 1,
                    ),
                    color: dark
                        ? const Color(0xff2c2c31)
                        : const Color(0xffededf2),
                  ),
                  child: Text(
                    badge,
                    style: theme.textTheme.labelSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                      letterSpacing: .3,
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ),
            ],
          ),
        ],
      ],
    );
  }
}

class _RoundAction extends StatelessWidget {
  const _RoundAction({
    required this.icon,
    required this.tooltip,
    required this.onTap,
    this.active = false,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;
  final bool active;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final dark = isNight(context);
    final bg = active
        ? theme.colorScheme.primary.withValues(alpha: dark ? .25 : .14)
        : (dark ? const Color(0xff2c2c31) : const Color(0xffe9e9ef));
    final fg = active ? theme.colorScheme.primary : theme.colorScheme.onSurface;
    return Tooltip(
      message: tooltip,
      child: Material(
        color: bg,
        shape: const CircleBorder(),
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: onTap,
          child: SizedBox(
            width: 48,
            height: 48,
            child: Icon(icon, color: fg, size: 22),
          ),
        ),
      ),
    );
  }
}

class _CinemaActionRow extends StatelessWidget {
  const _CinemaActionRow({
    required this.primaryLabel,
    required this.onPrimary,
    this.secondaryActions = const [],
  });

  final String primaryLabel;
  final VoidCallback? onPrimary;
  final List<Widget> secondaryActions;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: SizedBox(
            height: 48,
            child: FilledButton.icon(
              style: FilledButton.styleFrom(
                shape: const StadiumBorder(),
                textStyle: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                ),
              ),
              onPressed: onPrimary,
              icon: const Icon(Icons.play_circle_fill, size: 22),
              label: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(primaryLabel),
              ),
            ),
          ),
        ),
        for (final action in secondaryActions) ...[
          const SizedBox(width: 10),
          action,
        ],
      ],
    );
  }
}

class _ExpandableSynopsis extends StatefulWidget {
  const _ExpandableSynopsis(this.text);
  final String text;

  @override
  State<_ExpandableSynopsis> createState() => _ExpandableSynopsisState();
}

class _ExpandableSynopsisState extends State<_ExpandableSynopsis> {
  bool expanded = false;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final style = theme.textTheme.bodyMedium?.copyWith(height: 1.55);
    return LayoutBuilder(
      builder: (context, constraints) {
        final painter = TextPainter(
          text: TextSpan(text: widget.text, style: style),
          maxLines: 3,
          textDirection: Directionality.of(context),
          textScaler: MediaQuery.textScalerOf(context),
        )..layout(maxWidth: constraints.maxWidth);
        final overflows = painter.didExceedMaxLines;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              widget.text,
              maxLines: expanded ? null : 3,
              overflow: expanded ? null : TextOverflow.ellipsis,
              style: style,
            ),
            if (overflows)
              Align(
                alignment: Alignment.centerRight,
                child: TextButton(
                  style: TextButton.styleFrom(
                    minimumSize: const Size(48, 36),
                    padding: const EdgeInsets.symmetric(horizontal: 6),
                    tapTargetSize: MaterialTapTargetSize.padded,
                  ),
                  onPressed: () => setState(() => expanded = !expanded),
                  child: Text(expanded
                      ? (context.english ? 'Less' : '收起')
                      : context.tr('更多')),
                ),
              ),
          ],
        );
      },
    );
  }
}

class _CastStrip extends StatelessWidget {
  const _CastStrip(this.credits);
  final List<({String name, String role})> credits;

  @override
  Widget build(BuildContext context) {
    if (credits.isEmpty) return const SizedBox.shrink();
    final theme = Theme.of(context);
    final dark = isNight(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(top: 22, bottom: 12),
          child: Text(
            context.tr('演职人员'),
            style: theme.textTheme.titleMedium
                ?.copyWith(fontWeight: FontWeight.w700),
          ),
        ),
        SizedBox(
          height: 62 + MediaQuery.textScalerOf(context).scale(50),
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            itemCount: credits.length,
            separatorBuilder: (_, __) => const SizedBox(width: 14),
            itemBuilder: (_, i) {
              final person = credits[i];
              final initial = person.name.characters.firstOrNull ?? '?';
              final hue =
                  person.name.runes.fold<int>(i * 37, (a, b) => (a + b) % 360);
              return SizedBox(
                width: 72,
                child: Column(
                  children: [
                    CircleAvatar(
                      radius: 28,
                      backgroundColor: HSLColor.fromAHSL(
                        1,
                        hue.toDouble(),
                        .32,
                        dark ? .32 : .78,
                      ).toColor(),
                      foregroundColor:
                          dark ? Colors.white : const Color(0xff1d2330),
                      child: Text(
                        initial.toUpperCase(),
                        style: const TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      person.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      textAlign: TextAlign.center,
                      style: theme.textTheme.labelMedium
                          ?.copyWith(fontWeight: FontWeight.w600),
                    ),
                    if (person.role.isNotEmpty)
                      Text(
                        person.role == '导演'
                            ? context.tr('导演')
                            : person.role == '演员'
                                ? context.tr('演员')
                                : person.role,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        textAlign: TextAlign.center,
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                  ],
                ),
              );
            },
          ),
        ),
      ],
    );
  }
}

class _InfoField {
  const _InfoField(this.label, this.value, {this.icon});
  final String label, value;
  final IconData? icon;
}

class _CinemaInfoCard extends StatelessWidget {
  const _CinemaInfoCard({required this.title, required this.fields});
  final String title;
  final List<_InfoField> fields;

  @override
  Widget build(BuildContext context) {
    final visible = fields.where((f) => f.value.isNotEmpty).toList();
    if (visible.isEmpty) return const SizedBox.shrink();
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(top: 22, bottom: 10),
          child: Text(
            title,
            style: theme.textTheme.titleMedium
                ?.copyWith(fontWeight: FontWeight.w700),
          ),
        ),
        GlassPanel(
          radius: 18,
          padding: GlassLayout.inset,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (final (i, f) in visible.indexed) ...[
                if (i > 0) const SizedBox(height: 14),
                if (f.icon != null)
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(
                        f.icon,
                        size: 18,
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              f.label,
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: theme.colorScheme.onSurfaceVariant,
                              ),
                            ),
                            const SizedBox(height: 3),
                            Text(
                              f.value,
                              style: theme.textTheme.bodyMedium?.copyWith(
                                fontWeight: FontWeight.w500,
                                fontFeatures: const [
                                  FontFeature.tabularFigures(),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  )
                else ...[
                  Text(
                    f.label,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    f.value,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      fontWeight: FontWeight.w500,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                ],
              ],
            ],
          ),
        ),
      ],
    );
  }
}
