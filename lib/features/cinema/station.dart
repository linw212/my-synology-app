part of 'page.dart';

class _StationSection extends StatelessWidget {
  const _StationSection(this.c, this.pauseMusic, {this.previews = false});
  final bool previews;
  final CinemaCubit c;
  final VoidCallback? pauseMusic;
  @override
  Widget build(BuildContext context) {
    final en = context.english;
    final status = switch (c.videoAccess) {
      VideoAccess.idle => null,
      VideoAccess.loading => en ? 'Finding libraries…' : '正在查找媒体库…',
      VideoAccess.unavailable =>
        en ? 'Not installed or unsupported' : '未安装或版本不兼容',
      VideoAccess.denied => en ? 'Permission required' : '当前账号无访问权限',
      VideoAccess.failed => en ? 'Unable to load libraries' : '无法连接或读取媒体库',
      VideoAccess.ready => en ? 'No visible libraries' : '暂无可见媒体库'
    };
    if (status == null) return const SizedBox.shrink();
    if (c.videoLibraries.isEmpty) {
      return ListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('Video Station'),
          subtitle: Text(status),
          trailing: c.videoAccess == VideoAccess.loading
              ? const SizedBox.square(
                  dimension: 20,
                  child: CircularProgressIndicator(strokeWidth: 2))
              : IconButton(
                  tooltip: context.tr('重试'),
                  onPressed: c.discoverVideo,
                  icon: const Icon(Icons.refresh)));
    }
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Padding(
          padding: const EdgeInsets.symmetric(vertical: 12),
          child: Text('Video Station',
              style: Theme.of(context).textTheme.titleLarge)),
      SizedBox(
          height: 54 + MediaQuery.textScalerOf(context).scale(52),
          child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: c.videoLibraries.length,
              separatorBuilder: (_, __) => const SizedBox(width: 10),
              itemBuilder: (_, i) {
                final lib = c.videoLibraries[i];
                final (icon, color) = switch (lib.kind) {
                  VideoKind.movie => (
                      Icons.movie_outlined,
                      const Color(0xff527ab8)
                    ),
                  VideoKind.home => (
                      Icons.home_outlined,
                      const Color(0xff278676)
                    ),
                  VideoKind.recording => (
                      Icons.fiber_manual_record_outlined,
                      const Color(0xffc36048)
                    ),
                  _ => (Icons.live_tv, const Color(0xff8968b5))
                };
                return SizedBox(
                    width: 134,
                    child: GlassPanel(
                        radius: 18,
                        padding: const EdgeInsets.all(14),
                        onTap: () => Navigator.push(
                            context,
                            MaterialPageRoute<void>(
                                builder: (_) => BlocProvider.value(
                                    value: c,
                                    child: _StationBrowser(lib, pauseMusic)))),
                        child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Icon(icon, color: color, size: 26),
                              Text(lib.title,
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: Theme.of(context).textTheme.titleSmall)
                            ])));
              })),
      if (previews)
        for (final kind in [VideoKind.movie, VideoKind.show])
          if (c.videoLibraries.where((l) => l.kind == kind).firstOrNull
              case final VideoLibrary lib)
            _VideoShelf(
                key: ObjectKey(lib), lib: lib, c: c, pauseMusic: pauseMusic)
    ]);
  }
}

class _StationBrowser extends StatefulWidget {
  const _StationBrowser(this.library, this.pauseMusic,
      {this.initial, this.fromSearch = false});
  final bool fromSearch;
  final VideoRow? initial;
  final VideoLibrary library;
  final VoidCallback? pauseMusic;
  @override
  State<_StationBrowser> createState() => _StationBrowserState();
}

