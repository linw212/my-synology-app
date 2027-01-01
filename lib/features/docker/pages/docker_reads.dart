part of 'docker_page.dart';

void showDockerImages(BuildContext context) =>
    _detailSheet(context, (_, state) => const _DockerReadSheet());

void showDockerLogs(BuildContext context, DockerContainer item) =>
    _detailSheet(context, (_, state) => _DockerReadSheet(item: item));

bool _canReadProcesses(
    DockerCubit cubit, DockerState state, DockerContainer item) {
  if (cubit.isClosed ||
      cubit.controlling ||
      state.containersStatus != DockerStatus.ready ||
      state.service == DockerService.missing ||
      state.service == DockerService.stopped ||
      !DockerDetailSession.canReadProcesses(item)) {
    return false;
  }
  final matches =
      state.containers.where((c) => c.name == item.name || c.id == item.id);
  return matches.length == 1 &&
      matches.first.id == item.id &&
      matches.first.name == item.name &&
      !matches.first.conflict;
}

class _ProcessList extends StatelessWidget {
  const _ProcessList(this.rows, this.retry);
  final List<DockerProcess> rows;
  final VoidCallback retry;

  @override
  Widget build(BuildContext context) {
    if (rows.isEmpty) {
      return _Notice(context.textFor('暂无进程', 'No processes'),
          empty: true, action: context.tr('重试'), onTap: retry);
    }
    final theme = Theme.of(context);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      const SizedBox(height: 6),
      Text(
          context.textFor('CPU 和内存显示原始值，单位未知。已隐藏命令行。',
              'Raw CPU and memory values. Units are unknown. Command lines are hidden.'),
          style: theme.textTheme.bodySmall),
      for (final row in rows) ...[
        const Divider(height: 22),
        Text('PID ${row.pid}',
            style: theme.textTheme.titleSmall
                ?.copyWith(fontFeatures: const [FontFeature.tabularFigures()])),
        Wrap(spacing: 14, runSpacing: 4, children: [
          if (row.cpu != null)
            Text('CPU ${row.cpu}',
                style: const TextStyle(
                    fontFeatures: [FontFeature.tabularFigures()])),
          if (row.memory != null)
            Text('${context.textFor('内存', 'Memory')} ${row.memory}',
                style: const TextStyle(
                    fontFeatures: [FontFeature.tabularFigures()])),
          if (row.memoryPercent != null)
            Text(
                '${context.textFor('内存占比', 'Memory share')} ${row.memoryPercent}%',
                style: const TextStyle(
                    fontFeatures: [FontFeature.tabularFigures()])),
        ]),
      ],
    ]);
  }
}

class _DockerReadSheet extends StatefulWidget {
  const _DockerReadSheet({this.item});
  final DockerContainer? item;
  @override
  State<_DockerReadSheet> createState() => _DockerReadSheetState();
}

class _DockerReadSheetState extends State<_DockerReadSheet> {
  late final cubit = context.read<DockerCubit>();
  DockerReadSession? session;
  DockerReadPage? page;
  DockerStatus status = DockerStatus.loading;
  bool get logs => widget.item != null;

  bool _available(DockerState state) {
    if (cubit.isClosed ||
        state.service == DockerService.missing ||
        state.service == DockerService.stopped) {
      return false;
    }
    final target = widget.item;
    if (target == null) {
      return state.containersStatus == DockerStatus.ready ||
          state.projectsStatus == DockerStatus.ready;
    }
    if (state.containersStatus != DockerStatus.ready || target.conflict) {
      return false;
    }
    final matches = state.containers.where((c) => c.name == target.name);
    return matches.length == 1 &&
        matches.first.id == target.id &&
        !matches.first.conflict;
  }

  @override
  void initState() {
    super.initState();
    _load(notify: false);
  }

