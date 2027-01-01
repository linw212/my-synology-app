part of 'page.dart';

String _episodeLabel(VideoRow row) => [
      if (row['season'] != null) 'S${row['season']}',
      if (row['episode'] != null) 'E${row['episode']}',
      if (row['title'] is String) row['title']
    ].join(' · ');

class _StationDetails extends StatefulWidget {
  const _StationDetails(this.c, this.lib, this.kind, this.item, this.children,
      this.choose, this.selectedSeason, this.selectSeason,
      {super.key});
  final int? selectedSeason;
  final ValueChanged<int?> selectSeason;
  final CinemaCubit c;
  final VideoLibrary lib;
  final VideoKind kind;
  final VideoRow item;
  final List<VideoRow> children;
  final ValueChanged<VideoRow> choose;
  @override
  State<_StationDetails> createState() => _StationDetailsState();
}

class _StationDetailsState extends State<_StationDetails> {
  late final metadata = stationMetadata(widget.item);
  late final bySeason = _groupSeasons();
  late final _episodesById = _indexEpisodes();

  Map<String, VideoRow> _indexEpisodes() {
    final map = <String, VideoRow>{};
    for (final episode in widget.children) {
      map.putIfAbsent('${episode['id']}', () => episode);
    }
    return map;
  }

  late final _extractFrame = _frameExtractor();
  Iterable<int?> get seasons => bySeason.keys;
  final _previewFiles = Map<VideoRow, VideoRow?>.identity();

  Map<int?, List<VideoRow>> _groupSeasons() {
    final groups = <int?, List<VideoRow>>{};
    if (widget.kind == VideoKind.show) {
      for (final episode in widget.children) {
        final number = int.tryParse('${episode['season']}');
        (groups[number] ??= []).add(episode);
      }
    }
    return groups;
  }

  // File summaries are optional. Playback still fetches and validates details.
  VideoRow? _previewFile(VideoRow row) => _previewFiles.putIfAbsent(row, () {
        try {
          return VideoStation.files(row).firstOrNull;
        } on VideoStationError {
          return null;
        }
      });
  late final posterFuture = widget.kind == VideoKind.episode
      ? null
      : widget.c.stationCover(widget.lib, widget.item);

  VideoResume? get previous => widget.kind != VideoKind.show
      ? null
      : widget.c.videoResume
          .where((v) =>
              v.lib == widget.lib &&
              v.root.toString() == widget.item['id'].toString())
          .firstOrNull;

  VideoRow? get lastEpisode {
    final previous = this.previous;
    return previous == null ? null : _episodesById['${previous.row['id']}'];
  }

  late int? season = _initialSeason();
  int? _initialSeason() {
    final selected = widget.selectedSeason;
    if (selected != null && bySeason.containsKey(selected)) return selected;
    final recent = lastEpisode;
    return recent == null
        ? seasons.firstOrNull
        : int.tryParse('${recent['season']}');
  }

  final scroll = ScrollController();

  Future<Uint8List> Function()? _frameExtractor() {
    VideoKind targetKind;
    Object? targetId;
    Object? fileId;
    if (widget.kind == VideoKind.show) {
      VideoRow? firstEp;
      VideoRow? firstFile;
      for (final ep in widget.children) {
        final f = _previewFile(ep);
        if (f != null) {
          firstEp = ep;
          firstFile = f;
          break;
        }
      }
      if (firstEp == null || firstFile == null) return null;
      targetKind = VideoKind.episode;
      targetId = firstEp['id'];
      fileId = firstFile['id'];
    } else {
      final firstFile = widget.children.firstOrNull;
      if (firstFile == null) return null;
      targetKind = widget.kind;
      targetId = widget.item['id'];
      fileId = firstFile['id'];
    }
    if (targetId is! int || fileId is! int) return null;
    final resolvedId = targetId;
    final resolvedFileId = fileId;
    return () => CinemaFrames.extract(
          allowed: () => widget.c
              .videoAllowed(widget.lib, targetKind, resolvedId, resolvedFileId),
          open: () => widget.c.openVideo(resolvedFileId),
        );
  }

  @override
  void dispose() {
    scroll.dispose();
    super.dispose();
  }

  String _seasonLabel(BuildContext context, int? s) {
    final en = context.english;
    return s == null
        ? (en ? 'Unsorted' : '未分季')
        : s == 0
            ? (en ? 'Specials' : '特别篇')
            : en
                ? 'Season $s'
                : '第 $s 季';
  }

  String _fileFormat(VideoRow row) {
    final size = int.tryParse('${row['filesize']}') ?? 0;
    return [
      if (row['resolutiony'] != null) '${row['resolutiony']}p',
      row['container_type'],
      row['video_codec'],
      row['audio_codec'],
      if (size >= 1048576)
        size >= 1073741824
            ? '${(size / 1073741824).toStringAsFixed(2)} GB'
            : '${size ~/ 1048576} MB'
    ].whereType<String>().join(' · ');
  }

