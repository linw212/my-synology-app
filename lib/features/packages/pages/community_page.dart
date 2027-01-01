part of 'packages_page.dart';

class _CommunityPage extends StatefulWidget {
  const _CommunityPage();
  @override
  State<_CommunityPage> createState() => _CommunityPageState();
}

class _CommunityPageState extends State<_CommunityPage> {
  final _search = TextEditingController();
  String query = '';

  String _label(BuildContext context, String zh, String en) =>
      context.english ? en : zh;

  void _clearSearch() {
    _search.clear();
    setState(() => query = '');
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final browser = context.read<CommunityBrowser>();
    return BlocBuilder<CommunityBrowser, CommunityState>(
        builder: (context, state) {
      final rows = state.entries.where((e) => e.matches(query)).toList();
      return GlassScaffold(
          appBar: GlassBar(
              title: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(_label(context, '社区套件', 'Community packages'))),
              actions: [
                IconButton(
                    tooltip: context.tr('刷新'),
                    onPressed: state.loading ? null : browser.load,
                    icon: const Icon(CupertinoIcons.arrow_clockwise))
              ]),
          body: SafeArea(
              top: false,
              child: Center(
                  child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 880),
                      child: Column(children: [
                        Padding(
                            padding: GlassLayout.list,
                            child: TextField(
                                controller: _search,
                                onChanged: (value) =>
                                    setState(() => query = value.trim()),
                                decoration: InputDecoration(
                                    prefixIcon:
                                        const Icon(CupertinoIcons.search),
                                    suffixIcon: query.isEmpty
                                        ? null
                                        : IconButton(
                                            tooltip: context.tr('清空'),
                                            onPressed: _clearSearch,
                                            icon: const Icon(CupertinoIcons
                                                .xmark_circle_fill)),
                                    hintText: _label(context, '搜索名称、标识或发布者',
                                        'Search name, ID or publisher')))),
                        Expanded(
                            child: state.loading
                                ? const Center(
                                    child: CircularProgressIndicator.adaptive())
                                : state.error != null
                                    ? NasProblem(
                                        message: context.tr(state.error!),
                                        retry: browser.load,
                                        fullPage: true)
                                    : RefreshIndicator.adaptive(
                                        onRefresh: browser.load,
                                        child: rows.isEmpty
                                            ? ListView(
                                                physics:
                                                    const AlwaysScrollableScrollPhysics(),
                                                padding: GlassLayout.page,
                                                children: [
                                                  const SizedBox(height: 36),
                                                  Icon(CupertinoIcons.cube_box,
                                                      size: 48,
                                                      color: Theme.of(context)
                                                          .colorScheme
                                                          .outline
                                                          .withValues(
                                                              alpha: .52)),
                                                  const SizedBox(height: 12),
                                                  Text(
                                                      query.isEmpty
                                                          ? _label(
                                                              context,
                                                              '没有可见的社区套件，请在 DSM 中核对套件来源。',
                                                              'No community packages available. Check package sources in DSM.')
                                                          : _label(
                                                              context,
                                                              '没有匹配的套件',
                                                              'No matching packages'),
                                                      textAlign:
                                                          TextAlign.center,
                                                      style: Theme.of(context)
                                                          .textTheme
                                                          .bodyMedium
                                                          ?.copyWith(
                                                              color: Theme.of(
                                                                      context)
                                                                  .colorScheme
                                                                  .onSurfaceVariant)),
                                                  if (query.isNotEmpty)
                                                    Center(
                                                        child: TextButton(
                                                            onPressed:
                                                                _clearSearch,
                                                            child: Text(context
                                                                .tr('清除筛选')))),
                                                ],
                                              )
                                            : ListView.builder(
                                                key: ValueKey(query),
                                                physics:
                                                    const AlwaysScrollableScrollPhysics(),
                                                padding: GlassLayout.list,
                                                keyboardDismissBehavior:
                                                    ScrollViewKeyboardDismissBehavior
                                                        .onDrag,
                                                itemCount: rows.length,
                                                itemBuilder: (context, i) =>
                                                    _row(rows[i],
                                                        browser.repository))))
                      ])))));
    });
  }

  Widget _row(CatalogEntry entry, PackageRepository repo) {
    final theme = Theme.of(context);
    final path = entry.iconPath;
    final bytes = entry.icon ??
        (path == null ? null : repo.cachedIcon(path)) ??
        repo.cachedCatalogThumb(entry);
    final fields = <(String, String)>[
      (context.tr('套件标识'), entry.id),
      (
        _label(context, '来源', 'Source'),
        [
          _label(context, '社区来源', 'Community'),
          if (entry.sourceId.isNotEmpty) entry.sourceId
        ].join(' · ')
      ),
      if (entry.categories.isNotEmpty)
        (_label(context, '分类', 'Categories'), entry.categories.join(' · ')),
      if (entry.dependencies.isNotEmpty)
        (context.tr('关联套件'), entry.dependencies.join(' · ')),
      if (entry.description.isNotEmpty) (context.tr('说明'), entry.description),
      if (entry.releaseNotes.isNotEmpty)
        (_label(context, '更新说明', 'Release notes'), entry.releaseNotes),
    ];
    return GlassPanel(
        radius: 18,
        margin: GlassLayout.row,
        child: Theme(
            data: theme.copyWith(dividerColor: Colors.transparent),
            child: ExpansionTile(
                key: ObjectKey(entry),
                leading: _PackageIcon(
                    entry.id,
                    bytes,
                    [
                      if (path != null) () => repo.loadIcon(path),
                      () => repo.loadCatalogThumb(entry)
                    ],
                    entry.category,
                    40),
                title: Text(entry.name,
                    maxLines: 2, overflow: TextOverflow.ellipsis),
                subtitle: Text(
                    [entry.publisher, entry.version]
                        .where((s) => s.isNotEmpty)
                        .join(' · '),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis),
                expandedCrossAxisAlignment: CrossAxisAlignment.start,
                childrenPadding: const EdgeInsets.fromLTRB(18, 0, 18, 16),
                children: [
                  for (final (key, value) in fields)
                    Padding(
                        padding: const EdgeInsets.only(top: 8),
                        child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(key,
                                  style: theme.textTheme.bodySmall?.copyWith(
                                      color:
                                          theme.colorScheme.onSurfaceVariant)),
                              Text(value, style: theme.textTheme.bodyMedium),
                            ])),
                  Padding(
                      padding: const EdgeInsets.only(top: 10),
                      child: Text(
                          _label(context, '社区套件仅支持只读浏览，请前往 DSM 套件中心管理。',
                              'Read-only here. Manage community packages in DSM Package Center.'),
                          style: theme.textTheme.bodySmall?.copyWith(
                              color: theme.colorScheme.onSurfaceVariant))),
                ])));
  }
}