class _StationBrowserState extends State<_StationBrowser> {
  late final c = context.read<CinemaCubit>();
  VideoLibrary? current;
  VideoLibrary? get activeLibrary =>
      c.videoLibraries.where((l) => l.key == widget.library.key).firstOrNull;
  @override
  void initState() {
    super.initState();
    final initial = widget.initial;
    if (initial != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted &&
            activeLibrary != null &&
            ModalRoute.of(context)?.isCurrent == true) {
          showDetail(activeLibrary!, initial).then((_) {
            if (mounted &&
                widget.fromSearch &&
                ModalRoute.of(context)?.isCurrent == true) {
              Navigator.pop(context);
            }
          });
        }
      });
    }
  }

  final rows = <VideoRow>[];
  bool busy = false, more = true, failed = false;
  int offset = 0;
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final lib = context
        .watch<CinemaCubit>()
        .videoLibraries
        .where((l) => l.key == widget.library.key)
        .firstOrNull;
    if (lib == current) return;
    current = lib;
    rows.clear();
    offset = 0;
    more = true;
    busy = failed = false;
    if (lib != null) unawaited(load());
  }

  Future<void> load() async {
    final lib = current;
    if (lib == null || busy || !more) return;
    setState(() {
      busy = true;
      failed = false;
    });
    try {
      final page = await c.videoRequest(
          lib,
          (vs) =>
              vs.list(lib.kind, library: lib.id, limit: 24, offset: offset));
      if (!mounted || current != lib) return;
      rows.addAll(page.rows);
      offset = page.next;
      more = page.more;
    } catch (_) {
      if (current == lib) failed = true;
    } finally {
      if (mounted && current == lib) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final lib = current;
    final en = context.english;
    return GlassScaffold(
        appBar: GlassBar(title: Text(lib?.title ?? 'Video Station')),
        body: SafeArea(
            child: lib == null
                ? Center(
                    child: c.videoAccess == VideoAccess.loading
                        ? const CircularProgressIndicator()
                        : TextButton(
                            onPressed: c.discoverVideo,
                            child: Text(context.tr('重试'))))
                : CustomScrollView(
                    slivers: [
                      if (rows.isNotEmpty)
                        SliverPadding(
                          padding: const EdgeInsets.fromLTRB(
                            GlassLayout.gutter,
                            12,
                            GlassLayout.gutter,
                            12,
                          ),
                          sliver: SliverGrid.builder(
                            gridDelegate:
                                const SliverGridDelegateWithMaxCrossAxisExtent(
                              maxCrossAxisExtent: 148,
                              childAspectRatio: 0.56,
                              crossAxisSpacing: 12,
                              mainAxisSpacing: 16,
                            ),
                            itemCount: rows.length,
                            itemBuilder: (context, i) {
                              final row = rows[i];
                              return _StationCover(
                                c,
                                lib,
                                row,
                                lib.kind == VideoKind.recording
                                    ? () {}
                                    : () => showDetail(lib, row),
                                expand: true,
                              );
                            },
                          ),
                        ),
                      SliverToBoxAdapter(
                        child: Padding(
                          padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
                          child: busy
                              ? const Center(child: CircularProgressIndicator())
                              : (failed || more)
                                  ? Center(
                                      child: TextButton(
                                        onPressed: load,
                                        child: Text(failed
                                            ? context.tr('重试')
                                            : en
                                                ? 'Load more'
                                                : '加载更多'),
                                      ),
                                    )
                                  : Center(
                                      child: Text(rows.isEmpty
                                          ? (en
                                              ? 'This library is empty'
                                              : '此媒体库暂无影片')
                                          : ''),
                                    ),
                        ),
                      ),
                    ],
                  )));
  }

  Future<void> play(VideoLibrary lib, VideoKind kind, VideoRow item,
      VideoRow file, List<VideoRow> queue) async {
    final fid = file['id'] as int;
    final id = item['id'] as int;
    final media = videoItem(lib, kind, item, file);
    final index = queue.indexWhere((e) => e['id'] == id);
    final next =
        index >= 0 && index + 1 < queue.length ? queue[index + 1] : null;
    bool advance = false;
    await Navigator.push(
        context,
        MaterialPageRoute<void>(
            builder: (_) => CinemaPlayer(
                  title: media.title,
                  beforePlay: widget.pauseMusic,
                  openQuality: (quality) async {
                    if (!await c.videoAllowed(lib, kind, id, fid)) {
                      throw const VideoStationError('permission');
                    }
                    if (!mounted || c.isClosed) {
                      throw const VideoStationError('expired');
                    }
                    return c.openVideo(fid, quality: quality);
                  },
                  qualities: c.videoTranscodeSupported
                      ? VideoQuality.values
                      : const [],
                  listCastDevices:
                      c.videoRendererAllowed && c.videoCastSupported
                          ? c.castDevices
                          : null,
                  listSubtitles: () => c.subtitleOptions(fid),
                  readSubtitle: (track) => c.subtitleData(fid, track),
                  nextTitle: next == null ? null : _episodeLabel(next),
                  autoNext: c.autoNext,
                  onNext: next == null
                      ? null
                      : () {
                          advance = true;
                        },
                  startMs: mergeResumePosition(
                    localMs: c.position(media),
                    localCompleted: c.fraction(media) >= .99,
                    remoteMs: remotePositionMs(file),
                    durationMs: parseVideoDurationMs(file['duration']),
                    useRemote: c.syncRemoteProgress,
                  ),
                  onProgress: (ms, d) => c.progress(media, ms, d),
                  revalidate: () => c.videoAllowed(lib, kind, id, fid),
                )));
    if (!advance && !c.isClosed) unawaited(c.restoreVideo());
    if (!mounted || !advance || next == null || c.isClosed) return;
    if (c.videoAccess == VideoAccess.loading) {
      await c.stream.firstWhere((_) => c.videoAccess != VideoAccess.loading,
          orElse: () => c.state);
    }
    if (!mounted || c.isClosed) return;
    final rebound = activeLibrary;
    if (rebound == null) return;
    try {
      final detail = await c.videoRequest(
          rebound, (vs) => vs.detail(VideoKind.episode, next['id']));
      if (!mounted || activeLibrary != rebound) return;
      if (detail['tvshow_id'].toString() != item['tvshow_id'].toString() ||
          detail['library_id'].toString() != rebound.id.toString()) {
        throw const VideoStationError('episode mismatch');
      }
      final files = VideoStation.files(detail);
      if (files.length == 1) {
        await play(rebound, VideoKind.episode, detail, files.single, queue);
      } else {
        showDetail(rebound, next, type: VideoKind.episode, queue: queue);
      }
    } catch (_) {
      if (mounted && activeLibrary == rebound) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            content: Text(
                context.english ? 'Unable to open next episode' : '无法打开下一集')));
      }
    }
  }

  Future<void> showDetail(VideoLibrary lib, VideoRow row,
      {VideoKind? type, List<VideoRow> queue = const []}) {
    final kind = type ?? lib.kind;
    VideoLibrary? bound;
    int? selectedSeason;
    Future<(VideoRow, List<VideoRow>)>? request;
    Future<(VideoRow, List<VideoRow>)> loadDetails(VideoLibrary lib) =>
        c.videoRequest(lib, (vs) async {
          final item = await vs.detail(kind, row['id']);
          if (int.tryParse('${item['library_id']}') != lib.id ||
              (kind == VideoKind.episode &&
                  item['tvshow_id'].toString() !=
                      row['tvshow_id'].toString())) {
            throw const VideoStationError('library mismatch');
          }
          final children = kind == VideoKind.show
              ? await vs.episodes(item['id'])
              : VideoStation.files(item);
          return (item, children);
        });
    return Navigator.push<void>(
        context,
        MaterialPageRoute<void>(
            builder: (ctx) => GlassScaffold(
                  body: Stack(children: [
                    BlocBuilder<CinemaCubit, int>(
                        bloc: c,
                        builder: (ctx, _) {
                          final lib = activeLibrary;
                          if (lib == null) {
                            if (c.videoAccess == VideoAccess.loading) {
                              return const Center(
                                  child: CircularProgressIndicator());
                            }
                            return Center(
                                child: CloseButton(
                                    onPressed: () => Navigator.pop(ctx)));
                          }
                          if (bound != lib) {
                            bound = lib;
                            request = loadDetails(lib);
                          }
                          return FutureBuilder<(VideoRow, List<VideoRow>)>(
                              key: ObjectKey(lib),
                              future: request,
                              builder: (ctx, snapshot) {
                                if (snapshot.hasError) {
                                  return SafeArea(
                                      child: Center(
                                          child: ListTile(
                                              title: Text(ctx.english
                                                  ? 'Unable to load details'
                                                  : '无法读取影片详情'),
                                              trailing: const CloseButton())));
                                }
                                if (!snapshot.hasData) {
                                  return const Center(
                                      child: CircularProgressIndicator());
                                }
                                final (item, children) = snapshot.requireData;
                                return _StationDetails(
                                    c, lib, kind, item, children, (child) {
                                  if (activeLibrary != lib) return;
                                  if (kind == VideoKind.show) {
                                    showDetail(lib, child,
                                        type: VideoKind.episode,
                                        queue: children);
                                  } else {
                                    Navigator.pop(ctx);
                                    play(lib, kind, item, child, queue);
                                  }
                                }, selectedSeason,
                                    (season) => selectedSeason = season,
                                    key: ValueKey((lib, item, children)));
                              });
                        }),
                    Positioned(
                        top: MediaQuery.paddingOf(ctx).top + 8,
                        left: GlassLayout.gutter,
                        child: GlassPanel(
                            blur: true,
                            radius: 24,
                            child: BackButton(
                                onPressed: () => Navigator.pop(ctx)))),
                  ]),
                )));
  }
}

