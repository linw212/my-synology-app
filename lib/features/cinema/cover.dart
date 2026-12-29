part of 'page.dart';

class _VideoShelf extends StatefulWidget {
  const _VideoShelf(
      {super.key, required this.lib, required this.c, this.pauseMusic});
  final VideoLibrary lib;
  final CinemaCubit c;
  final VoidCallback? pauseMusic;
  @override
  State<_VideoShelf> createState() => _VideoShelfState();
}

class _VideoShelfState extends State<_VideoShelf> {
  late final page = widget.c.videoRequest(widget.lib,
      (vs) => vs.list(widget.lib.kind, library: widget.lib.id, limit: 24));

  void browse([VideoRow? initial]) {
    Navigator.push(
        context,
        MaterialPageRoute<void>(
            builder: (_) => BlocProvider.value(
                value: widget.c,
                child: _StationBrowser(widget.lib, widget.pauseMusic,
                    initial: initial))));
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<VideoPage>(
      future: page,
      builder: (context, snapshot) {
        final rows = snapshot.data?.rows;
        if (rows == null || rows.isEmpty) return const SizedBox.shrink();
        return Column(children: [
          ListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(widget.lib.title,
                  style: Theme.of(context).textTheme.titleMedium),
              trailing: const Icon(Icons.chevron_right),
              onTap: browse),
          SizedBox(
              height: 180 + MediaQuery.textScalerOf(context).scale(52),
              child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  cacheExtent: 0,
                  itemCount: rows.length,
                  separatorBuilder: (_, __) => const SizedBox(width: 12),
                  itemBuilder: (_, i) => _StationCover(
                      widget.c, widget.lib, rows[i], () => browse(rows[i]))))
        ]);
      });
}

class _StationCover extends StatefulWidget {
  const _StationCover(this.c, this.lib, this.row, this.tap,
      {this.expand = false});
  final CinemaCubit c;
  final VideoLibrary lib;
  final VideoRow row;
  final VoidCallback tap;
  final bool expand;
  @override
  State<_StationCover> createState() => _StationCoverState();
}

class _StationCoverState extends State<_StationCover> {
  late final int id = widget.row['id'];
  late final image = widget.c.stationCover(widget.lib, widget.row);

  @override
  Widget build(BuildContext context) {
    final profile = widget.c.stationProfile(widget.lib, widget.row);
    final title = profile.title;
    final year = profile.year;
    final hue =
        (title.runes.fold<int>(id, (a, b) => (a * 31 + b) % 360)).toDouble();
    final fallback = DecoratedBox(
        decoration: BoxDecoration(
            gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [
              HSLColor.fromAHSL(1, hue, .42, .38).toColor(),
              HSLColor.fromAHSL(1, (hue + 38) % 360, .45, .14).toColor()
            ])),
        child: Padding(
            padding: const EdgeInsets.all(12),
            child:
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(widget.lib.kind == VideoKind.movie ? 'FILM' : 'SERIES',
                  style: const TextStyle(
                      fontWeight: FontWeight.w600,
                      letterSpacing: 1.6,
                      fontSize: 10,
                      color: Colors.white70)),
              Expanded(
                child: Center(
                  child: Icon(
                    widget.lib.kind == VideoKind.movie
                        ? Icons.movie_outlined
                        : Icons.live_tv_outlined,
                    size: 38,
                    color: Colors.white.withValues(alpha: .72),
                  ),
                ),
              ),
            ])));
    final poster = ClipRRect(
        borderRadius: BorderRadius.circular(14),
        child: ExcludeSemantics(
            child: profile.poster != null
                ? Image.memory(profile.poster!,
                    fit: BoxFit.cover, errorBuilder: (_, __, ___) => fallback)
                : FutureBuilder<Uint8List?>(
                    future: image,
                    builder: (_, snapshot) {
                      final bytes = snapshot.data;
                      return bytes == null
                          ? fallback
                          : Image.memory(bytes,
                              cacheWidth: 372,
                              fit: BoxFit.cover,
                              errorBuilder: (_, __, ___) => fallback);
                    })));
    final card = InkWell(
        onTap: widget.tap,
        borderRadius: BorderRadius.circular(14),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          if (widget.expand)
            Expanded(child: SizedBox.expand(child: poster))
          else
            SizedBox(width: 124, height: 174, child: poster),
          const SizedBox(height: 6),
          Text(title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.titleSmall),
          if (year != null)
            Text('$year',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.bodySmall)
        ]));
    return widget.expand ? card : SizedBox(width: 124, child: card);
  }
}
