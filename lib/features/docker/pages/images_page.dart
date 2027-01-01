part of 'docker_page.dart';

void openDockerImages(BuildContext context) {
  final cubit = context.read<DockerCubit>();
  Navigator.push(
    context,
    MaterialPageRoute(
      settings: const RouteSettings(name: '/docker/images'),
      builder: (_) => BlocProvider.value(
        value: cubit,
        child: const _DockerImagesPage(),
      ),
    ),
  );
}

class _DockerImagesPage extends StatefulWidget {
  const _DockerImagesPage();

  @override
  State<_DockerImagesPage> createState() => _DockerImagesPageState();
}

class _DockerImagesPageState extends State<_DockerImagesPage> {
  late final cubit = context.read<DockerCubit>();
  DockerReadSession? session;
  final List<DockerReadRow> _rows = [];
  bool _more = false;
  bool _loadingMore = false;
  bool _searching = false;
  String _query = '';
  final _search = TextEditingController();
  DockerStatus status = DockerStatus.loading;

  bool _available(DockerState state) =>
      !cubit.isClosed &&
      state.service != DockerService.missing &&
      state.service != DockerService.stopped &&
      (state.containersStatus == DockerStatus.ready ||
          state.projectsStatus == DockerStatus.ready);

  @override
  void initState() {
    super.initState();
    _load(notify: false);
  }

  @override
  void dispose() {
    session?.close();
    _search.dispose();
    super.dispose();
  }

  void _invalidate(DockerState state) {
    session?.close();
    session = null;
    _rows.clear();
    _more = false;
    _loadingMore = false;
    status = state.containersStatus == DockerStatus.expired ||
            state.projectsStatus == DockerStatus.expired
        ? DockerStatus.expired
        : DockerStatus.idle;
  }