Widget _resumeTile(
    BuildContext context, CinemaCubit c, VideoResume v, VoidCallback? pause) {
  final fraction = c.fraction(v.media);
  final theme = Theme.of(context);
  final pct = (fraction * 100).floor();
  return GlassPanel(
      radius: 16,
      margin: const EdgeInsets.only(top: 10),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      onTap: () => Navigator.push(
          context,
          MaterialPageRoute<void>(
              builder: (_) => BlocProvider.value(
                  value: c,
                  child: _StationBrowser(v.lib, pause,
                      initial: {'id': v.root}, fromSearch: true)))),
      child: Row(children: [
        GlassGlyph(Icons.play_arrow_rounded, theme.colorScheme.primary,
            size: 40),
        const SizedBox(width: 12),
        Expanded(
            child:
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(
              v.lib.kind == VideoKind.show
                  ? _episodeLabel(v.row)
                  : c.stationProfile(v.lib, v.row).title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.titleSmall
                  ?.copyWith(fontWeight: FontWeight.w600)),
          const SizedBox(height: 4),
          Text('${v.lib.title} · $pct%',
              style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                  fontFeatures: const [FontFeature.tabularFigures()])),
          const SizedBox(height: 6),
          ClipRRect(
              borderRadius: BorderRadius.circular(2),
              child: LinearProgressIndicator(
                  value: fraction.clamp(0.0, 1.0), minHeight: 3))
        ])),
        const SizedBox(width: 8),
        const Icon(Icons.chevron_right, size: 18)
      ]));
}

