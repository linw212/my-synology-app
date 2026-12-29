part of 'page.dart';

class _RemoteSearch extends StatefulWidget {
  const _RemoteSearch(
      {required super.key,
      required this.c,
      required this.query,
      this.pauseMusic});
  final CinemaCubit c;
  final String query;
  final VoidCallback? pauseMusic;
  @override
  State<_RemoteSearch> createState() => _RemoteSearchState();
}

class _RemoteSearchState extends State<_RemoteSearch> {
  late final Timer timer;
  final hits = <(VideoKind, int), (VideoLibrary, VideoRow)>{};
  final offsets = <VideoKind, int>{};
  final busy = <VideoKind>{}, failed = <VideoKind>{};
  @override
  void initState() {
    super.initState();
    for (final lib in widget.c.videoLibraries) {
      if (lib.kind != VideoKind.recording) offsets[lib.kind] = 0;
    }
    timer = Timer(const Duration(milliseconds: 300), start);
  }

  @override
  void dispose() {
    timer.cancel();
    super.dispose();
  }

  void start() {
    for (final kind in offsets.keys.toList()) {
      unawaited(load(kind));
    }
  }

  Future<void> load(VideoKind kind) async {
    final c = widget.c;
    final libs = c.videoLibraries.where((l) => l.kind == kind).toList();
    if (libs.isEmpty || busy.contains(kind)) return;
    setState(() {
      busy.add(kind);
      failed.remove(kind);
    });
    try {
      final page = await c.videoRequest(
          libs.first,
          (vs) =>
              vs.search(kind, widget.query, offset: offsets[kind]!, limit: 12));
      for (final hit in page.rows) {
        if (!mounted) return;
        final id = hit['id'] as int;
        VideoRow row = hit;
        if (hit['library_id'] == null) {
          try {
            row = await c.videoRequest(libs.first, (vs) => vs.detail(kind, id));
          } on VideoStationError catch (e) {
            if (const {105, 407, 408}.contains(e.code)) continue;
            rethrow;
          }
        }
        if (!mounted) return;
        final lib = libs
            .where((l) => l.id.toString() == row['library_id'].toString())
            .firstOrNull;
        if (lib != null) hits[(kind, id)] = (lib, row);
      }
      if (page.more) {
        offsets[kind] = page.next;
      } else {
        offsets.remove(kind);
      }
    } catch (_) {
      failed.add(kind);
    } finally {
      if (mounted) setState(() => busy.remove(kind));
    }
  }

  @override
  Widget build(BuildContext context) {
    final en = context.english;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      const SizedBox(height: 16),
      Text('Video Station', style: Theme.of(context).textTheme.titleMedium),
      for (final (lib, row) in hits.values)
        ListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(widget.c.stationProfile(lib, row).title),
            subtitle: Text([
              lib.title,
              if (widget.c.stationProfile(lib, row).year case final int year)
                '$year'
            ].join(' · ')),
            trailing: const Icon(Icons.chevron_right),
            onTap: () {
              FocusScope.of(context).unfocus();
              Navigator.push(
                  context,
                  MaterialPageRoute<void>(
                      builder: (_) => BlocProvider.value(
                          value: widget.c,
                          child: _StationBrowser(lib, widget.pauseMusic,
                              fromSearch: true, initial: row))));
            }),
      if (busy.isNotEmpty) const LinearProgressIndicator(minHeight: 2),
      if (offsets.isEmpty && hits.isEmpty) Text(context.tr('暂无匹配影片')),
      for (final kind in offsets.keys)
        if (!busy.contains(kind) && !timer.isActive)
          TextButton(
              onPressed: () => load(kind),
              child: Text(
                  '${failed.contains(kind) ? context.tr("重试") : en ? "Load more" : "加载更多"} · ${kind.api}'))
    ]);
  }
}
