part of 'docker_page.dart';

void _openDockerRegistry(BuildContext context) {
  final cubit = context.read<DockerCubit>();
  Navigator.push(
    context,
    MaterialPageRoute(
      settings: const RouteSettings(name: '/docker/registries'),
      builder: (_) => BlocProvider.value(
        value: cubit,
        child: const _DockerRegistryPage(),
      ),
    ),
  );
}

class _DockerRegistryPage extends StatefulWidget {
  const _DockerRegistryPage();

  @override
  State<_DockerRegistryPage> createState() => _DockerRegistryPageState();
}

class _DockerRegistryPageState extends State<_DockerRegistryPage> {
  late final cubit = context.read<DockerCubit>();
  DockerRegistrySession? _session;
  final _search = TextEditingController();
  int _listSeq = 0;
  int _searchSeq = 0;

  List<DockerRegistry> _registries = const [];
  DockerStatus _listStatus = DockerStatus.loading;

  bool _hasSearched = false;
  String _searchQuery = '';
  List<DockerRegistryResult> _results = const [];
  DockerStatus _searchStatus = DockerStatus.idle;
  bool _remoteError = false;

  @override
  void initState() {
    super.initState();
    _session = cubit.repository.openRegistry();
    _loadRegistries(notify: false);
  }

  @override
  void dispose() {
    _session?.close();
    _search.dispose();
    super.dispose();
  }

  void _invalidate(DockerState state) {
    _listSeq++;
    _searchSeq++;
    _session?.close();
    _session = null;
    _registries = const [];
    _results = const [];
    _remoteError = false;
    final nextStatus = state.containersStatus == DockerStatus.expired ||
            state.projectsStatus == DockerStatus.expired
        ? DockerStatus.expired
        : state.containersStatus == DockerStatus.denied
            ? DockerStatus.denied
            : DockerStatus.idle;
    _listStatus = nextStatus;
    _searchStatus = _hasSearched ? nextStatus : DockerStatus.idle;
  }

  Future<void> _loadRegistries({bool notify = true}) async {
    if (cubit.isClosed || !_canReadLists(cubit.state)) {
      if (notify) {
        setState(() => _invalidate(cubit.state));
      } else {
        _invalidate(cubit.state);
      }
      return;
    }
    final session = _session ??= cubit.repository.openRegistry();
    final seq = ++_listSeq;
    if (notify) {
      setState(() {
        _registries = const [];
        _listStatus = DockerStatus.loading;
      });
    } else {
      _registries = const [];
      _listStatus = DockerStatus.loading;
    }
    try {
      final snapshot = await session.loadRegistries();
      if (!mounted ||
          seq != _listSeq ||
          cubit.isClosed ||
          !_canReadLists(cubit.state)) {
        return;
      }
      setState(() {
        _registries = snapshot.registries;
        _listStatus = DockerStatus.ready;
      });
    } catch (e) {
      if (!mounted || seq != _listSeq || cubit.isClosed) return;
      final failure = session.failure(e);
      setState(() {
        _registries = const [];
        _listStatus = failure;
      });
      if (failure == DockerStatus.expired) cubit.reportSessionError(e);
    }
  }

