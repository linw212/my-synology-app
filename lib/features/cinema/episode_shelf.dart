part of 'page.dart';

class _EpisodeCardData {
  const _EpisodeCardData({
    required this.title,
    required this.subtitle,
    this.duration = '',
    this.badge = '',
    this.progress = 0,
    this.selected = false,
    required this.onTap,
  });

  final String title, subtitle, duration, badge;
  final double progress;
  final bool selected;
  final VoidCallback onTap;
}

class _EpisodeShelf extends StatelessWidget {
  const _EpisodeShelf({
    required this.episodes,
    required this.totalCount,
    this.onShowAll,
  });

  final List<_EpisodeCardData> episodes;
  final int totalCount;
  final VoidCallback? onShowAll;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final dark = isNight(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(top: 22, bottom: 10),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  context.tr('选集'),
                  style: theme.textTheme.titleMedium
                      ?.copyWith(fontWeight: FontWeight.w700),
                ),
              ),
              if (onShowAll != null)
                InkWell(
                  borderRadius: BorderRadius.circular(10),
                  onTap: onShowAll,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 6,
                      vertical: 8,
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          context.english
                              ? '$totalCount eps'
                              : '共 $totalCount 集',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                        ),
                        Icon(
                          Icons.chevron_right,
                          size: 16,
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ],
                    ),
                  ),
                ),
            ],
          ),
        ),
        SizedBox(
          height: 127 + MediaQuery.textScalerOf(context).scale(69),
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            itemCount: episodes.length,
            separatorBuilder: (_, __) => const SizedBox(width: 12),
            itemBuilder: (_, i) {
              final ep = episodes[i];
              final hue = ((i * 29 + 210) % 360).toDouble();
              return SizedBox(
                width: 204,
                child: InkWell(
                  borderRadius: BorderRadius.circular(14),
                  onTap: ep.onTap,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      ClipRRect(
                        borderRadius: BorderRadius.circular(12),
                        child: SizedBox(
                          height: 114,
                          width: 204,
                          child: Stack(
                            fit: StackFit.expand,
                            children: [
                              DecoratedBox(
                                decoration: BoxDecoration(
                                  gradient: LinearGradient(
                                    begin: Alignment.topLeft,
                                    end: Alignment.bottomRight,
                                    colors: ep.selected
                                        ? [
                                            theme.colorScheme.primary,
                                            Color.lerp(
                                              theme.colorScheme.primary,
                                              Colors.black,
                                              .45,
                                            )!,
                                          ]
                                        : [
                                            HSLColor.fromAHSL(
                                              1,
                                              hue,
                                              .34,
                                              dark ? .26 : .34,
                                            ).toColor(),
                                            HSLColor.fromAHSL(
                                              1,
                                              (hue + 28) % 360,
                                              .38,
                                              .16,
                                            ).toColor(),
                                          ],
                                  ),
                                ),
                              ),
                              Center(
                                child: Icon(
                                  ep.selected
                                      ? Icons.graphic_eq_rounded
                                      : Icons.play_circle_outline_rounded,
                                  size: 38,
                                  color: Colors.white.withValues(alpha: .85),
                                ),
                              ),
                              if (ep.badge.isNotEmpty)
                                Positioned(
                                  right: 8,
                                  bottom: ep.progress > 0 ? 10 : 8,
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 6,
                                      vertical: 2,
                                    ),
                                    decoration: BoxDecoration(
                                      color: Colors.black54,
                                      borderRadius: BorderRadius.circular(5),
                                    ),
                                    child: Text(
                                      ep.badge,
                                      style: const TextStyle(
                                        color: Colors.white,
                                        fontSize: 10,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                  ),
                                ),
                              if (ep.progress > 0)
                                Positioned(
                                  left: 0,
                                  right: 0,
                                  bottom: 0,
                                  child: LinearProgressIndicator(
                                    value: ep.progress.clamp(0.0, 1.0),
                                    minHeight: 3,
                                    backgroundColor: Colors.white24,
                                    color: const Color(0xffffb17e),
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        ep.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w700,
                          color: ep.selected ? theme.colorScheme.primary : null,
                        ),
                      ),
                      if (ep.subtitle.isNotEmpty) ...[
                        const SizedBox(height: 3),
                        Text(
                          ep.subtitle,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                            height: 1.3,
                          ),
                        ),
                      ],
                      if (ep.duration.isNotEmpty) ...[
                        const SizedBox(height: 2),
                        Text(
                          ep.duration,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              );
            },
          ),
        ),
      ],
    );
  }
}

void _showAllEpisodesSheet(
  BuildContext context,
  List<_EpisodeCardData> episodes,
) {
  showModalBottomSheet<void>(
    context: context,
    useSafeArea: true,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (ctx) => SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(10, 0, 10, 10),
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.sizeOf(ctx).height * .76,
            maxWidth: 520,
          ),
          child: GlassPanel(
            blur: true,
            radius: 28,
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        ctx.tr('全部选集'),
                        style: Theme.of(ctx).textTheme.titleLarge,
                      ),
                    ),
                    const CloseButton(),
                  ],
                ),
                const Divider(height: 1),
                Flexible(
                  child: ListView.separated(
                    shrinkWrap: true,
                    itemCount: episodes.length,
                    separatorBuilder: (_, __) => const Divider(height: 1),
                    itemBuilder: (_, i) {
                      final ep = episodes[i];
                      return ListTile(
                        contentPadding:
                            const EdgeInsets.symmetric(horizontal: 4),
                        selected: ep.selected,
                        title: Text(
                          ep.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        subtitle:
                            ep.subtitle.isNotEmpty || ep.duration.isNotEmpty
                                ? Text(
                                    [
                                      if (ep.subtitle.isNotEmpty) ep.subtitle,
                                      if (ep.duration.isNotEmpty) ep.duration,
                                    ].join(' · '),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  )
                                : null,
                        trailing: const Icon(Icons.play_circle_outline),
                        onTap: () {
                          Navigator.pop(ctx);
                          ep.onTap();
                        },
                      );
                    },
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    ),
  );
}
