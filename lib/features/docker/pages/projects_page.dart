part of 'docker_page.dart';

DockerGroup _projectGroup(DockerProject p) => switch (p.status.toUpperCase()) {
      'RUNNING' => DockerGroup.running,
      'STOPPED' => DockerGroup.stopped,
      'BUILD_FAILED' => DockerGroup.abnormal,
      _ => DockerGroup.other,
    };

String _projectStatusLabel(BuildContext c, DockerProject p) =>
    switch (p.status.toUpperCase()) {
      'RUNNING' => c.textFor('运行中', 'Running'),
      'STOPPED' => c.textFor('已停止', 'Stopped'),
      'BUILD_FAILED' => c.textFor('构建失败', 'Build failed'),
      'CREATED' => c.textFor('已创建', 'Created'),
      _ => p.status.isEmpty ? c.textFor('未知状态', 'Unknown') : p.status,
    };

class _ProjectRow extends StatelessWidget {
  const _ProjectRow(this.item, {required this.state});
  final DockerProject item;
  final DockerState state;

  @override
  Widget build(BuildContext context) {
    final total = item.containerIds.length;
    final ready = state.containersStatus == DockerStatus.ready;
    final visible = state.visibleMembers(item);
    final running = visible.where((c) => c.group == DockerGroup.running).length;
    final abnormal =
        visible.where((c) => c.group == DockerGroup.abnormal).length;
    final missing = total - visible.length;

    final subtitleParts = <String>[
      if (state.containersStatus == DockerStatus.stale && total > 0)
        context.textFor('成员状态已过期', 'Member status is stale')
      else if (ready && missing > 0)
        context.textFor('部分成员不可见', 'Some members unavailable')
      else if (ready && total > 0)
        context.textFor('$running/$total 个成员运行', '$running/$total running')
      else if (total > 0)
        context.textFor('$total 个容器', '$total containers'),
      if (ready && missing > 0 && visible.isNotEmpty)
        context.textFor('可见成员中 $running 个运行', '$running visible running'),
      if (ready && abnormal > 0)
        context.textFor('$abnormal 个异常', '$abnormal issues'),
    ];

    return _Entry(
      icon: Icons.layers_outlined,
      name: item.name,
      subtitle: subtitleParts.join(' · '),
      group: _projectGroup(item),
      status: _projectStatusLabel(context, item),
      extra: '',
      onTap: () => _projectDetail(context, item.id),
    );
  }
}

void _projectDetail(BuildContext context, String id) {
  _detailSheet(context, (ctx, s) {
    final p = s.projects.where((p) => p.id == id).firstOrNull;
    if (p == null) {
      return _Notice(ctx.textFor('此项目已不可见', 'Project no longer visible'));
    }
    final readable = _readable(s.containersStatus);
    final visible = s.visibleMembers(p);
    final missing = p.containerIds.length - visible.length;
    final theme = Theme.of(ctx);
    final group = _projectGroup(p);
    final color = _color(ctx, group);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(p.name, style: theme.textTheme.titleLarge),
        const SizedBox(height: 6),
        Text(
          '●  ${_projectStatusLabel(ctx, p)}',
          style: theme.textTheme.bodySmall?.copyWith(
            color: color,
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: 6),
        Text(
          'ID · ${p.id}',
          style: theme.textTheme.bodySmall?.copyWith(
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
        ),
        _ProjectActions(p),
        if (s.projectsStatus == DockerStatus.stale ||
            s.containersStatus == DockerStatus.stale)
          _Notice(_problem(ctx, DockerStatus.stale)),
        Padding(
          padding: const EdgeInsets.only(top: 10, bottom: 12),
          child: Text(
            ctx.textFor(
              '仅显示 Container Manager 返回的项目',
              'Only projects returned by Container Manager are shown',
            ),
            style: theme.textTheme.bodySmall,
          ),
        ),
        if (visible.isNotEmpty) ...[
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Text(
              ctx.textFor('成员容器', 'Member containers'),
              style: theme.textTheme.titleSmall
                  ?.copyWith(fontWeight: FontWeight.w700),
            ),
          ),
          GlassPanel(
            radius: 18,
            child: Column(
              children: [
                for (final (i, member) in visible.indexed) ...[
                  if (i > 0) const Divider(height: 1, indent: 67),
                  _ContainerRow(member, state: s),
                ],
              ],
            ),
          ),
        ],
        if (!readable || missing > 0)
          Padding(
            padding: const EdgeInsets.only(top: 12),
            child: Text(
              ctx.textFor('部分成员不可见', 'Some members unavailable'),
              style: theme.textTheme.bodySmall,
            ),
          ),
        if (readable && p.containerIds.isEmpty)
          _Notice(ctx.textFor('暂无受管容器', 'No member containers')),
      ],
    );
  });
}

