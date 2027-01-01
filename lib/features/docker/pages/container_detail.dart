part of 'docker_page.dart';

class _ContainerActions extends StatelessWidget {
  const _ContainerActions(this.item);
  final DockerContainer item;

  String _label(BuildContext context, DockerAction action) => switch (action) {
        DockerAction.start => context.textFor('启动', 'Start'),
        DockerAction.stop => context.textFor('停止', 'Stop'),
        DockerAction.restart => context.textFor('重启', 'Restart'),
        DockerAction.delete => context.textFor('删除', 'Delete'),
      };

  Future<void> _confirm(BuildContext context, DockerAction action) async {
    final cubit = context.read<DockerCubit>();
    final label = _label(context, action);
    final bool? confirmed;
    if (action == DockerAction.delete) {
      confirmed = await showDialog<bool>(
        context: context,
        builder: (ctx) => _DeleteContainerDialog(item: item, label: label),
      );
    } else {
      confirmed = await showDialog<bool>(
        context: context,
        builder: (ctx) => GlassAlert(
          title: Text('$label · ${item.name}'),
          content: Text(action == DockerAction.start
              ? context.textFor('将启动此独立容器并占用 NAS 资源。',
                  'This standalone container will use NAS resources.')
              : context.textFor('此独立容器提供的服务将中断，正在处理的任务可能丢失。',
                  'This will interrupt services and may discard work in progress.')),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: Text(context.tr('取消')),
            ),
            FilledButton(
              style: action != DockerAction.start
                  ? FilledButton.styleFrom(
                      backgroundColor: Theme.of(ctx).colorScheme.error,
                      foregroundColor: Theme.of(ctx).colorScheme.onError,
                    )
                  : null,
              onPressed: () => Navigator.pop(ctx, true),
              child: Text(label),
            ),
          ],
        ),
      );
    }
    if (confirmed != true || !context.mounted) return;
    final result = await cubit.control(item, action);
    if (!context.mounted) return;
    final message = _controlResultText(context, label, result);
    await showDialog<void>(
      context: context,
      builder: (ctx) => GlassAlert(
        title: Text(item.name),
        content: Text(message),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text(context.tr('关闭')),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final cubit = context.read<DockerCubit>();
    final state = cubit.state;
    final actions = cubit.actions(item);
    final ready = state.containersStatus == DockerStatus.ready;
    final serviceOk = state.service != DockerService.missing &&
        state.service != DockerService.stopped;
    final uniqueName =
        state.containers.where((c) => c.name == item.name).length == 1;
    final canInspect = ready &&
        serviceOk &&
        !item.conflict &&
        uniqueName &&
        !cubit.controlling;
    final reason = cubit.controlling
        ? context.textFor('正在核对容器状态…', 'Checking container status…')
        : cubit.pending(item.id)
            ? context.textFor(
                '操作结果待确认，请刷新或在 DSM 核对', 'Result pending. Refresh or check DSM.')
            : cubit.controlDenied
                ? context.textFor('当前账号没有控制权限', 'Control permission denied')
                : cubit.enabled.isEmpty
                    ? context.textFor('当前版本只读，请在 DSM 中管理容器',
                        'Read-only build. Manage containers in DSM.')
                    : !ready
                        ? context.textFor(
                            '请先刷新容器状态', 'Refresh container status first')
                        : actions.isEmpty
                            ? context.textFor('状态或托管归属不支持操作，请在 DSM 核对',
                                'Check status and ownership in DSM.')
                            : null;
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 4,
            children: [
              TextButton.icon(
                onPressed: canInspect
                    ? () => showDockerContainerDetail(context, item)
                    : null,
                icon: const Icon(CupertinoIcons.slider_horizontal_3, size: 18),
                label: Text(context.textFor('配置', 'Config')),
              ),
              TextButton.icon(
                onPressed:
                    canInspect ? () => showDockerLogs(context, item) : null,
                icon: const Icon(CupertinoIcons.doc_text, size: 18),
                label: Text(context.textFor('日志', 'Logs')),
              ),
              TextButton.icon(
                onPressed: _canReadProcesses(cubit, state, item)
                    ? () => _detailSheet(
                        context,
                        (_, state) =>
                            _DockerDetailSheet(item: item, processes: true))
                    : null,
                icon: const Icon(CupertinoIcons.list_bullet, size: 18),
                label: Text(context.textFor('进程', 'Processes')),
              ),
              for (final action in actions)
                TextButton(
                  style: action == DockerAction.delete
                      ? TextButton.styleFrom(
                          foregroundColor: Theme.of(context).colorScheme.error,
                        )
                      : null,
                  onPressed: () => _confirm(context, action),
                  child: Text(_label(context, action)),
                ),
              if (cubit.pending(item.id) && !cubit.controlling)
                TextButton(
                  onPressed: cubit.refresh,
                  child: Text(context.tr('刷新')),
                ),
            ],
          ),
          if (reason != null) ...[
            const SizedBox(height: 4),
            Text(reason, style: Theme.of(context).textTheme.bodySmall),
          ],
        ],
      ),
    );
  }
}

