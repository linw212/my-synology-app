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

List<({String name, String role})> _stationCredits(VideoRow row) {
  final result = <({String name, String role})>[];
  final extra = row['additional'];
  if (extra is! Map) return result;
  void addNames(Object? raw, String role) {
    if (raw is! List) return;
    for (final entry in raw) {
      if (result.length >= 12) return;
      final name = entry is Map
          ? entry['name']?.toString().trim() ?? ''
          : entry?.toString().trim() ?? '';
      if (name.isEmpty) continue;
      final entryRole =
          entry is Map ? entry['role']?.toString().trim() ?? '' : '';
      result.add((name: name, role: entryRole.isNotEmpty ? entryRole : role));
    }
  }

  addNames(extra['director'], '导演');
  addNames(extra['actor'], '演员');
  return result;
}

List<String> _stationGenres(VideoRow row) {
  final extra = row['additional'];
  final raw = extra is Map ? extra['genre'] : row['genre'];
  if (raw is! List) return const [];
  return raw
      .map((e) =>
          e is Map ? e['name']?.toString().trim() ?? '' : e.toString().trim())
      .where((s) => s.isNotEmpty)
      .take(5)
      .toList();
}

String? _stationRating(VideoRow row) {
  final raw = row['rating'];
  if (raw == null) return null;
  final n = double.tryParse('$raw');
  if (n != null && n.isFinite && n > 0 && n <= 10) {
    return n.toStringAsFixed(1);
  }
  return null;
}

Widget _posterArtwork({
  required String title,
  required int seed,
  required String tag,
  Uint8List? bytes,
  Future<Uint8List?>? future,
  String? path,
  bool showTitleFallback = true,
}) {
  final hue =
      (title.runes.fold<int>(seed, (a, b) => (a * 31 + b) % 360)).toDouble();
  final fallback = DecoratedBox(
    decoration: BoxDecoration(
      gradient: LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [
          HSLColor.fromAHSL(1, hue, .42, .36).toColor(),
          HSLColor.fromAHSL(1, (hue + 38) % 360, .44, .16).toColor(),
        ],
      ),
    ),
    child: showTitleFallback
        ? Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  tag,
                  style: const TextStyle(
                    fontWeight: FontWeight.w600,
                    letterSpacing: 1.4,
                    fontSize: 10,
                    color: Colors.white70,
                  ),
                ),
                const Spacer(),
                Flexible(
                  flex: 3,
                  child: Align(
                    alignment: Alignment.bottomLeft,
                    child: Text(
                      title,
                      maxLines: 3,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 18,
                        height: 1.18,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          )
        : const SizedBox.shrink(),
  );

  if (bytes != null) {
    return Image.memory(
      bytes,
      fit: BoxFit.cover,
      errorBuilder: (_, __, ___) => fallback,
    );
  }
  if (path != null) {
    return Stack(
      fit: StackFit.expand,
      children: [
        fallback,
        _Poster(key: ValueKey(path), path: path),
      ],
    );
  }
  if (future != null) {
    return FutureBuilder<Uint8List?>(
      future: future,
      builder: (_, snap) {
        final data = snap.data;
        if (data == null) return fallback;
        return Image.memory(
          data,
          cacheWidth: 560,
          fit: BoxFit.cover,
          errorBuilder: (_, __, ___) => fallback,
        );
      },
    );
  }
  return fallback;
}

class _CinemaHeroHeader extends StatelessWidget {
  const _CinemaHeroHeader({
    required this.title,
    required this.seed,
    required this.tag,
    this.subtitle,
    this.rating,
    this.year,
    this.posterBytes,
    this.posterFuture,
    this.posterPath,
    this.splitPoster = false,
    this.rounded = false,
    this.progress,
  });

  final String title, tag;
  final String? subtitle, rating, posterPath;
  final int seed;
  final int? year;
  final Uint8List? posterBytes;
  final Future<Uint8List?>? posterFuture;
  final bool splitPoster, rounded;
  final double? progress;