  @override
  Widget build(BuildContext context) {
    final item = widget.item;
    final profile =
        widget.c.stationProfile(widget.lib, item, kind: widget.kind);
    final en = context.english;
    final series = widget.kind == VideoKind.show;
    final isEpisode = widget.kind == VideoKind.episode;
    final title = isEpisode ? _episodeLabel(item) : profile.title;
    final year = profile.year;
    final (:rating, :genres, :credits) = metadata;
    final firstFile =
        !series && widget.children.isNotEmpty ? widget.children.first : null;
    final durationMs =
        firstFile == null ? 0 : parseVideoDurationMs(firstFile['duration']);
    final durationText = _formatDurationLabel(context, durationMs);

    final metaLine = <String>[
      if (item['certificate'] is String &&
          (item['certificate'] as String).trim().isNotEmpty)
        (item['certificate'] as String).trim(),
      if (year != null) '$year',
      if (genres.isNotEmpty) genres.join(' · '),
      widget.lib.title,
      if (series)
        en
            ? '${widget.children.length} episodes'
            : '共 ${widget.children.length} 集'
      else if (durationText.isNotEmpty)
        durationText,
    ];

    final badges = <String>[
      if (firstFile != null && firstFile['resolutiony'] != null)
        (int.tryParse('${firstFile['resolutiony']}') ?? 0) >= 2100
            ? '4K'
            : '${firstFile['resolutiony']}p',
      if (firstFile != null &&
          firstFile['video_codec'] is String &&
          (firstFile['video_codec'] as String).isNotEmpty)
        '${firstFile['video_codec']}'.toUpperCase(),
      if (firstFile != null &&
          firstFile['audio_codec'] is String &&
          (firstFile['audio_codec'] as String).isNotEmpty)
        '${firstFile['audio_codec']}'.toUpperCase(),
    ];

    final seasonRows = bySeason[season] ?? const <VideoRow>[];

    final epCards = seasonRows.map((row) {
      final file = _previewFile(row);
      final resolution = int.tryParse('${file?['resolutiony']}') ?? 0;
      return _EpisodeCardData(
        title: _episodeLabel(row),
        subtitle: [row['tagline'], row['summary']]
                .whereType<String>()
                .map((value) => value.trim())
                .where((value) => value.isNotEmpty)
                .firstOrNull ??
            '',
        duration: _formatDurationLabel(
            context, parseVideoDurationMs(file?['duration'])),
        badge: switch (resolution) {
          >= 2100 => '4K',
          > 0 => '${resolution}p',
          _ => '',
        },
        onTap: () {
          if (ModalRoute.of(context)?.isCurrent == true) {
            widget.choose(row);
          }
        },
      );
    }).toList();

    String primaryLabel;
    VoidCallback? onPrimary;
    if (series) {
      final recent = lastEpisode;
      final resume =
          recent != null && seasonRows.contains(recent) ? recent : null;
      final target = resume ?? seasonRows.firstOrNull;
      if (resume != null) {
        primaryLabel = '${context.tr("继续观看")} · ${_episodeLabel(resume)}';
      } else if (target != null) {
        final num = target['episode'] ?? 1;
        primaryLabel = en ? 'Play Ep $num' : '第 $num 集';
      } else {
        primaryLabel = en ? 'No playable files' : '暂无可播放文件';
      }
      onPrimary = target == null ? null : () => widget.choose(target);
    } else if (firstFile != null) {
      final media = videoItem(widget.lib, widget.kind, item, firstFile);
      final frac = widget.c.fraction(media);
      final resuming = frac > 0 && frac < .99;
      primaryLabel = context.tr(resuming ? '继续观看' : '播放');
      onPrimary = () {
        if (ModalRoute.of(context)?.isCurrent == true) {
          widget.choose(firstFile);
        }
      };
    } else {
      primaryLabel = en ? 'No playable files' : '暂无可播放文件';
      onPrimary = null;
    }

    final firstSize =
        firstFile == null ? null : int.tryParse('${firstFile['filesize']}');
    final videoInfoLine = firstFile == null
        ? ''
        : [
            if (firstFile['resolutiony'] != null)
              '${firstFile['resolutiony']}p',
            if (firstFile['video_codec'] is String)
              '${firstFile['video_codec']}'.toUpperCase(),
            if (firstFile['video_bitrate'] != null)
              '${firstFile['video_bitrate']} kbps',
          ].where((s) => s.isNotEmpty).join(' · ');
    final audioInfoLine = firstFile == null
        ? ''
        : [
            if (firstFile['audio_codec'] is String)
              '${firstFile['audio_codec']}'.toUpperCase(),
            if (firstFile['audio_channel'] != null)
              '${firstFile['audio_channel']} ch',
            if (firstFile['audio_bitrate'] != null)
              '${firstFile['audio_bitrate']} kbps',
          ].where((s) => s.isNotEmpty).join(' · ');

    return ListView(
      controller: scroll,
      padding:
          EdgeInsets.only(bottom: MediaQuery.paddingOf(context).bottom + 32),
      children: [
        _CinemaHeroHeader(
          title: title,
          subtitle: series
              ? _seasonLabel(context, season)
              : isEpisode
                  ? widget.lib.title
                  : null,
          seed: item['id'] is int ? item['id'] as int : title.hashCode,
          tag: series ? 'SERIES' : 'FILM',
          rating: rating,
          year: year,
          posterBytes: profile.poster,
          posterFuture: profile.poster == null ? posterFuture : null,
          splitPoster: series || isEpisode,
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: GlassLayout.gutter),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const SizedBox(height: 12),
              _CinemaMetaBlock(
                rating: series ? null : rating,
                metaLine: metaLine,
                badges: badges,
              ),
              const SizedBox(height: 16),
              _CinemaActionRow(
                primaryLabel: primaryLabel,
                onPrimary: onPrimary,
              ),
              if (!isEpisode) ...[
                const SizedBox(height: 8),
                Align(
                  alignment: Alignment.centerLeft,
                  child: _editButton(
                    context,
                    widget.c,
                    profile,
                    onlineKind: switch (widget.kind) {
                      VideoKind.movie => OnlineMediaKind.movie,
                      VideoKind.show => OnlineMediaKind.tv,
                      _ => null,
                    },
                    extractFrame: _extractFrame,
                  ),
                ),
              ],
              if (profile.summary.isNotEmpty) ...[
                const SizedBox(height: 12),
                _ExpandableSynopsis(profile.summary),
              ],
              if (widget.children.isEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 16),
                  child: Text(en ? 'No playable files' : '暂无可播放文件'),
                ),
              if (series && seasons.isNotEmpty) ...[
                const SizedBox(height: 16),
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      for (final s in seasons)
                        Padding(
                          padding: const EdgeInsets.only(right: 8),
                          child: ChoiceChip(
                            materialTapTargetSize: MaterialTapTargetSize.padded,
                            label: Text(_seasonLabel(context, s)),
                            selected: season == s,
                            showCheckmark: false,
                            onSelected: (_) {
                              if (scroll.hasClients) scroll.jumpTo(0);
                              widget.selectSeason(s);
                              setState(() => season = s);
                            },
                          ),
                        ),
                    ],
                  ),
                ),
                if (epCards.isNotEmpty)
                  _EpisodeShelf(
                    episodes: epCards,
                    totalCount: epCards.length,
                    onShowAll: epCards.length > 1
                        ? () => _showAllEpisodesSheet(context, epCards)
                        : null,
                  ),
              ],
              if (!series && widget.children.isNotEmpty) ...[
                Padding(
                  padding: const EdgeInsets.only(top: 22, bottom: 10),
                  child: Text(
                    widget.children.length > 1
                        ? context.tr('切换版本')
                        : context.tr('播放版本'),
                    style: Theme.of(context)
                        .textTheme
                        .titleMedium
                        ?.copyWith(fontWeight: FontWeight.w700),
                  ),
                ),
                GlassPanel(
                  radius: 18,
                  child: Column(
                    children: [
                      for (final (i, row) in widget.children.indexed) ...[
                        if (i > 0) const Divider(height: 1, indent: 56),
                        Builder(builder: (_) {
                          final media = videoItem(
                              widget.lib, widget.kind, widget.item, row);
                          final fraction = widget.c.fraction(media);
                          final resume = fraction > 0 && fraction < .99;
                          final format = _fileFormat(row);
                          return ListTile(
                            leading: Icon(
                              Icons.play_arrow_rounded,
                              color: Theme.of(context).colorScheme.primary,
                              size: 28,
                            ),
                            title: Text(
                              format.isEmpty ? context.tr('播放') : format,
                              style: const TextStyle(
                                fontWeight: FontWeight.w600,
                                fontFeatures: [FontFeature.tabularFigures()],
                              ),
                            ),
                            subtitle: Text(
                              resume
                                  ? '${en ? "Resume" : "继续观看"} ${(fraction * 100).floor()}%'
                                  : en
                                      ? 'Original quality'
                                      : '原画播放',
                            ),
                            trailing: const Icon(Icons.chevron_right),
                            onTap: () {
                              if (ModalRoute.of(context)?.isCurrent == true) {
                                widget.choose(row);
                              }
                            },
                          );
                        }),
                      ],
                    ],
                  ),
                ),
              ],
              _CastStrip(credits),
              if (firstFile != null) ...[
                _CinemaInfoCard(
                  title: context.tr('文件信息'),
                  fields: [
                    if (firstSize != null && firstSize > 0)
                      _InfoField(
                        context.tr('文件大小'),
                        _formatBytes(firstSize),
                      ),
                    _InfoField(context.tr('所属媒体库'), widget.lib.title),
                    if (durationText.isNotEmpty)
                      _InfoField(context.tr('时长'), durationText),
                  ],
                ),
                _CinemaInfoCard(
                  title: context.tr('视频信息'),
                  fields: [
                    if (videoInfoLine.isNotEmpty)
                      _InfoField(
                        context.tr('视频'),
                        videoInfoLine,
                        icon: Icons.videocam_outlined,
                      ),
                    if (audioInfoLine.isNotEmpty)
                      _InfoField(
                        context.tr('音频'),
                        audioInfoLine,
                        icon: Icons.graphic_eq_rounded,
                      ),
                  ],
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }
}