String _collectionLabel(BuildContext context, VideoRow col) {
  final title = col['title']?.toString().trim() ?? '';
  if (title.isNotEmpty) return title;
  final id = col['id'];
  if (id == -1) return context.english ? 'Favorites' : '收藏夹';
  if (id == -2) return context.english ? 'Watchlist' : '待看列表';
  return context.english ? 'Collection #$id' : '片单 #$id';
}

class _StationCollectionBrowser extends StatefulWidget {
  const _StationCollectionBrowser(this.c, this.collection, this.pauseMusic);
  final CinemaCubit c;
  final VideoRow collection;
  final VoidCallback? pauseMusic;
  @override
  State<_StationCollectionBrowser> createState() =>
      _StationCollectionBrowserState();
}

class _StationCollectionBrowserState extends State<_StationCollectionBrowser> {
  final items = <(VideoLibrary, VideoRow)>[];
  bool busy = false, more = true, failed = false;
  int offset = 0;

  int? get _collectionId => int.tryParse('${widget.collection['id']}');

  @override
  void initState() {
    super.initState();
    unawaited(load());
  }

  VideoKind? _kindOf(VideoRow row) {
    final type = row['type']?.toString();
    if (type == null) return null;
    return VideoKind.values
        .where((k) => k != VideoKind.episode && k.type == type)
        .firstOrNull;
  }

  Future<void> load() async {
    final id = _collectionId;
    final c = widget.c;
    if (id == null || busy || !more || c.videoLibraries.isEmpty) {
      if (id == null || c.videoLibraries.isEmpty) {
        setState(() {
          more = false;
          failed = id == null;
        });
      }
      return;
    }
    setState(() {
      busy = true;
      failed = false;
    });
    final snapshotLibs = c.videoLibraries;
    try {
      final page = await c.videoRequest(
        snapshotLibs.first,
        (vs) => vs.collectionVideos(id, offset: offset, limit: 24),
      );
      if (!mounted) return;
      for (final raw in page.rows) {
        if (!mounted) return;
        final kind = _kindOf(raw) ?? VideoKind.movie;
        final itemId = raw['id'] as int;
        VideoRow row = raw;
        if (row['library_id'] == null) {
          if (kind == VideoKind.recording) continue;
          try {
            row = await c.videoRequest(
                snapshotLibs.first, (vs) => vs.detail(kind, itemId));
          } on VideoStationError catch (e) {
            if (const {105, 407, 408}.contains(e.code)) continue;
            rethrow;
          }
        }
        if (!mounted) return;
        final lib = c.videoLibraries
            .where((l) =>
                l.kind == kind && l.id.toString() == '${row['library_id']}')
            .firstOrNull;
        if (lib != null) items.add((lib, row));
      }
      offset = page.next;
      more = page.more;
    } catch (_) {
      failed = true;
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final en = context.english;
    return GlassScaffold(
      appBar:
          GlassBar(title: Text(_collectionLabel(context, widget.collection))),
      body: SafeArea(
        child: ListView.builder(
          padding: const EdgeInsets.all(16),
          itemCount: items.length + 1,
          itemBuilder: (context, i) {
            if (i == items.length) {
              if (busy) {
                return const Center(child: CircularProgressIndicator());
              }
              if (failed || more) {
                return Center(
                  child: TextButton(
                    onPressed: load,
                    child: Text(failed
                        ? context.tr('重试')
                        : en
                            ? 'Load more'
                            : '加载更多'),
                  ),
                );
              }
              return Center(
                child: Text(items.isEmpty
                    ? (en ? 'This collection is empty' : '此片单暂无影片')
                    : ''),
              );
            }
            final (lib, row) = items[i];
            final profile = widget.c.stationProfile(lib, row);
            return ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.movie_outlined),
              title: Text(profile.title),
              subtitle: Text([
                lib.title,
                if (profile.year case final int year) '$year',
              ].join(' · ')),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => Navigator.push(
                context,
                MaterialPageRoute<void>(
                  builder: (_) => BlocProvider.value(
                    value: widget.c,
                    child: _StationBrowser(lib, widget.pauseMusic,
                        initial: row, fromSearch: true),
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}
