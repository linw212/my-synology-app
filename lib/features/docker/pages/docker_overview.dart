part of 'docker_page.dart';

class _Overview extends StatelessWidget {
  const _Overview({required this.state, required this.show, this.onPackages});
  final DockerState state;
  final void Function(_Page, [DockerGroup?]) show;
  final ValueChanged<String?>? onPackages;

  @override
  Widget build(BuildContext context) {
    final s = state, theme = Theme.of(context);
    final running =
        s.containers.where((c) => c.group == DockerGroup.running).toList();
    final issues = s.containers.where((c) => c.group == DockerGroup.abnormal);
    final broken =
        s.projects.where((p) => _projectGroup(p) == DockerGroup.abnormal);
    final active = _readable(s.containersStatus);
    final stopped = s.service == DockerService.stopped;
    final missing = s.service == DockerService.missing;
    final wide = MediaQuery.sizeOf(context).width >= 600;
    final issueList = issues.take(3).toList();
    final brokenList = broken.take(3).toList();
    final attentionRows = <Widget>[
      for (final c in issueList) _ContainerRow(c, state: s),
      for (final p in brokenList) _ProjectRow(p, state: s),
    ];
    final runningPreview = running.take(wide ? 6 : 3).toList();
    final cards = [
      for (final isProject in [false, true])
        _Summary(
            state: s,
            project: isProject,
            open: (group) =>
                show(isProject ? _Page.projects : _Page.containers, group))
    ];
    Widget heading(String label, {VoidCallback? all}) => Padding(
        padding: const EdgeInsets.only(top: 18, bottom: 10),
        child: Row(children: [
          Expanded(
              child: Text(label,
                  style: theme.textTheme.titleMedium
                      ?.copyWith(fontWeight: FontWeight.bold))),
          if (all != null)
            TextButton(
                onPressed: all,
                child: Text(context.textFor('查看全部', 'View all')))
        ]));
    return ListView(
        key: const PageStorageKey('docker-overview'),
        physics: const AlwaysScrollableScrollPhysics(),
        padding: GlassLayout.page,
        children: [
          if (stopped || missing)
            GlassPanel(
                child: _Notice(
                    stopped
                        ? context.textFor(
                            'Docker 服务已停止', 'Docker service is stopped')
                        : context.textFor('当前账号未发现 Container Manager',
                            'Container Manager is not visible to this account'),
                    action: context.tr('套件中心'),
                    onTap: onPackages == null
                        ? null
                        : () => onPackages!(s.packageId)))
          else ...[
            LayoutBuilder(
                builder: (_, box) => box.maxWidth < 308 ||
                        MediaQuery.textScalerOf(context).scale(14) > 16.5
                    ? Column(children: [
                        cards.first,
                        const SizedBox(height: 12),
                        cards.last
                      ])
                    : Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                            Expanded(child: cards.first),
                            const SizedBox(width: 12),
                            Expanded(child: cards.last)
                          ])),
            if (s.containersStatus == DockerStatus.stale ||
                s.projectsStatus == DockerStatus.stale)
              _Notice(_problem(context, DockerStatus.stale)),
            if (s.containersStatus == DockerStatus.ready &&
                !s.complete &&
                s.containers.isNotEmpty)
              _Notice(context.textFor(
                  '仅统计已返回的容器', 'Counts include returned containers only')),
            if (!active &&
                !_readable(s.projectsStatus) &&
                s.containersStatus != DockerStatus.loading &&
                s.containersStatus != DockerStatus.idle)
              _Notice(
                  context.textFor('请检查账号权限、连接和套件状态',
                      'Check permissions, connection and package status'),
                  action: context.tr('重试'),
                  onTap: context.read<DockerCubit>().refresh),
            if (running.isNotEmpty &&
                s.containersStatus == DockerStatus.ready) ...[
              const SizedBox(height: 12),
              _ResourcePanel(s, running)
            ],
            if (issues.isNotEmpty || broken.isNotEmpty) ...[
              heading(context.textFor('需要关注', 'Needs attention')),
              GlassPanel(
                  child: Column(children: [
                for (final (i, row) in attentionRows.indexed) ...[
                  if (i > 0) const Divider(height: 1, indent: 67),
                  row
                ],
                if (issues.length > 3)
                  TextButton(
                      onPressed: () =>
                          show(_Page.containers, DockerGroup.abnormal),
                      child: Text(
                          context.textFor('查看全部异常容器', 'All container issues'))),
                if (broken.length > 3)
                  TextButton(
                      onPressed: () =>
                          show(_Page.projects, DockerGroup.abnormal),
                      child: Text(
                          context.textFor('查看全部异常项目', 'All project issues')))
              ]))
            ],
            if (active) ...[
              heading(_groupName(context, DockerGroup.running),
                  all: () => show(_Page.containers)),
              if (running.isNotEmpty)
                GlassPanel(
                    child: Column(children: [
                  for (final (i, c) in runningPreview.indexed) ...[
                    if (i > 0) const Divider(height: 1, indent: 67),
                    _ContainerRow(c, state: s)
                  ]
                ]))
              else if (s.containersStatus == DockerStatus.ready)
                _Notice(context.textFor('暂无运行中的容器', 'No running containers'),
                    empty: true,
                    action: context.textFor('查看已停止', 'View stopped'),
                    onTap:
                        s.containers.any((c) => c.group == DockerGroup.stopped)
                            ? () => show(_Page.containers, DockerGroup.stopped)
                            : null),
              if (s.lastUpdated != null)
                Padding(
                    padding: const EdgeInsets.only(top: 14),
                    child: Text(
                        context.textFor('清单更新于 ', 'List refreshed at ') +
                            TimeOfDay.fromDateTime(s.lastUpdated!)
                                .format(context),
                        textAlign: TextAlign.center,
                        style: theme.textTheme.bodySmall)),
            ]
          ]
        ]);
  }
}