  void _invalidate(DockerState state) {
    session?.close();
    session = null;
    page = null;
    status = state.containersStatus == DockerStatus.expired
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
    if (!next) {
      session?.close();
      session = cubit.repository.openRead(container: widget.item);
    }
    final request = session!;
    if (notify) {
      setState(() {
        page = null;
        status = DockerStatus.loading;
      });
    } else {
      page = null;
      status = DockerStatus.loading;
    }
    try {
      final result = await request.next();
      if (!mounted || request != session || !_available(cubit.state)) return;
      setState(() {
        page = result;
        status = DockerStatus.ready;
      });
    } catch (e) {
      if (!mounted || request != session) return;
      setState(() => status = request.failure(e));
      if (status == DockerStatus.expired) cubit.reportSessionError(e);
    }
  }

  @override
  void dispose() {
    session?.close();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final result = page;
    return BlocListener<DockerCubit, DockerState>(
        listener: (_, s) {
          if (!_available(s)) setState(() => _invalidate(s));
        },
        child:
            Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            Expanded(
                child: Text(
                    logs
                        ? context.textFor('容器日志', 'Container logs')
                        : context.textFor('镜像', 'Images'),
                    style: theme.textTheme.titleLarge)),
            if (status != DockerStatus.loading && _available(cubit.state))
              IconButton(
                  tooltip: context.tr('刷新'),
                  onPressed: _load,
                  icon: const Icon(CupertinoIcons.arrow_clockwise)),
            IconButton(
                tooltip: context.tr('关闭'),
                onPressed: () => Navigator.pop(context),
                icon: const Icon(CupertinoIcons.xmark)),
          ]),
          if (logs && _available(cubit.state)) ...[
            Text(widget.item!.name,
                maxLines: 2, overflow: TextOverflow.ellipsis),
            const SizedBox(height: 6),
            Text(
                context.textFor('按时间倒序显示，每页 50 条，常见凭据字段已自动脱敏。',
                    'Newest first, 50 lines per page. Common credential fields are masked.'),
                style: theme.textTheme.bodySmall)
          ],
          if (status == DockerStatus.idle)
            _Notice(context.textFor(
                '数据已失效，请关闭后重新打开。', 'Data unavailable. Close and reopen.'))
          else if (result == null)
            _Notice(_problem(context, status))
          else if (result.rows.isEmpty && !result.first)
            _Notice(context.textFor("没有更多记录", "No more entries"))
          else if (result.rows.isEmpty)
            _Notice(
                logs
                    ? context.textFor('暂无日志', 'No logs')
                    : context.textFor('暂无镜像', 'No images'),
                empty: true)
          else ...[
            for (final row in result.rows) ...[
              const Divider(height: 22),
              Text(
                  row.title.isNotEmpty
                      ? row.title
                      : logs
                          ? context.textFor('（空行）', '(Empty line)')
                          : context.textFor('未命名镜像', 'Unnamed image'),
                  maxLines: logs ? 8 : 3,
                  overflow: TextOverflow.ellipsis,
                  style: logs
                      ? theme.textTheme.bodyMedium?.copyWith(
                          fontFamily: 'monospace',
                          color: row.title.isEmpty
                              ? theme.colorScheme.onSurfaceVariant
                              : null)
                      : theme.textTheme.titleSmall),
              if (!logs || row.detail.isNotEmpty)
                Text(
                    [
                      if (row.detail.isNotEmpty)
                        row.detail
                      else
                        context.textFor('无标签', 'Untagged'),
                      if (row.bytes != null) _memory(row.bytes!),
                    ].join(' · '),
                    maxLines: 3,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodySmall?.copyWith(
                        color: logs && row.detail.contains('stderr')
                            ? theme.colorScheme.error
                            : theme.colorScheme.onSurfaceVariant))
            ],
            if (result.more)
              TextButton(
                  onPressed: () => _load(next: true),
                  child: Text(context.textFor('下一页', 'Next page')))
          ]
        ]));
  }
}
