part of 'docker_page.dart';

void _openDockerEvents(BuildContext context) {
  final cubit = context.read<DockerCubit>();
  Navigator.push(
    context,
    MaterialPageRoute(
      settings: const RouteSettings(name: '/docker/events'),
      builder: (_) => BlocProvider.value(
        value: cubit,
        child: const _DockerEventLogsPage(),
      ),
    ),
  );
}

class _DockerEventLogsPage extends StatefulWidget {
  const _DockerEventLogsPage();

  @override
  State<_DockerEventLogsPage> createState() => _DockerEventLogsPageState();
}

class _DockerEventLogsPageState extends State<_DockerEventLogsPage> {
  late final cubit = context.read<DockerCubit>();
  DockerEventLogSession? _session;
  final List<DockerEventLog> _rows = [];
  int? _infoCount;
  int? _warnCount;
  int? _errorCount;
  bool _more = false;
  bool _loadingMore = false;
  String _level = '';
  String _keyword = '';
  final _search = TextEditingController();
  DockerStatus _status = DockerStatus.loading;

  @override
  void initState() {
    super.initState();
    _load(notify: false);
  }

  @override
  void dispose() {
    _session?.close();
    _search.dispose();
    super.dispose();
  }

  void _invalidate(DockerState state) {
    _session?.close();
    _session = null;
    _rows.clear();
    _infoCount = null;
    _warnCount = null;
    _errorCount = null;
    _more = false;
    _loadingMore = false;
    _status = state.containersStatus == DockerStatus.expired ||
            state.projectsStatus == DockerStatus.expired
        ? DockerStatus.expired
        : state.containersStatus == DockerStatus.denied
            ? DockerStatus.denied
            : DockerStatus.idle;
  }

  Future<void> _load({bool next = false, bool notify = true}) async {
    if (cubit.isClosed || !_canReadLists(cubit.state)) {
      if (notify) {
        setState(() => _invalidate(cubit.state));
      } else {
        _invalidate(cubit.state);
      }
      return;
    }
    if (next && _loadingMore) return;
    if (!next) {
      _session?.close();
      _session = cubit.repository.openEventLogs(
        level: _level,
        keyword: _keyword,
      );
      _rows.clear();
      _more = false;
      _loadingMore = false;
    }
    final request = _session!;
    void reset() {
      if (next) {
        _loadingMore = true;
      } else {
        _status = DockerStatus.loading;
      }
    }

    if (notify) {
      setState(reset);
    } else {
      reset();
    }
    try {
      final page = await request.next();
      if (!mounted ||
          request != _session ||
          cubit.isClosed ||
          !_canReadLists(cubit.state)) {
        return;
      }
      setState(() {
        _rows.addAll(page.rows);
        if (page.infoCount != null) _infoCount = page.infoCount;
        if (page.warnCount != null) _warnCount = page.warnCount;
        if (page.errorCount != null) _errorCount = page.errorCount;
        _more = page.more;
        _loadingMore = false;
        _status = DockerStatus.ready;
      });
    } catch (e) {
      if (!mounted || request != _session || cubit.isClosed) return;
      final failure = request.failure(e);
      setState(() {
        _loadingMore = false;
        if (!next ||
            failure == DockerStatus.expired ||
            failure == DockerStatus.denied) {
          _rows.clear();
          _more = false;
          if (failure == DockerStatus.expired ||
              failure == DockerStatus.denied) {
            _infoCount = null;
            _warnCount = null;
            _errorCount = null;
          }
        }
        _status = failure;
      });
      if (failure == DockerStatus.expired) cubit.reportSessionError(e);
    }
  }

  void _setLevel(String nextLevel) {
    if (_level == nextLevel) return;
    _level = nextLevel;
    _load();
  }

  void _applySearch() {
    FocusScope.of(context).unfocus();
    final trimmed = _search.text.trim();
    if (_keyword == trimmed && _status != DockerStatus.failed) return;
    _keyword = trimmed;
    _load();
  }