class _Summary extends StatelessWidget {
  const _Summary(
      {required this.state, required this.project, required this.open});
  final DockerState state;
  final bool project;
  final ValueChanged<DockerGroup?> open;
  @override
  Widget build(BuildContext context) {
    final status = project ? state.projectsStatus : state.containersStatus;
    final grouped = project
        ? state.projects.map(_projectGroup)
        : state.containers.map((c) => c.group);
    final readable = _readable(status);
    final pending =
        status == DockerStatus.loading || status == DockerStatus.idle;
    final theme = Theme.of(context);
    final other = grouped.where((g) => g == DockerGroup.other).length;
    final title = project ? 'Compose' : context.textFor('容器', 'Containers');
    return GlassPanel(
        radius: 21,
        padding: const EdgeInsets.fromLTRB(9, 8, 9, 10),
        onTap: readable
            ? () => open(null)
            : pending
                ? null
                : context.read<DockerCubit>().refresh,
        child: Column(children: [
          Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4),
              child: SizedBox(
                  height: 48,
                  child: Row(children: [
                    GlassGlyph(
                        project
                            ? Icons.layers_outlined
                            : CupertinoIcons.cube_box,
                        const Color(0xff2287ff),
                        size: 30),
                    const SizedBox(width: 7),
                    Expanded(
                        child: FittedBox(
                            fit: BoxFit.scaleDown,
                            alignment: Alignment.centerLeft,
                            child: Text(title,
                                style: theme.textTheme.titleMedium
                                    ?.copyWith(fontWeight: FontWeight.w700)))),
                    if (readable)
                      const Icon(CupertinoIcons.chevron_right, size: 12)
                  ]))),
          if (!readable)
            ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 62),
                child: Center(
                    child: Text(_problem(context, status),
                        textAlign: TextAlign.center,
                        style: theme.textTheme.bodySmall)))
          else ...[
            Row(children: [
              for (final group in [
                DockerGroup.running,
                DockerGroup.abnormal,
                DockerGroup.stopped
              ])
                Expanded(
                    child: InkWell(
                        onTap: () => open(group),
                        borderRadius: BorderRadius.circular(12),
                        child: Padding(
                            padding: const EdgeInsets.symmetric(vertical: 7),
                            child: Column(children: [
                              Builder(builder: (_) {
                                final n =
                                    grouped.where((g) => g == group).length;
                                return Text('$n',
                                    style: theme.textTheme.titleLarge?.copyWith(
                                        fontWeight: FontWeight.w700,
                                        fontFeatures: const [
                                          FontFeature.tabularFigures()
                                        ],
                                        color: n > 0 &&
                                                group == DockerGroup.abnormal
                                            ? theme.colorScheme.error
                                            : null));
                              }),
                              const SizedBox(height: 3),
                              FittedBox(
                                  fit: BoxFit.scaleDown,
                                  child: Text(_groupName(context, group),
                                      style: theme.textTheme.bodySmall))
                            ]))))
            ]),
            if (other > 0)
              TextButton(
                  onPressed: () => open(DockerGroup.other),
                  child: Text(
                      '${_groupName(context, DockerGroup.other)} · $other'))
          ]
        ]));
  }
}