  Future<void> _runSearch([String? overrideQuery]) async {
    FocusScope.of(context).unfocus();
    final query = (overrideQuery ?? _search.text).trim();
    if (query.isEmpty) return;
    if (cubit.isClosed || !_canReadLists(cubit.state)) {
      setState(() => _invalidate(cubit.state));
      return;
    }
    final session = _session ??= cubit.repository.openRegistry();
    final seq = ++_searchSeq;
    setState(() {
      _hasSearched = true;
      _searchQuery = query;
      _results = const [];
      _remoteError = false;
      _searchStatus = DockerStatus.loading;
    });
    try {
      final rows = await session.search(query);
      if (!mounted ||
          seq != _searchSeq ||
          cubit.isClosed ||
          !_canReadLists(cubit.state)) {
        return;
      }
      setState(() {
        _results = rows;
        _searchStatus = DockerStatus.ready;
      });
    } on DockerRegistryRemoteException {
      if (!mounted || seq != _searchSeq || cubit.isClosed) return;
      setState(() {
        _results = const [];
        _remoteError = true;
        _searchStatus = DockerStatus.failed;
      });
    } catch (e) {
      if (!mounted || seq != _searchSeq || cubit.isClosed) return;
      final failure = session.failure(e);
      setState(() {
        _results = const [];
        _remoteError = false;
        _searchStatus = failure;
      });
      if (failure == DockerStatus.expired) cubit.reportSessionError(e);
    }
  }

