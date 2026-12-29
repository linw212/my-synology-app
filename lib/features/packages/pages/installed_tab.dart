part of 'packages_page.dart';

enum _Filter {
  installed('全部'),
  running('运行中'),
  stopped('已停止'),
  starred('常用'),
  updates('可更新'),
  pending('状态变更中'),
  unknown('状态未知');

  const _Filter(this.label);
  final String label;

  bool accepts(NasPackage item, PackageCubit cubit) => switch (this) {
        installed => true,
        running => item.status == PackageStatus.running,
        stopped => item.status == PackageStatus.stopped,
        pending => item.status == PackageStatus.pending,
        unknown => item.status == PackageStatus.unknown,
        starred => cubit.starred(item.id),
        updates => cubit.state.evidence(item) == UpdateEvidence.confirmed,
      };
}

enum _Sort {
  name('按名称'),
  status('按状态'),
  publisher('按发布者'),
  updates('更新优先');

  const _Sort(this.label);
  final String label;
}

extension _Installed on _PackagesPageState {
  int _compare(NasPackage a, NasPackage b, PackageCubit cubit) {
    if (cubit.starred(a.id) != cubit.starred(b.id)) {
      return cubit.starred(a.id) ? -1 : 1;
    }
    final order = switch (sort) {
      _Sort.name => 0,
      _Sort.status => a.status.index.compareTo(b.status.index),
      _Sort.publisher =>
        a.publisher.toLowerCase().compareTo(b.publisher.toLowerCase()),
      _Sort.updates =>
        cubit.state.evidence(a).index.compareTo(cubit.state.evidence(b).index),
    };
    if (order != 0) return order;
    final name = a.name.toLowerCase().compareTo(b.name.toLowerCase());
    return name != 0 ? name : a.id.compareTo(b.id);
  }

  Widget installedTab(PackageState s) {
    final list = s.list;
    if (list == null) {
      return s.error == null
          ? const Center(child: CircularProgressIndicator.adaptive())
          : NasProblem(message: s.error!, retry: cubit.load, fullPage: true);
    }
    final matches = list.items
        .where((p) => filter.accepts(p, cubit) && p.matches(tabs[1].query.text))
        .toList()
      ..sort((a, b) => _compare(a, b, cubit));
    final updates = matches
        .where((p) => s.evidence(p) == UpdateEvidence.confirmed)
        .toList();
    final others = matches
        .where((p) => s.evidence(p) != UpdateEvidence.confirmed)
        .toList();
    return Column(children: [
      strip({
        for (final f in [
          _Filter.installed,
          _Filter.updates,
          _Filter.running,
          _Filter.stopped,
          _Filter.starred,
          _Filter.pending,
          _Filter.unknown
        ])
          f.name: context.tr(f.label)
      }, filter.name, (v) => update(() => filter = _Filter.values.byName(v))),
      feed(
          1,
          [
            if (s.error != null)
              NasProblem(message: s.error!, retry: cubit.load),
            if (s.busy) const LinearProgressIndicator(),
            if (s.notice != null || s.operating != null)
              Semantics(
                  liveRegion: true,
                  child: Text(s.operating == null
                      ? context.tr(s.notice!)
                      : '${context.tr("正在核对套件状态")} · ${list.find(s.operating!)?.name ?? s.operating}')),
            if (!list.control) Text(context.tr('当前 DSM 未提供启停接口，仅可查看')),
            if (!list.complete ||
                s.catalog?.complete == false ||
                s.catalogError != null)
              Text(label('仅显示已核对项', 'Only verified results are shown')),
            if (updates.isNotEmpty)
              section(label('有可用更新', 'Updates available'), updates.length),
            for (final p in updates)
              Builder(builder: (_) => packageRow(s, p, s.entryFor(p))),
            if (others.isNotEmpty)
              section(
                  label('其他已安装', 'Other installed packages'), others.length),
            for (final p in others)
              Builder(builder: (_) => packageRow(s, p, s.entryFor(p))),
            if (matches.isEmpty) empty(list.items.isNotEmpty)
          ],
          cubit.load)
    ]);
  }

  bool canOpen(PackageState s, NasPackage p) =>
      s.error == null &&
      !s.busy &&
      p.status == PackageStatus.running &&
      canOpenPackage(context, p.id);
  bool guide(PackageState s, CatalogEntry? e) =>
      e != null &&
      s.list?.complete == true &&
      s.error == null &&
      !s.busy &&
      s.list!.find(e.id) == null &&
      s.catalog?.complete == true &&
      e.source != CatalogSource.unknown;
  String notes(NasPackage p, CatalogEntry? e) =>
      p.releaseNotes.isNotEmpty ? p.releaseNotes : e?.releaseNotes ?? '';