String _controlResultText(
        BuildContext context, String label, ControlResult result) =>
    switch (result) {
      ControlResult.confirmed =>
        context.textFor('$label完成，已核对状态', '$label verified'),
      ControlResult.busy =>
        context.textFor('另一个操作正在进行', 'Another operation is in progress'),
      ControlResult.changed => context.textFor(
          '容器或归属已变化，请重新查看', 'Container or ownership changed. Check again.'),
      ControlResult.rejected => context.textFor(
          'DSM 不支持此操作或参数，请在 DSM 中核对', 'DSM rejected the action or parameters.'),
      ControlResult.denied => context.textFor('账号没有操作权限', 'Permission denied'),
      ControlResult.pending => context.textFor(
          '结果待确认，请刷新或前往 DSM 核对', 'Result unknown. Refresh or check DSM.'),
      ControlResult.expired => context.textFor('会话已过期', 'Session expired'),
      ControlResult.failed => context.textFor(
          '无法核对容器，未提交操作', 'Verification failed. Nothing was submitted.'),
    };

class _DeleteContainerDialog extends StatefulWidget {
  const _DeleteContainerDialog({required this.item, required this.label});
  final DockerContainer item;
  final String label;

  @override
  State<_DeleteContainerDialog> createState() => _DeleteContainerDialogState();
}

class _DeleteContainerDialogState extends State<_DeleteContainerDialog> {
  final _input = TextEditingController();

  @override
  void dispose() {
    _input.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final matched = _input.text == widget.item.name;
    final theme = Theme.of(context);
    return GlassAlert(
      title: Text('${widget.label} · ${widget.item.name}'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            context.textFor(
              '删除已停止的独立容器不可恢复。输入容器名称以确认：',
              'Deleting a stopped standalone container cannot be undone. Type the container name to confirm:',
            ),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _input,
            autofocus: true,
            onChanged: (_) => setState(() {}),
            decoration: InputDecoration(
              hintText: widget.item.name,
            ),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, false),
          child: Text(context.tr('取消')),
        ),
        FilledButton(
          style: FilledButton.styleFrom(
            backgroundColor: theme.colorScheme.error,
            foregroundColor: theme.colorScheme.onError,
          ),
          onPressed: matched ? () => Navigator.pop(context, true) : null,
          child: Text(widget.label),
        ),
      ],
    );
  }
}

void showDockerContainerDetail(BuildContext context, DockerContainer item) =>
    _detailSheet(context, (_, state) => _DockerDetailSheet(item: item));

class _DockerDetailSheet extends StatefulWidget {
  const _DockerDetailSheet({required this.item, this.processes = false});
  final bool processes;
  final DockerContainer item;

  @override
  State<_DockerDetailSheet> createState() => _DockerDetailSheetState();
}

class _DockerDetailSheetState extends State<_DockerDetailSheet> {
  late final cubit = context.read<DockerCubit>();
  DockerDetailSession? session;
  DockerContainerDetail? detail;
  List<DockerProcess>? processes;
  DockerStatus status = DockerStatus.loading;