  void _clearSearch() {
    FocusScope.of(context).unfocus();
    _searchSeq++;
    _session?.cancelSearch();
    _search.clear();
    setState(() {
      _hasSearched = false;
      _searchQuery = '';
      _results = const [];
      _remoteError = false;
      _searchStatus = DockerStatus.idle;
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final canRead = _canReadLists(cubit.state);
    return BlocListener<DockerCubit, DockerState>(
      listener: (_, s) {
        if (!_canReadLists(s)) setState(() => _invalidate(s));
      },
      child: GlassScaffold(
        appBar: GlassBar(
          title: FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(context.textFor('镜像仓库', 'Registries')),
          ),
          actions: [
            IconButton(
              tooltip: context.tr('刷新'),
              icon: const Icon(CupertinoIcons.arrow_clockwise),
              onPressed: _listStatus == DockerStatus.loading || !canRead
                  ? null
                  : _loadRegistries,
            ),
          ],
        ),
        body: SafeArea(
          top: false,
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 880),
              child: RefreshIndicator.adaptive(
                onRefresh: _loadRegistries,
                child: ListView(
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: GlassLayout.list,
                  keyboardDismissBehavior:
                      ScrollViewKeyboardDismissBehavior.onDrag,
                  children: [
                    Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: Text(
                        context.textFor(
                          '仅支持只读浏览与搜索，请在 DSM Container Manager 注册表中拉取镜像或管理仓库。',
                          'Read-only. Pull images or manage registries in DSM Container Manager.',
                        ),
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.only(bottom: 14),
                      child: Row(
                        children: [
                          Expanded(
                            child: TextField(
                              controller: _search,
                              textInputAction: TextInputAction.search,
                              onChanged: (_) => setState(() {}),
                              onSubmitted: (_) => _runSearch(),
                              decoration: InputDecoration(
                                prefixIcon: const Icon(CupertinoIcons.search),
                                suffixIcon:
                                    _search.text.isEmpty && !_hasSearched
                                        ? null
                                        : IconButton(
                                            tooltip: context.tr('清空'),
                                            onPressed: _clearSearch,
                                            icon: const Icon(
                                              CupertinoIcons.xmark_circle_fill,
                                            ),
                                          ),
                                hintText: context.textFor(
                                  '搜索远端镜像名称',
                                  'Search remote images',
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          FilledButton(
                            onPressed: !canRead ||
                                    _search.text.trim().isEmpty ||
                                    _searchStatus == DockerStatus.loading
                                ? null
                                : () => _runSearch(),
                            child: Text(context.tr('搜索')),
                          ),
                        ],
                      ),
                    ),
                    Text(
                      context.textFor('已配置仓库', 'Configured registries'),
                      style: theme.textTheme.titleMedium
                          ?.copyWith(fontWeight: FontWeight.bold),
                    ),
                    const SizedBox(height: 8),
                    ..._buildRegistries(context, theme),
                    if (_hasSearched) ...[
                      const SizedBox(height: 18),
                      Text(
                        context.textFor('搜索结果', 'Search results'),
                        style: theme.textTheme.titleMedium
                            ?.copyWith(fontWeight: FontWeight.bold),
                      ),
                      const SizedBox(height: 8),
                      ..._buildResults(context, theme),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  List<Widget> _buildRegistries(BuildContext context, ThemeData theme) {
    if (_listStatus == DockerStatus.idle) {
      return [
        _Notice(context.textFor(
            '数据已失效，请返回后重试。', 'Data unavailable. Go back and try again.')),
      ];
    }
    if (_listStatus != DockerStatus.ready) {
      return [
        _Notice(
          _problem(context, _listStatus),
          action: _listStatus == DockerStatus.failed ? context.tr('重试') : null,
          onTap: _loadRegistries,
        ),
      ];
    }
    if (_registries.isEmpty) {
      return [
        _Notice(
          context.textFor('暂无已配置仓库', 'No configured registries'),
          empty: true,
        ),
      ];
    }
    return [
      for (final reg in _registries)
        GlassPanel(
          radius: 18,
          margin: GlassLayout.row,
          child: Padding(
            padding: GlassLayout.rowPadding,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  spacing: 8,
                  runSpacing: 4,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(
                      reg.name,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleSmall
                          ?.copyWith(fontWeight: FontWeight.bold),
                    ),
                    if (reg.using)
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 8, vertical: 2),
                        decoration: BoxDecoration(
                          color:
                              theme.colorScheme.primary.withValues(alpha: .14),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Text(
                          context.textFor('使用中', 'Active'),
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: theme.colorScheme.primary,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                  ],
                ),
                if (reg.url.isNotEmpty) ...[
                  const SizedBox(height: 4),
                  Text(
                    reg.url,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
    ];
  }

  List<Widget> _buildResults(BuildContext context, ThemeData theme) {
    if (_searchStatus == DockerStatus.idle) {
      return [
        _Notice(context.textFor(
            '数据已失效，请返回后重试。', 'Data unavailable. Go back and try again.')),
      ];
    }
    if (_searchStatus == DockerStatus.loading) {
      return [
        const Padding(
          padding: EdgeInsets.symmetric(vertical: 20),
          child: Center(child: CircularProgressIndicator.adaptive()),
        ),
      ];
    }
    if (_remoteError) {
      return [
        _Notice(
          context.textFor(
            '远端镜像仓库查询失败，请检查 NAS 网络或仓库配置',
            'Remote registry search failed. Check NAS network or registry settings.',
          ),
          action: context.tr('重试'),
          onTap: () => _runSearch(_searchQuery),
        ),
      ];
    }
    if (_searchStatus != DockerStatus.ready) {
      return [
        _Notice(
          _problem(context, _searchStatus),
          action:
              _searchStatus == DockerStatus.failed ? context.tr('重试') : null,
          onTap: () => _runSearch(_searchQuery),
        ),
      ];
    }
    if (_results.isEmpty) {
      return [
        _Notice(
          context.textFor('未找到匹配的镜像', 'No matching images'),
          empty: true,
          action: context.tr('清除筛选'),
          onTap: _clearSearch,
        ),
      ];
    }
    return [
      for (final item in _results)
        GlassPanel(
          radius: 18,
          margin: GlassLayout.row,
          child: Padding(
            padding: GlassLayout.rowPadding,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  spacing: 8,
                  runSpacing: 4,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(
                      item.name,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleSmall
                          ?.copyWith(fontWeight: FontWeight.bold),
                    ),
                    if (item.official)
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 8, vertical: 2),
                        decoration: BoxDecoration(
                          color:
                              theme.colorScheme.primary.withValues(alpha: .14),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Text(
                          context.textFor('官方', 'Official'),
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: theme.colorScheme.primary,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    if (item.stars != null)
                      Text(
                        '★ ${item.stars}',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                  ],
                ),
                if (item.description.isNotEmpty) ...[
                  const SizedBox(height: 4),
                  Text(
                    item.description,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
    ];
  }
}