  Widget packageRow(PackageState s, NasPackage? p, CatalogEntry? e,
      {bool catalog = false}) {
    final id = p?.id ?? e!.id;
    final theme = Theme.of(context);
    final confirmed = p != null && s.evidence(p) == UpdateEvidence.confirmed;
    final newer = p != null && s.evidence(p) == UpdateEvidence.newer;
    final text = p == null ? '' : notes(p, e);
    final show = expanded.contains(id);
    final target = p == null ? '' : s.versionFor(p);
    final date = e?.releasedAt;
    void view() => details(id, entry: catalog ? e : null);
    VoidCallback? action = view;
    var title = context.tr('详情');
    if (s.error != null ||
        p != null &&
            (s.operating == id ||
                p.status == PackageStatus.pending ||
                p.status == PackageStatus.unknown)) {
      title = label('查看状态', 'Status');
      action = s.busy ? null : cubit.load;
    } else if (confirmed && text.isNotEmpty) {
      title = label('更新说明', 'Release notes');
      action = () => update(() {
            if (!expanded.remove(id)) expanded.add(id);
          });
    } else if (confirmed || newer) {
      title = label('查看版本', 'Version');
    } else if (p != null && canOpen(s, p)) {
      title = context.tr('打开');
      action = () => openPackageApp(context, id);
    } else if (guide(s, e)) {
      title = label('安装指引', 'Install guide');
    }
    final button = TextButton(
        style: TextButton.styleFrom(
            minimumSize: const Size(60, 32),
            padding: const EdgeInsets.symmetric(horizontal: 12),
            backgroundColor: theme.colorScheme.primary.withValues(alpha: .1),
            foregroundColor: confirmed
                ? (isNight(context)
                    ? const Color(0xff67edbb)
                    : const Color(0xff007052))
                : theme.colorScheme.primary),
        onPressed: action,
        child: Text(title));
    final star = cubit.starred(id);
    return InkWell(
        onTap: view,
        child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 10),
            child: LayoutBuilder(builder: (_, bounds) {
              final narrow = bounds.maxWidth < 295 ||
                  MediaQuery.textScalerOf(context).scale(15) > 18;
              return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(children: [
                      _PackageIcon(id, p?.icon ?? e?.icon),
                      const SizedBox(width: 12),
                      Expanded(
                          child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                            Text(p?.name ?? e!.name,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                    fontSize: 15, fontWeight: FontWeight.w600)),
                            const SizedBox(height: 4),
                            if (p != null) _Status(p.status),
                            if (p == null)
                              Text(
                                  [e!.publisher, e.version]
                                      .where((v) => v.isNotEmpty)
                                      .join(' · '),
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: theme.textTheme.bodySmall),
                            if (p != null && p.version.isNotEmpty)
                              Text(
                                  [
                                    p.version,
                                    if ((confirmed || newer) &&
                                        target.isNotEmpty)
                                      target
                                  ].join(' → '),
                                  style: theme.textTheme.bodySmall),
                            if (newer)
                              Text(label('发现较新版本', 'Newer version found'),
                                  style: theme.textTheme.bodySmall),
                            if (date != null)
                              Text(
                                  MaterialLocalizations.of(context)
                                      .formatShortDate(date),
                                  style: theme.textTheme.bodySmall)
                          ])),
                      if (!narrow) button
                    ]),
                    if (confirmed && text.isNotEmpty)
                      InkWell(
                          onTap: () => update(() {
                                if (!expanded.remove(id)) expanded.add(id);
                              }),
                          child: Padding(
                              padding: const EdgeInsets.only(top: 8),
                              child: Text(text,
                                  maxLines: show ? null : 2,
                                  overflow: show ? null : TextOverflow.ellipsis,
                                  style: theme.textTheme.bodySmall))),
                    if (confirmed && show)
                      Text(context.tr('请在 DSM 套件中心查看并安装更新。')),
                    if (narrow || !catalog)
                      Wrap(
                          alignment: WrapAlignment.end,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            if (narrow) button,
                            if (!catalog && p != null) ...[
                              IconButton(
                                  tooltip: context.tr(star ? '取消常用' : '加入常用'),
                                  onPressed: () => cubit.toggleStar(id),
                                  icon: Icon(
                                      star
                                          ? CupertinoIcons.star_fill
                                          : CupertinoIcons.star,
                                      size: 19)),
                              if (s.canChange(p))
                                PopupMenuButton<bool>(
                                    tooltip: context.tr('快捷操作'),
                                    icon: const Icon(
                                        CupertinoIcons.ellipsis_circle,
                                        size: 19),
                                    onSelected: (restart) =>
                                        _confirm(p, restart: restart),
                                    itemBuilder: (_) => [
                                          if (p.action == 'stop')
                                            PopupMenuItem(
                                                value: true,
                                                child:
                                                    Text(context.tr('重启套件'))),
                                          PopupMenuItem(
                                              value: false,
                                              child: Text(context.tr(
                                                  p.action == 'stop'
                                                      ? '停止套件'
                                                      : '启动套件')))
                                        ])
                            ]
                          ]),
                    const Divider(height: 1)
                  ]);
            })));
  }
}