  @override
  Widget build(BuildContext context) {
    final bg = GlassLayout.background(isNight(context));
    final artwork = _posterArtwork(
      title: title,
      seed: seed,
      tag: tag,
      bytes: posterBytes,
      future: posterFuture,
      path: posterPath,
      showTitleFallback: false,
    );

    Widget content;
    if (splitPoster) {
      content = Stack(
        fit: StackFit.expand,
        children: [
          Positioned.fill(
            child: ImageFiltered(
              imageFilter: ui.ImageFilter.blur(sigmaX: 24, sigmaY: 24),
              child: artwork,
            ),
          ),
          DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [
                  const Color(0x9911141c),
                  const Color(0xc812151e),
                  bg,
                ],
                stops: const [0, .65, 1],
              ),
            ),
          ),
          Positioned(
            left: GlassLayout.gutter,
            right: GlassLayout.gutter,
            bottom: 18,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(14),
                  child: SizedBox(
                    width: 92,
                    height: 134,
                    child: _posterArtwork(
                      title: title,
                      seed: seed,
                      tag: tag,
                      bytes: posterBytes,
                      future: posterFuture,
                      path: posterPath,
                      showTitleFallback: true,
                    ),
                  ),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 23,
                          fontWeight: FontWeight.w800,
                          height: 1.15,
                          color: Colors.white,
                        ),
                      ),
                      if (subtitle != null && subtitle!.isNotEmpty) ...[
                        const SizedBox(height: 6),
                        Text(
                          subtitle!,
                          style: const TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w600,
                            color: Colors.white70,
                          ),
                        ),
                      ],
                      if (rating != null || year != null) ...[
                        const SizedBox(height: 8),
                        Wrap(
                          spacing: 10,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            if (rating != null)
                              Text(
                                '$rating ${context.tr("分")}',
                                style: const TextStyle(
                                  color: Color(0xffffbe4f),
                                  fontWeight: FontWeight.w700,
                                  fontSize: 14,
                                  fontFeatures: [FontFeature.tabularFigures()],
                                ),
                              ),
                            if (year != null)
                              Text(
                                '$year',
                                style: const TextStyle(
                                  color: Colors.white70,
                                  fontSize: 14,
                                  fontFeatures: [FontFeature.tabularFigures()],
                                ),
                              ),
                          ],
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      );
    } else {
      content = Stack(
        fit: StackFit.expand,
        children: [
          artwork,
          DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [
                  const Color(0x44000000),
                  Colors.transparent,
                  const Color(0xbb090c14),
                  rounded ? const Color(0xe0090c14) : bg,
                ],
                stops: const [0, .32, .78, 1],
              ),
            ),
          ),
          Positioned(
            left: GlassLayout.gutter,
            right: GlassLayout.gutter,
            bottom: 16,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 27,
                    fontWeight: FontWeight.w800,
                    height: 1.12,
                    letterSpacing: -.5,
                    color: rounded || isNight(context)
                        ? Colors.white
                        : const Color(0xff131821),
                    shadows: rounded || isNight(context)
                        ? const [
                            Shadow(color: Color(0x66000000), blurRadius: 10)
                          ]
                        : null,
                  ),
                ),
                if (subtitle != null && subtitle!.isNotEmpty) ...[
                  const SizedBox(height: 4),
                  Text(
                    subtitle!,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w500,
                      color: rounded || isNight(context)
                          ? Colors.white70
                          : const Color(0xff3e434d),
                    ),
                  ),
                ],
                if (progress != null && progress! > 0) ...[
                  const SizedBox(height: 10),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(3),
                    child: LinearProgressIndicator(
                      value: progress!.clamp(0.0, 1.0),
                      minHeight: 3,
                      backgroundColor: Colors.white24,
                      color: Theme.of(context).colorScheme.primary,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      );
    }

    final sized = SizedBox(
      height: splitPoster ? 196 : 232,
      width: double.infinity,
      child: content,
    );
    return rounded
        ? ClipRRect(borderRadius: BorderRadius.circular(22), child: sized)
        : sized;
  }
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