  void _clearFilters() {
    FocusScope.of(context).unfocus();
    _search.clear();
    _level = '';
    _keyword = '';
    _load();
  }

  String _levelLabel(BuildContext context, String level, int? count) {
    final name = switch (level) {
      'info' => context.textFor('信息', 'Info'),
      'warn' => context.textFor('警告', 'Warning'),
      'error' => context.textFor('错误', 'Error'),
      _ => context.textFor('全部', 'All'),
    };
    return count == null ? name : '$name $count';
  }

  String _formatTime(BuildContext context, DockerEventLog row) {
    if (row.timeText.isNotEmpty) return row.timeText;
    final ts = row.timestamp;
    if (ts == null) return '';
    final local = ts.toLocal();
    final l10n = MaterialLocalizations.of(context);
    return '${l10n.formatShortDate(local)} ${l10n.formatTimeOfDay(TimeOfDay.fromDateTime(local))}';
  }

  Color _levelColor(BuildContext context, String level) {
    final theme = Theme.of(context);
    return switch (level) {
      'error' => theme.colorScheme.error,
      'warn' =>
        isNight(context) ? const Color(0xffffc15c) : const Color(0xff9a6200),
      'info' => theme.colorScheme.primary,
      _ => theme.colorScheme.onSurfaceVariant,
    };
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final primary = theme.colorScheme.primary;
    final filtered = _level.isNotEmpty || _keyword.isNotEmpty;
    final hasInput = _search.text.isNotEmpty || _keyword.isNotEmpty;
    final canRead = _canReadLists(cubit.state);
    return BlocListener<DockerCubit, DockerState>(
      listener: (_, s) {
        if (!_canReadLists(s)) setState(() => _invalidate(s));
      },
      child: GlassScaffold(
        appBar: GlassBar(
          title: FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(context.textFor('事件日志', 'Event logs')),
          ),
          actions: [
            IconButton(
              tooltip: context.tr('刷新'),
              icon: const Icon(CupertinoIcons.arrow_clockwise),
              onPressed: _status == DockerStatus.loading || !canRead
                  ? null
                  : () => _load(),
            ),
          ],
        ),
        body: SafeArea(
          top: false,
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 880),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    padding: const EdgeInsets.symmetric(horizontal: 6),
                    child: Row(
                      children: [
                        for (final (key, count) in [
                          ('', null),
                          ('info', _infoCount),
                          ('warn', _warnCount),
                          ('error', _errorCount),
                        ])
                          Semantics(
                            selected: _level == key,
                            button: true,
                            child: InkWell(
                              onTap: () => _setLevel(key),
                              child: Container(
                                alignment: Alignment.center,
                                constraints:
                                    const BoxConstraints(minHeight: 48),
                                padding:
                                    const EdgeInsets.symmetric(horizontal: 12),
                                child: Column(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    const SizedBox(height: 8),
                                    Text(
                                      _levelLabel(context, key, count),
                                      style: TextStyle(
                                        fontWeight: FontWeight.w600,
                                        color: _level == key ? primary : null,
                                        fontFeatures: const [
                                          FontFeature.tabularFigures()
                                        ],
                                      ),
                                    ),
                                    const SizedBox(height: 6),
                                    AnimatedContainer(
                                      duration: glassMotion(context),
                                      height: 3,
                                      width: 18,
                                      decoration: BoxDecoration(
                                        color: _level == key
                                            ? primary
                                            : Colors.transparent,
                                        borderRadius: BorderRadius.circular(3),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                  Padding(
                    padding: GlassLayout.list,
                    child: Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: _search,
                            textInputAction: TextInputAction.search,
                            onChanged: (_) => setState(() {}),
                            onSubmitted: (_) => _applySearch(),
                            decoration: InputDecoration(
                              prefixIcon: const Icon(CupertinoIcons.search),
                              suffixIcon: !hasInput
                                  ? null
                                  : IconButton(
                                      tooltip: context.tr('清空'),
                                      onPressed: () {
                                        _search.clear();
                                        if (_keyword.isNotEmpty) {
                                          _keyword = '';
                                          _load();
                                        } else {
                                          setState(() {});
                                        }
                                      },
                                      icon: const Icon(
                                        CupertinoIcons.xmark_circle_fill,
                                      ),
                                    ),
                              hintText: context.textFor(
                                  '筛选事件内容', 'Filter event content'),
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        IconButton(
                          tooltip: context.tr('搜索'),
                          icon: const Icon(CupertinoIcons.search_circle),
                          onPressed: _status == DockerStatus.loading || !canRead
                              ? null
                              : _applySearch,
                        ),
                      ],
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(18, 0, 18, 8),
                    child: Text(
                      context.textFor(
                        '按时间倒序显示，每页 50 条，已隐藏账号字段并对常见凭据脱敏。',
                        'Newest first, 50 per page. Accounts are hidden and common credentials are masked.',
                      ),
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                  Expanded(
                    child: RefreshIndicator.adaptive(
                      onRefresh: () => _load(),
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

  Widget _buildBody(BuildContext context, ThemeData theme, bool filtered) {
    if (_status == DockerStatus.idle) {
      return ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: GlassLayout.page,
        children: [
          _Notice(context.textFor(
              '数据已失效，请返回后重试。', 'Data unavailable. Go back and try again.')),
        ],
      );
    }
    if (_status != DockerStatus.ready && _rows.isEmpty) {
      return ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: GlassLayout.page,
        children: [
          _Notice(
            _problem(context, _status),
            action: _status == DockerStatus.failed ? context.tr('重试') : null,
            onTap: () => _load(),
          ),
        ],
      );
    }
    if (_rows.isEmpty) {
      return ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: GlassLayout.page,
        children: [
          _Notice(
            filtered
                ? context.textFor('没有匹配的事件日志', 'No matching event logs')
                : context.textFor('暂无事件日志', 'No event logs'),
            empty: true,
            action: filtered ? context.tr('清除筛选') : null,
            onTap: filtered ? _clearFilters : null,
          ),
        ],
      );
    }
    return ListView.builder(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: GlassLayout.list,
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      itemCount: _rows.length + (_more || _loadingMore ? 1 : 0),
      itemBuilder: (context, index) {
        if (index == _rows.length) {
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
        final row = _rows[index];
        final time = _formatTime(context, row);
        final meta = [
          if (row.logType.isNotEmpty) row.logType,
          if (time.isNotEmpty) time,
        ].join(' · ');
        final levelColor = _levelColor(context, row.level);
        final badge = switch (row.level) {
          'info' => context.textFor('信息', 'Info'),
          'warn' => context.textFor('警告', 'Warning'),
          'error' => context.textFor('错误', 'Error'),
          _ => '',
        };
        return GlassPanel(
          radius: 18,
          margin: GlassLayout.row,
          child: Padding(
            padding: GlassLayout.rowPadding,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (badge.isNotEmpty || meta.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 4),
                    child: Wrap(
                      spacing: 8,
                      runSpacing: 2,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        if (badge.isNotEmpty)
                          Text(
                            '● $badge',
                            style: theme.textTheme.labelMedium?.copyWith(
                              color: levelColor,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        if (meta.isNotEmpty)
                          Text(
                            meta,
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: theme.colorScheme.onSurfaceVariant,
                              fontFeatures: const [
                                FontFeature.tabularFigures()
                              ],
                            ),
                          ),
                      ],
                    ),
                  ),
                Text(
                  row.event.isNotEmpty
                      ? row.event
                      : context.textFor('（空记录）', '(Empty entry)'),
                  maxLines: 6,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodyMedium,
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}