  bool _available(DockerState state) {
    if (widget.processes) return _canReadProcesses(cubit, state, widget.item);
    if (cubit.isClosed ||
        state.service == DockerService.missing ||
        state.service == DockerService.stopped ||
        state.containersStatus != DockerStatus.ready ||
        widget.item.conflict) {
      return false;
    }
    final matches = state.containers.where((c) => c.name == widget.item.name);
    return matches.length == 1 &&
        matches.first.id == widget.item.id &&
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
    detail = null;
    processes = null;
    status = switch (state.containersStatus) {
      DockerStatus.expired || DockerStatus.denied => state.containersStatus,
      _ => DockerStatus.idle,
    };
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
    session?.close();
    final request = session = cubit.repository.openDetail(widget.item);
    void reset() {
      detail = null;
      processes = null;
      status = DockerStatus.loading;
    }

    if (notify) {
      setState(reset);
    } else {
      reset();
    }
    try {
      final result = widget.processes
          ? await request.loadProcesses()
          : await request.load();
      if (!mounted || request != session || !_available(cubit.state)) return;
      setState(() {
        if (result is List<DockerProcess>) processes = result;
        if (result is DockerContainerDetail) detail = result;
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

  String _restartLabel(BuildContext context, String policy) => switch (policy) {
        'no' => context.textFor('不自动重启', 'No'),
        'always' => context.textFor('总是重启', 'Always'),
        'on-failure' => context.textFor('失败时重启', 'On failure'),
        'unless-stopped' => context.textFor('除非手动停止', 'Unless stopped'),
        _ => policy,
      };

  Widget _sectionTitle(ThemeData theme, String title) => Padding(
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
    final info = detail;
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
                  widget.processes
                      ? context.textFor('容器进程', 'Container processes')
                      : context.textFor('容器配置', 'Container config'),
                  style: theme.textTheme.titleLarge,
                ),
              ),
              if (status != DockerStatus.loading && _available(cubit.state))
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
          if (_available(cubit.state))
            Text(
              widget.item.name,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
          if (status == DockerStatus.idle)
            _Notice(context.textFor(
                '数据已失效，请关闭后重新打开。', 'Data unavailable. Close and reopen.'))
          else if (processes != null)
            _ProcessList(processes!, _load)
          else if (info == null)
            _Notice(
              _problem(context, status),
              action: status == DockerStatus.failed ||
                      (!widget.processes && status == DockerStatus.expired)
                  ? context.tr('重试')
                  : null,
              onTap: _load,
            )
          else ...[
            _sectionTitle(theme, context.textFor('端口映射', 'Ports')),
            if (info.ports.isEmpty)
              Text(
                context.textFor('无端口映射', 'No port bindings'),
                style: theme.textTheme.bodyMedium,
              )
            else ...[
              for (final p in info.ports)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 3),
                  child: Text(
                    p.hostPort.isEmpty
                        ? '${p.containerPort}/${p.protocol}'
                        : '${p.hostIp.isNotEmpty ? '${p.hostIp}:' : ''}${p.hostPort} → ${p.containerPort}/${p.protocol}',
                    style: theme.textTheme.bodyMedium?.copyWith(
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                ),
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text(
                  context.textFor(
                    '配置端口不等于实际可达',
                    'Configured ports may not be reachable',
                  ),
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
            ],
            _sectionTitle(theme, context.textFor('挂载摘要', 'Mounts')),
            if (info.mounts.isEmpty)
              Text(
                context.textFor('无挂载', 'No mounts'),
                style: theme.textTheme.bodyMedium,
              )
            else ...[
              for (final m in info.mounts)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 3),
                  child: Text(
                    [
                      if (m.destination.isNotEmpty) m.destination,
                      m.type,
                      m.readOnly
                          ? context.textFor('只读', 'RO')
                          : context.textFor('读写', 'RW'),
                    ].join(' · '),
                    style: theme.textTheme.bodyMedium,
                  ),
                ),
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text(
                  context.textFor(
                    '为保护隐私已隐藏宿主机路径',
                    'Host paths are hidden',
                  ),
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
            ],
            if (info.networkMode.isNotEmpty || info.networks.isNotEmpty) ...[
              _sectionTitle(theme, context.textFor('网络', 'Networks')),
              if (info.networkMode.isNotEmpty)
                Text(
                  info.networkMode,
                  style: theme.textTheme.bodyMedium,
                ),
              if (info.networks.isNotEmpty)
                Text(
                  info.networks.join(', '),
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
            ],
            if (info.restartPolicy.isNotEmpty) ...[
              _sectionTitle(theme, context.textFor('重启策略', 'Restart policy')),
              Text(
                _restartLabel(context, info.restartPolicy),
                style: theme.textTheme.bodyMedium,
              ),
            ],
          ],
        ],
      ),
    );
  }
}