  Future<void> _load({bool next = false, bool notify = true}) async {
    if (!_available(cubit.state)) {
      if (notify) {
        setState(() => _invalidate(cubit.state));
      } else {
        _invalidate(cubit.state);
      }
      return;
    }
    if (next && _loadingMore) return;
    if (!next) {
      session?.close();
      session = cubit.repository.openRead();
      _rows.clear();
      _more = false;
    }
    final request = session!;
    if (notify) {
      setState(() {
        if (next) {
          _loadingMore = true;
        } else {
          status = DockerStatus.loading;
        }
      });
    } else {
      status = DockerStatus.loading;
    }
    try {
      final result = await request.next();
      if (!mounted || request != session || !_available(cubit.state)) return;
      setState(() {
        _rows.addAll(result.rows);
        _more = result.more;
        _loadingMore = false;
        status = DockerStatus.ready;
      });
    } catch (e) {
      if (!mounted || request != session) return;
      final failure = request.failure(e);
      setState(() {
        _loadingMore = false;
        if (!next || failure == DockerStatus.expired) {
          _rows.clear();
          _more = false;
        }
        status = failure;
      });
      if (failure == DockerStatus.expired) cubit.reportSessionError(e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final filtered = _query.isEmpty
        ? _rows
        : _rows
            .where((row) =>
                row.title.toLowerCase().contains(_query) ||
                row.detail.toLowerCase().contains(_query))
            .toList();
    return BlocListener<DockerCubit, DockerState>(
      listener: (_, s) {
        if (!_available(s)) setState(() => _invalidate(s));
      },
      child: GlassScaffold(
        appBar: GlassBar(
          title: FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(context.textFor('镜像', 'Images')),
          ),
          actions: [
            IconButton(
              tooltip: context.textFor('镜像仓库', 'Registries'),
              icon: const Icon(CupertinoIcons.globe),
              onPressed: _available(cubit.state)
                  ? () => _openDockerRegistry(context)
                  : null,
            ),
            IconButton(
              icon: Icon(
                  _searching ? CupertinoIcons.xmark : CupertinoIcons.search),
              tooltip: context.tr(_searching ? '关闭' : '搜索'),
              onPressed: () => setState(() {
                _searching = !_searching;
                _query = '';
                _search.clear();
              }),
            ),
            IconButton(
              tooltip: context.tr('刷新'),
              icon: const Icon(CupertinoIcons.arrow_clockwise),
              onPressed: status == DockerStatus.loading ? null : _load,
            ),
          ],
        ),
        body: SafeArea(
          top: false,
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 880),
              child: Column(
                children: [
                  if (_searching)
                    Padding(
                      padding: GlassLayout.list,
                      child: TextField(
                        autofocus: true,
                        controller: _search,
                        decoration: InputDecoration(
                          prefixIcon: const Icon(CupertinoIcons.search),
                          hintText:
                              context.textFor('镜像名称或标签', 'Repository or tag'),
                        ),
                        onChanged: (s) =>
                            setState(() => _query = s.trim().toLowerCase()),
                      ),
                    ),
                  Expanded(
                    child: RefreshIndicator.adaptive(
                      onRefresh: _load,
                      child: _buildBody(context, theme, filtered),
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

  Widget _buildBody(
      BuildContext context, ThemeData theme, List<DockerReadRow> filtered) {
    if (status == DockerStatus.idle) {
      return ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: GlassLayout.page,
        children: [
          _Notice(context.textFor(
              '数据已失效，请返回后重试。', 'Data unavailable. Go back and try again.')),
        ],
      );
    }
    if (status != DockerStatus.ready && _rows.isEmpty) {
      return ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: GlassLayout.page,
        children: [
          _Notice(
            _problem(context, status),
            action:
                status == DockerStatus.failed || status == DockerStatus.expired
                    ? context.tr('重试')
                    : null,
            onTap: _load,
          ),
        ],
      );
    }
    if (filtered.isEmpty) {
      return ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: GlassLayout.page,
        children: [
          _Notice(
            _query.isNotEmpty
                ? context.textFor('没有匹配的镜像', 'No matching images')
                : context.textFor('暂无镜像', 'No images'),
            empty: true,
            action: _query.isNotEmpty ? context.tr('清除筛选') : null,
            onTap: _query.isNotEmpty
                ? () => setState(() {
                      _query = '';
                      _search.clear();
                      _searching = false;
                    })
                : null,
          ),
        ],
      );
    }
    return ListView.builder(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: GlassLayout.list,
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      itemCount: filtered.length + (_more || _loadingMore ? 1 : 0),
      itemBuilder: (context, index) {
        if (index == filtered.length) {
          return Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Center(
              child: TextButton(
                onPressed: _loadingMore ? null : () => _load(next: true),
                child: Text(_loadingMore
                    ? context.textFor('正在加载…', 'Loading…')
                    : context.textFor('加载更多', 'Load more')),
              ),
            ),
          );
        }
        final row = filtered[index];
        final subtitle = [
          row.detail.isNotEmpty
              ? row.detail
              : context.textFor('无标签', 'Untagged'),
          if (row.bytes != null) _memory(row.bytes!),
        ].join(' · ');
        return GlassPanel(
          radius: 18,
          margin: GlassLayout.row,
          onTap:
              row.id.isNotEmpty ? () => _showImageDetail(context, row) : null,
          child: Padding(
            padding: GlassLayout.rowPadding,
            child: Row(
              children: [
                GlassGlyph(
                  CupertinoIcons.layers,
                  theme.colorScheme.primary,
                  size: 39,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        row.title.isNotEmpty
                            ? row.title
                            : context.textFor('未命名镜像', 'Unnamed image'),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.titleSmall
                            ?.copyWith(fontWeight: FontWeight.bold),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        subtitle,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                    ],
                  ),
                ),
                if (row.id.isNotEmpty) ...[
                  const SizedBox(width: 4),
                  const Icon(CupertinoIcons.chevron_right, size: 15),
                ],
              ],
            ),
          ),
        );
      },
    );
  }
}

void _showImageDetail(BuildContext context, DockerReadRow row) =>
    _detailSheet(context, (_, state) => _DockerImageDetailSheet(row: row));

class _DockerImageDetailSheet extends StatefulWidget {
  const _DockerImageDetailSheet({required this.row});
  final DockerReadRow row;

  @override
  State<_DockerImageDetailSheet> createState() =>
      _DockerImageDetailSheetState();
}

class _DockerImageDetailSheetState extends State<_DockerImageDetailSheet> {
  late final cubit = context.read<DockerCubit>();
  DockerImageDetailSession? _session;
  DockerImageDetail? _detail;
  DockerStatus _status = DockerStatus.loading;

  bool _available(DockerState state) =>
      !cubit.isClosed &&
      state.service != DockerService.missing &&
      state.service != DockerService.stopped &&
      (state.containersStatus == DockerStatus.ready ||
          state.projectsStatus == DockerStatus.ready);

  @override
  void initState() {
    super.initState();
    _load(notify: false);
  }

  @override
  void dispose() {
    _session?.close();
    super.dispose();
  }

  void _invalidate(DockerState state) {
    _session?.close();
    _session = null;
    _detail = null;
    _status = state.containersStatus == DockerStatus.expired ||
            state.projectsStatus == DockerStatus.expired
        ? DockerStatus.expired
        : state.containersStatus == DockerStatus.denied
            ? DockerStatus.denied
            : DockerStatus.idle;
  }

  Future<void> _load({bool notify = true}) async {
    if (!_available(cubit.state)) {
      if (notify) {
        setState(() => _invalidate(cubit.state));
      } else {
        _invalidate(cubit.state);
      }
      return;
    }
    _session?.close();
    final request = _session = cubit.repository.openImageDetail(widget.row.id);
    void reset() {
      _detail = null;
      _status = DockerStatus.loading;
    }

    if (notify) {
      setState(reset);
    } else {
      reset();
    }
    try {
      final result = await request.load();
      if (!mounted || request != _session || !_available(cubit.state)) return;
      setState(() {
        _detail = result;
        _status = DockerStatus.ready;
      });
    } catch (e) {
      if (!mounted || request != _session) return;
      final failure = request.failure(e);
      setState(() => _status = failure);
      if (failure == DockerStatus.expired) cubit.reportSessionError(e);
    }
  }

  Widget _section(ThemeData theme, String title) => Padding(
        padding: const EdgeInsets.only(top: 16, bottom: 6),
        child: Text(
          title,
          style:
              theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final info = _detail;
    final available = _available(cubit.state);
    return BlocListener<DockerCubit, DockerState>(
      listener: (_, s) {
        if (!_available(s)) setState(() => _invalidate(s));
      },
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  context.textFor('镜像详情', 'Image details'),
                  style: theme.textTheme.titleLarge,
                ),
              ),
              if (_status != DockerStatus.loading && available)
                IconButton(
                  tooltip: context.tr('刷新'),
                  onPressed: _load,
                  icon: const Icon(CupertinoIcons.arrow_clockwise),
                ),
              IconButton(
                tooltip: context.tr('关闭'),
                onPressed: () => Navigator.pop(context),
                icon: const Icon(CupertinoIcons.xmark),
              ),
            ],
          ),
          if (available) ...[
            Text(
              widget.row.title.isNotEmpty
                  ? widget.row.title
                  : context.textFor('未命名镜像', 'Unnamed image'),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.titleSmall,
            ),
            if (widget.row.detail.isNotEmpty)
              Text(
                widget.row.detail,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
          ],
          if (_status == DockerStatus.idle)
            _Notice(context.textFor(
                '数据已失效，请关闭后重新打开。', 'Data unavailable. Close and reopen.'))
          else if (info == null)
            _Notice(
              _problem(context, _status),
              action: _status == DockerStatus.failed ? context.tr('重试') : null,
              onTap: _load,
            )
          else ...[
            if (info.size != null || info.virtualSize != null) ...[
              _section(theme, context.textFor('体积', 'Size')),
              if (info.size != null)
                Text(
                  '${context.textFor('大小', 'Size')} ${_memory(info.size!)}',
                  style: theme.textTheme.bodyMedium?.copyWith(
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              if (info.virtualSize != null)
                Padding(
                  padding: const EdgeInsets.only(top: 3),
                  child: Text(
                    '${context.textFor('虚拟大小', 'Virtual size')} ${_memory(info.virtualSize!)}',
                    style: theme.textTheme.bodyMedium?.copyWith(
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                ),
            ],
            _section(theme, context.textFor('声明端口', 'Exposed ports')),
            if (info.ports.isEmpty)
              Text(
                context.textFor('无声明端口', 'No exposed ports'),
                style: theme.textTheme.bodyMedium,
              )
            else
              Wrap(
                spacing: 8,
                runSpacing: 6,
                children: [
                  for (final port in info.ports)
                    Text(
                      port,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                ],
              ),
            _section(theme, context.textFor('挂载点', 'Volumes')),
            if (info.volumes.isEmpty)
              Text(
                context.textFor('无声明挂载点', 'No declared volumes'),
                style: theme.textTheme.bodyMedium,
              )
            else
              for (final volume in info.volumes)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 2),
                  child: Text(volume, style: theme.textTheme.bodyMedium),
                ),
            Padding(
              padding: const EdgeInsets.only(top: 14),
              child: Text(
                context.textFor(
                  '为保护隐私已隐藏环境变量与启动命令',
                  'Environment variables and startup commands are hidden',
                ),
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
