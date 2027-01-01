part of 'docker_page.dart';

void _openNetworks(BuildContext context) {
  final cubit = context.read<DockerCubit>();
  Navigator.push(
    context,
    MaterialPageRoute(
      settings: const RouteSettings(name: '/docker/networks'),
      builder: (_) =>
          BlocProvider.value(value: cubit, child: const _NetworksPage()),
    ),
  );
}

class _NetworksPage extends StatefulWidget {
  const _NetworksPage();

  @override
  State<_NetworksPage> createState() => _NetworksPageState();
}

class _NetworksPageState extends State<_NetworksPage> {
  late final cubit = context.read<DockerCubit>();
  DockerNetworkSession? _session;
  List<DockerNetwork> _rows = const [];
  DockerStatus _status = DockerStatus.loading;
  final _search = TextEditingController();
  String _query = '';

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

  void _clearSearch() {
    _search.clear();
    setState(() => _query = '');
  }

  void _invalidate(DockerState state) {
    _session?.close();
    _session = null;
    _rows = const [];
    _status = state.containersStatus == DockerStatus.expired ||
            state.projectsStatus == DockerStatus.expired
        ? DockerStatus.expired
        : state.containersStatus == DockerStatus.denied
            ? DockerStatus.denied
            : DockerStatus.idle;
  }

  Future<void> _load({bool notify = true}) async {
    if (cubit.isClosed || !_canReadLists(cubit.state)) {
      if (notify) {
        setState(() => _invalidate(cubit.state));
      } else {
        _invalidate(cubit.state);
      }
      return;
    }
    _session?.close();
    final request = _session = cubit.repository.openNetworks();
    if (notify) {
      setState(() {
        _rows = const [];
        _status = DockerStatus.loading;
      });
    } else {
      _rows = const [];
      _status = DockerStatus.loading;
    }
    try {
      final rows = await request.load();
      if (!mounted ||
          request != _session ||
          cubit.isClosed ||
          !_canReadLists(cubit.state)) {
        return;
      }
      setState(() {
        _rows = rows;
        _status = DockerStatus.ready;
      });
    } catch (error) {
      if (!mounted || request != _session || cubit.isClosed) return;
      setState(() => _status = request.failure(error));
      if (_status == DockerStatus.expired) cubit.reportSessionError(error);
    }
  }

  @override
  Widget build(BuildContext context) {
    final filtered = _query.isEmpty
        ? _rows
        : _rows
            .where((row) => [row.name, row.driver, row.subnet, row.gateway]
                .any((value) => value.toLowerCase().contains(_query)))
            .toList();
    return BlocListener<DockerCubit, DockerState>(
      listener: (_, state) {
        if (!_canReadLists(state)) setState(() => _invalidate(state));
      },
      child: GlassScaffold(
        appBar: GlassBar(
          title: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(context.textFor('网络', 'Networks'))),
          actions: [
            IconButton(
              tooltip: context.tr('刷新'),
              icon: const Icon(CupertinoIcons.arrow_clockwise),
              onPressed:
                  _status == DockerStatus.loading || !_canReadLists(cubit.state)
                      ? null
                      : _load,
            ),
          ],
        ),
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
                    decoration: InputDecoration(
                      prefixIcon: const Icon(CupertinoIcons.search),
                      suffixIcon: _query.isEmpty
                          ? null
                          : IconButton(
                              tooltip: context.tr('清空'),
                              onPressed: _clearSearch,
                              icon:
                                  const Icon(CupertinoIcons.xmark_circle_fill),
                            ),
                      hintText: context.textFor(
                          '名称、驱动或地址', 'Name, driver or address'),
                    ),
                    onChanged: (text) =>
                        setState(() => _query = text.trim().toLowerCase()),
                  ),
                ),
                Expanded(
                  child: RefreshIndicator.adaptive(
                    onRefresh: _load,
                    child: ListView.builder(
                      padding: GlassLayout.list,
                      physics: const AlwaysScrollableScrollPhysics(),
                      keyboardDismissBehavior:
                          ScrollViewKeyboardDismissBehavior.onDrag,
                      itemCount: filtered.isEmpty ? 1 : filtered.length,
                      itemBuilder: (context, index) => filtered.isEmpty
                          ? _notice(context)
                          : _networkCard(context, filtered[index]),
                    ),
                  ),
                ),
              ]),
            ),
          ),
        ),
      ),
    );
  }

  Widget _notice(BuildContext context) {
    if (_status == DockerStatus.idle) {
      return _Notice(context.textFor(
          '数据已失效，请返回后重试。', 'Data unavailable. Go back and try again.'));
    }
    if (_status != DockerStatus.ready) {
      return _Notice(
        _problem(context, _status),
        action: _status == DockerStatus.failed ? context.tr('重试') : null,
        onTap: _load,
      );
    }
    return _Notice(
      _rows.isEmpty
          ? context.textFor('暂无网络', 'No networks')
          : context.textFor('没有匹配的网络', 'No matching networks'),
      empty: true,
      action: _rows.isNotEmpty ? context.tr('清除筛选') : null,
      onTap: _rows.isNotEmpty ? _clearSearch : null,
    );
  }

  Widget _networkCard(BuildContext context, DockerNetwork row) {
    final theme = Theme.of(context);
    String display(String value) => value.isEmpty ? '—' : value;
    return GlassPanel(
      radius: 18,
      margin: GlassLayout.row,
      child: Padding(
        padding: GlassLayout.rowPadding,
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(row.name,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.titleSmall
                  ?.copyWith(fontWeight: FontWeight.bold)),
          const SizedBox(height: 4),
          Wrap(spacing: 16, children: [
            Text('${context.textFor('驱动', 'Driver')} ${display(row.driver)}',
                style: theme.textTheme.bodyMedium
                    ?.copyWith(color: theme.colorScheme.primary)),
            Text('${context.textFor('成员数', 'Members')} ${row.members ?? '—'}'),
          ]),
          const SizedBox(height: 4),
          Text(
              '${context.textFor('子网', 'Subnet')} ${display(row.subnet)}\n'
              '${context.textFor('网关', 'Gateway')} ${display(row.gateway)}',
              style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                  fontFeatures: const [FontFeature.tabularFigures()])),
        ]),
      ),
    );
  }
}