class _ProjectActions extends StatelessWidget {
  const _ProjectActions(this.project);
  final DockerProject project;

  String _label(BuildContext context, DockerProjectAction action) =>
      switch (action) {
        DockerProjectAction.start => context.textFor('启动项目', 'Start project'),
        DockerProjectAction.stop => context.textFor('停止项目', 'Stop project'),
      };

  Future<void> _confirm(
      BuildContext context, DockerProjectAction action) async {
    final cubit = context.read<DockerCubit>();
    final label = _label(context, action);
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => GlassAlert(
        title: Text('$label · ${project.name}'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              'ID · ${project.id} · ${context.textFor('${project.containerIds.length} 个成员容器', '${project.containerIds.length} member containers')}',
              style: Theme.of(ctx).textTheme.bodySmall,
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 10),
            Text(
              action == DockerProjectAction.start
                  ? context.textFor(
                      '将启动该 Compose 项目内的服务并占用 NAS 资源。',
                      'This will start the services in this Compose project.',
                    )
                  : context.textFor(
                      '停止后，该 Compose 项目下所有容器服务将中断，正在处理的任务可能丢失。',
                      'Stopping this Compose project will interrupt all member services.',
                    ),
              textAlign: TextAlign.center,
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(context.tr('取消')),
          ),
          FilledButton(
            style: action == DockerProjectAction.stop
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
    if (confirmed != true || !context.mounted) return;
    final result = await cubit.controlProject(project, action);
    if (!context.mounted) return;
    await showDialog<void>(
      context: context,
      builder: (ctx) => GlassAlert(
        title: Text(project.name),
        content: Text(_controlResultText(context, label, result)),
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
    final actions = cubit.projectActions(project);
    final ready = state.projectsStatus == DockerStatus.ready;
    final reason = cubit.controlling
        ? context.textFor('正在核对项目状态…', 'Checking project status…')
        : cubit.projectPending(project.id)
            ? context.textFor(
                '操作结果待确认，请刷新或在 DSM 核对', 'Result pending. Refresh or check DSM.')
            : cubit.projectControlDenied
                ? context.textFor(
                    '当前账号没有项目控制权限', 'Project control permission denied')
                : cubit.enabledProjectActions.isEmpty
                    ? context.textFor('当前版本项目只读，请在 DSM 中管理',
                        'Read-only projects build. Manage in DSM.')
                    : !ready
                        ? context.textFor(
                            '请先刷新项目状态', 'Refresh project status first')
                        : actions.isEmpty
                            ? context.textFor('当前状态不支持操作，请在 DSM 核对',
                                'Action unavailable for this status. Check DSM.')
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
              for (final action in actions)
                TextButton(
                  style: action == DockerProjectAction.stop
                      ? TextButton.styleFrom(
                          foregroundColor: Theme.of(context).colorScheme.error,
                        )
                      : null,
                  onPressed: () => _confirm(context, action),
                  child: Text(_label(context, action)),
                ),
              if (cubit.projectPending(project.id) && !cubit.controlling)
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
