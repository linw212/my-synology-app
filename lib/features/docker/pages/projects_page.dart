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

List<DockerContainer> _visibleMembers(
    DockerState state, DockerProject project) {
  if (!_readable(state.containersStatus)) return const [];
  final byId = {
    for (final c in state.containers)
      if (!c.conflict) c.id: c
  };
  return [
    for (final id in project.containerIds)
      if (byId[id] case final DockerContainer c) c,
  ];
}

class _ProjectRow extends StatelessWidget {
  const _ProjectRow(this.item, {required this.state});
  final DockerProject item;
  final DockerState state;

  @override
  Widget build(BuildContext context) {
    final total = item.containerIds.length;
    final ready = state.containersStatus == DockerStatus.ready;
    final visible = _visibleMembers(state, item);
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
    final visible = _visibleMembers(s, p);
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
