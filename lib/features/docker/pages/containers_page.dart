part of 'docker_page.dart';

class _Filters extends StatelessWidget {
  const _Filters(
      {required this.project, required this.value, required this.onChange});
  final bool project;
  final DockerGroup? value;
  final ValueChanged<DockerGroup?> onChange;

  @override
  Widget build(BuildContext context) {
    final primary = Theme.of(context).colorScheme.primary;
    return SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 6),
        child: Row(children: [
          for (final group in [
            null,
            DockerGroup.running,
            DockerGroup.abnormal,
            DockerGroup.stopped,
            DockerGroup.other
          ])
            Semantics(
                selected: value == group,
                button: true,
                child: InkWell(
                    onTap: () => onChange(group),
                    child: Container(
                        alignment: Alignment.center,
                        constraints: const BoxConstraints(minHeight: 48),
                        padding: const EdgeInsets.symmetric(horizontal: 12),
                        child:
                            Column(mainAxisSize: MainAxisSize.min, children: [
                          const SizedBox(height: 8),
                          Text(_groupName(context, group),
                              style: TextStyle(
                                  fontWeight: FontWeight.w600,
                                  color: value == group ? primary : null)),
                          const SizedBox(height: 6),
                          AnimatedContainer(
                              duration: glassMotion(context),
                              height: 3,
                              width: 18,
                              decoration: BoxDecoration(
                                  color: value == group
                                      ? primary
                                      : Colors.transparent,
                                  borderRadius: BorderRadius.circular(3)))
                        ]))))
        ]));
  }
}

class _Browser extends StatelessWidget {
  const _Browser(
      {super.key,
      required this.state,
      required this.project,
      required this.filter,
      required this.query,
      required this.reset});
  final DockerState state;
  final bool project;
  final DockerGroup? filter;
  final String query;
  final VoidCallback reset;
  @override
  Widget build(BuildContext context) {
    final filters = filter != null || query.isNotEmpty;
    final rows = project
        ? state.projects
            .where((p) =>
                (filter == null || _projectGroup(p) == filter) &&
                p.name.toLowerCase().contains(query))
            .toList()
        : const <DockerProject>[];
    final items = project
        ? const <DockerContainer>[]
        : state.containers
            .where((c) =>
                (filter == null || c.group == filter) &&
                [c.name, c.image].any((x) => x.toLowerCase().contains(query)))
            .toList();
    final count = project ? rows.length : items.length;
    final stale = (project ? state.projectsStatus : state.containersStatus) ==
        DockerStatus.stale;
    final label = project
        ? context.textFor('仅显示 Container Manager 返回的项目',
            'Only projects returned by Container Manager are shown')
        : !state.complete
            ? context.textFor('仅显示已返回的容器', 'Only returned containers are shown')
            : '';
    final empty = filters
        ? (project
            ? context.textFor('没有匹配的项目', 'No matching projects')
            : context.textFor('没有匹配的容器', 'No matching containers'))
        : project
            ? context.textFor('暂无受管项目', 'No managed projects')
            : context.textFor('暂无容器', 'No containers');
    return ListView.builder(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: GlassLayout.list,
        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
        itemCount: count + 1,
        itemBuilder: (context, i) {
          if (i == 0) {
            return Column(children: [
              if (stale) _Notice(_problem(context, DockerStatus.stale)),
              if (label.isNotEmpty)
                Padding(
                    padding: const EdgeInsets.only(bottom: 14),
                    child: Text(label,
                        style: Theme.of(context).textTheme.bodySmall)),
              if (count == 0)
                _Notice(empty,
                    empty: true,
                    action: filters
                        ? context.tr('清除筛选')
                        : context.textFor('如何在 DSM 创建', 'Create in DSM'),
                    onTap:
                        filters ? reset : () => _creationHelp(context, project))
            ]);
          }
          return GlassPanel(
              radius: 18,
              margin: GlassLayout.row,
              child: project
                  ? _ProjectRow(rows[i - 1], state: state)
                  : _ContainerRow(items[i - 1], state: state));
        });
  }
}

void _creationHelp(BuildContext c, bool project) {
  final name =
      project ? c.textFor('项目', 'Project') : c.textFor('容器', 'Container');
  showDialog<void>(
      context: c,
      builder: (ctx) => GlassAlert(
              title: Text(c.textFor('在 DSM 中创建', 'Create in DSM')),
              content: Text(c.textFor(
                  '请在 DSM 打开 Container Manager，进入「$name」并选择「新增」，按向导完成后返回下拉刷新。',
                  'Open Container Manager in DSM, choose $name, then Create. Finish the wizard and pull to refresh here.')),
              actions: [
                TextButton(
                    onPressed: () => Navigator.pop(ctx),
                    child: Text(c.tr('关闭')))
              ]));
}