String _memory(num bytes) {
  if (bytes >= 1073741824) {
    return '${(bytes / 1073741824).toStringAsFixed(2)} GiB';
  }
  if (bytes >= 1048576) return '${(bytes / 1048576).round()} MiB';
  if (bytes >= 1024) return '${(bytes / 1024).round()} KiB';
  return '$bytes B';
}

class _ResourcePanel extends StatelessWidget {
  const _ResourcePanel(this.state, this.running);
  final DockerState state;
  final List<DockerContainer> running;
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final s = state;
    final completeCpu = running.every((c) => s.resources[c.id]?.cpu != null);
    final completeMemory =
        running.every((c) => s.resources[c.id]?.memory != null);
    final top = completeCpu
        ? running.reduce((a, b) =>
            s.resources[a.id]!.cpu! >= s.resources[b.id]!.cpu! ? a : b)
        : null;
    final bytes = completeMemory
        ? running.fold<int>(0, (n, c) => n + s.resources[c.id]!.memory!)
        : null;
    Widget metric(String name, String value, String note, List<double> points,
            Color color) =>
        Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(name, style: theme.textTheme.bodySmall),
          const SizedBox(height: 6),
          FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(value,
                  style: theme.textTheme.headlineSmall?.copyWith(
                      fontWeight: FontWeight.bold,
                      fontFeatures: const [FontFeature.tabularFigures()]))),
          if (points.length >= 2)
            ExcludeSemantics(
                child: SizedBox(
                    width: double.infinity,
                    height: 46,
                    child: CustomPaint(painter: _Trend(points, color)))),
          const SizedBox(height: 5),
          Text(note,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.bodySmall)
        ]);
    return GlassPanel(
        radius: 21,
        padding: GlassLayout.inset,
        child:
            Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(context.textFor('运行容器用量', 'Running container usage'),
              style: theme.textTheme.titleSmall
                  ?.copyWith(fontWeight: FontWeight.w700)),
          if (s.resourcesStatus != DockerStatus.ready)
            _Notice(_problem(context, s.resourcesStatus))
          else if (top == null && bytes == null)
            _Notice(context.textFor('缺少完整采样，查看容器了解单项用量',
                'Incomplete sample. See individual containers.'))
          else ...[
            const SizedBox(height: 16),
            Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Expanded(
                  child: metric(
                      context.textFor('CPU 最高', 'Peak CPU'),
                      top == null
                          ? '—'
                          : '${s.resources[top.id]!.cpu!.toStringAsFixed(1)}%',
                      top?.name ?? '—',
                      s.cpuHistory,
                      theme.colorScheme.primary)),
              const SizedBox(width: 20),
              Expanded(
                  child: metric(
                      context.textFor('内存合计', 'Memory used'),
                      bytes == null ? '—' : _memory(bytes),
                      context.textFor('${running.length} 个容器',
                          '${running.length} containers'),
                      s.memoryHistory,
                      const Color(0xff139c82)))
            ])
          ]
        ]));
  }
}

class _Trend extends CustomPainter {
  const _Trend(this.values, this.color);
  final List<double> values;
  final Color color;
  @override
  void paint(Canvas canvas, Size size) {
    final peak = values.reduce((a, b) => a > b ? a : b);
    final path = Path();
    for (var i = 0; i < values.length; i++) {
      final x = size.width * i / (values.length - 1);
      final y = size.height -
          5 -
          (peak == 0 ? 0 : values[i] / peak) * (size.height - 12);
      if (i == 0) {
        path.moveTo(x, y);
      } else {
        path.lineTo(x, y);
      }
    }
    canvas.drawPath(
        path,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2
          ..strokeJoin = StrokeJoin.round
          ..color = color);
  }

  @override
  bool shouldRepaint(_Trend old) => old.values != values || old.color != color;
}
