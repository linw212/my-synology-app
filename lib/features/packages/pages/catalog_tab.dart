part of 'packages_page.dart';

extension _Catalog on _PackagesPageState {
  String source(CatalogSource value) => switch (value) {
        CatalogSource.official => label('群晖官方', 'Synology'),
        CatalogSource.community => label('社区来源', 'Community'),
        CatalogSource.unknown => label('其他来源', 'Other sources')
      };

  Widget catalogTab(PackageState s) {
    final snapshot = s.catalog;
    if (s.catalogError != null) {
      return NasProblem(
          message: context.tr(s.catalogError!),
          retry: cubit.loadCatalog,
          fullPage: true);
    }
    if (snapshot == null) {
      return s.catalogLoading
          ? const Center(child: CircularProgressIndicator.adaptive())
          : const SizedBox.shrink();
    }
    final query = tabs[0].query.text;
    String group(CatalogEntry e) => e.category.isEmpty ? ' ' : e.category;
    final groups = {for (final e in snapshot.entries) group(e)};
    final active = groups.contains(category) ? category : '';
    final home = active.isEmpty && query.isEmpty;
    final matches = snapshot.entries
        .where(
            (e) => (active.isEmpty || group(e) == active) && e.matches(query))
        .toList();
    Widget row(CatalogEntry e) => Builder(builder: (_) {
          final item = s.list?.find(e.id);
          return packageRow(
              s, item != null && s.entryFor(item) == e ? item : null, e,
              catalog: true);
        });

    final latest = home ? snapshot.latest.take(4).toList() : <CatalogEntry>[];
    final targets = s.list?.items.where((p) => canOpen(s, p)).toList() ?? [];
    final primary = targets
        .where((p) =>
            ['ContainerManager', 'Docker'].contains(p.id) ||
            cubit.starred(p.id))
        .toList()
      ..sort((a, b) => (b.id == 'ContainerManager' ? 1 : 0)
          .compareTo(a.id == 'ContainerManager' ? 1 : 0));
    final small = targets
        .where((p) =>
            !primary.contains(p) &&
            ['SynologyPhotos', 'AudioStation', 'DownloadStation']
                .contains(p.id))
        .take(2);
    return Column(children: [
      strip({
        '': context.tr('全部'),
        for (final g in groups) g: g == ' ' ? label('其他', 'Other') : g
      }, active, (v) => update(() => category = v)),
      feed(
          0,
          [
            if (s.catalogLoading) const LinearProgressIndicator(),
            if (!snapshot.complete)
              Text(label('仅显示已核对项', 'Only verified results are shown')),
            if (home && primary.isNotEmpty)
              _Highlights(
                  key: const Key('package-banner'),
                  children: [for (final p in primary) shortcut(p, true)]),
            if (home && small.isNotEmpty)
              Row(children: [
                for (final p in small) Expanded(child: shortcut(p, false))
              ]),
            if (latest.isNotEmpty) ...[
              section(label('最新发布', 'Latest releases'), latest.length),
              for (final e in latest) row(e)
            ],
            for (final src in CatalogSource.values)
              if (matches.any((e) => e.source == src)) ...[
                section(
                    src == CatalogSource.unknown &&
                            matches.every((e) => e.source == src)
                        ? label('套件', 'Packages')
                        : source(src),
                    matches.where((e) => e.source == src).length),
                for (final e in matches)
                  if (e.source == src) row(e)
              ],
            if (matches.isEmpty) empty(snapshot.entries.isNotEmpty)
          ],
          cubit.loadCatalog)
    ]);
  }

  Widget shortcut(NasPackage p, bool main) => Padding(
      padding: const EdgeInsets.all(4),
      child: Material(
          borderRadius: BorderRadius.circular(20),
          color: main
              ? const Color(0xff125cba)
              : Theme.of(context).colorScheme.surface,
          child: InkWell(
              borderRadius: BorderRadius.circular(20),
              onTap: () => openPackageApp(context, p.id),
              child: Ink(
                  decoration: main
                      ? BoxDecoration(
                          borderRadius: BorderRadius.circular(20),
                          gradient: const LinearGradient(
                              begin: Alignment.bottomLeft,
                              end: Alignment.topRight,
                              colors: [
                                Color(0xff113e97),
                                Color(0xff086bce),
                                Color(0xff1682be)
                              ]))
                      : null,
                  padding: EdgeInsets.all(main ? 18 : 10),
                  child: Row(children: [
                    if (main) ...[
                      if (['ContainerManager', 'Docker'].contains(p.id))
                        const Icon(Icons.view_in_ar_rounded,
                            color: Colors.white, size: 58)
                      else
                        _PackageIcon(p.id, p.icon),
                      const SizedBox(width: 14)
                    ] else ...[
                      _PackageIcon(p.id, p.icon),
                      const SizedBox(width: 6)
                    ],
                    Expanded(
                        child: Text(p.name,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                                fontSize: main ? 20 : 13,
                                fontWeight: FontWeight.w600,
                                color: main ? Colors.white : null)))
                  ])))));
}

class _Highlights extends StatefulWidget {
  const _Highlights({super.key, required this.children});
  final List<Widget> children;
  @override
  State<_Highlights> createState() => _HighlightsState();
}

class _HighlightsState extends State<_Highlights> {
  int page = 0;
  @override
  Widget build(BuildContext context) {
    return SizedBox(
        height: 132,
        child: Stack(fit: StackFit.expand, children: [
          PageView(
              onPageChanged: (i) => setState(() => page = i),
              children: widget.children),
          if (widget.children.length > 1)
            Positioned(
                bottom: 16,
                left: 0,
                right: 0,
                child: IgnorePointer(
                    child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                      for (var i = 0; i < widget.children.length; i++)
                        AnimatedContainer(
                            duration: glassMotion(context),
                            height: 5,
                            width: i == page ? 15 : 5,
                            margin: const EdgeInsets.symmetric(horizontal: 3),
                            decoration: BoxDecoration(
                                color:
                                    page == i ? Colors.white : Colors.white54,
                                borderRadius: BorderRadius.circular(3)))
                    ])))
        ]));
  }
}