String _statusLabel(BuildContext c, DockerContainer item) {
  if (item.conflict) return c.textFor('标识冲突', 'Conflicting ID');
  if (item.health == 'unhealthy') return c.textFor('健康检查失败', 'Unhealthy');
  return switch (item.status) {
    'dead' => c.textFor('容器异常', 'Dead'),
    'paused' => c.textFor('已暂停', 'Paused'),
    'created' => c.textFor('已创建', 'Created'),
    'restarting' => c.textFor('重启中', 'Restarting'),
    _ => item.group == DockerGroup.other
        ? c.textFor('未知状态', 'Unknown')
        : _groupName(c, item.group)
  };
}

class _ContainerRow extends StatelessWidget {
  const _ContainerRow(this.item, {required this.state});
  final DockerContainer item;
  final DockerState state;
  @override
  Widget build(BuildContext context) {
    final usage = state.resources[item.id];
    final extra = [
      if (usage?.cpu != null) '${usage!.cpu!.toStringAsFixed(1)}%',
      if (usage?.memory != null) _memory(usage!.memory!),
      if (item.group == DockerGroup.stopped &&
          item.exitCode != null &&
          item.exitCode != 0)
        context.textFor('退出码 ${item.exitCode}', 'Exit ${item.exitCode}')
    ];
    return _Entry(
        icon: CupertinoIcons.cube_box,
        name: item.name,
        subtitle: item.image,
        group: item.group,
        status: _statusLabel(context, item),
        extra: extra.join(' · '),
        onTap: () => _containerDetail(context, item.id));
  }
}

class _Entry extends StatelessWidget {
  const _Entry(
      {required this.icon,
      required this.name,
      required this.subtitle,
      required this.group,
      required this.status,
      required this.extra,
      required this.onTap});
  final IconData icon;
  final String name, subtitle, status, extra;
  final DockerGroup group;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final color = _color(context, group);
    return InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: onTap,
        child: Padding(
            padding: GlassLayout.rowPadding,
            child: Row(children: [
              GlassGlyph(
                  icon,
                  group == DockerGroup.running
                      ? theme.colorScheme.primary
                      : color,
                  size: 39),
              const SizedBox(width: 12),
              Expanded(
                  child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                    Text(name,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.titleSmall
                            ?.copyWith(fontWeight: FontWeight.bold)),
                    if (subtitle.isNotEmpty)
                      Text(subtitle,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.bodySmall),
                    const SizedBox(height: 4),
                    Wrap(spacing: 12, runSpacing: 4, children: [
                      Text('●  $status',
                          style: theme.textTheme.bodySmall?.copyWith(
                              color: color, fontWeight: FontWeight.w600)),
                      if (extra.isNotEmpty)
                        Text(extra, style: theme.textTheme.bodySmall)
                    ])
                  ])),
              const SizedBox(width: 4),
              const Icon(CupertinoIcons.chevron_right, size: 15)
            ])));
  }
}

void _detailSheet(
    BuildContext context, Widget Function(BuildContext, DockerState) content) {
  final cubit = context.read<DockerCubit>();
  showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      builder: (_) => BlocProvider.value(
          value: cubit,
          child: BlocBuilder<DockerCubit, DockerState>(
              builder: (ctx, s) => _Sheet(child: content(ctx, s)))));
}

void _containerDetail(BuildContext context, String id) {
  _detailSheet(context, (ctx, s) {
    final c = s.containers.where((c) => c.id == id).firstOrNull;
    if (c == null) {
      return _Notice(ctx.textFor('此容器已不可见', 'Container no longer visible'));
    }
    final usage = s.resources[c.id];
    final projects = s.projects
        .where((p) => !c.conflict && p.containerIds.contains(c.id))
        .map((p) => p.name);
    final fields = <String, String>{
      ctx.textFor('状态', 'Status'): _statusLabel(ctx, c),
      if (c.image.isNotEmpty) ctx.textFor('镜像', 'Image'): c.image,
      if (projects.isNotEmpty) 'Compose': projects.join(', '),
      if (c.health.isNotEmpty) ctx.textFor('健康状态', 'Health'): c.health,
      if (c.group == DockerGroup.stopped && c.exitCode != null)
        ctx.textFor('退出码', 'Exit code'): '${c.exitCode}',
      if (usage?.cpu != null) 'CPU': '${usage!.cpu!.toStringAsFixed(1)}%',
      if (usage?.memory != null)
        ctx.textFor('内存', 'Memory'): _memory(usage!.memory!),
      'ID': id,
    };
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text(c.name, style: Theme.of(ctx).textTheme.titleLarge),
      _ContainerActions(c),
      if (s.containersStatus == DockerStatus.stale ||
          (projects.isNotEmpty && s.projectsStatus == DockerStatus.stale))
        _Notice(_problem(ctx, DockerStatus.stale)),
      for (final field in fields.entries)
        Padding(
            padding: const EdgeInsets.only(top: 16),
            child:
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(field.key, style: Theme.of(ctx).textTheme.bodySmall),
              const SizedBox(height: 3),
              Text(field.value)
            ]))
    ]);
  });
}
