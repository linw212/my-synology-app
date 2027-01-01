part of 'docker_page.dart';

class _Sheet extends StatelessWidget {
  const _Sheet({required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(10, 0, 10, 10),
        child: Align(
          alignment: Alignment.bottomCenter,
          heightFactor: 1,
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxWidth: 520,
              maxHeight: MediaQuery.sizeOf(context).height * 0.82,
            ),
            child: GlassPanel(
              blur: true,
              radius: 30,
              padding: const EdgeInsets.fromLTRB(18, 12, 18, 20),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 44,
                    height: 5,
                    margin: const EdgeInsets.only(bottom: 12),
                    decoration: BoxDecoration(
                      color: theme.colorScheme.outlineVariant,
                      borderRadius: BorderRadius.circular(3),
                    ),
                  ),
                  Flexible(
                    child: SingleChildScrollView(child: child),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

String _serviceLabel(BuildContext c, DockerService service) =>
    switch (service) {
      DockerService.running => c.textFor('运行中', 'Running'),
      DockerService.stopped => c.textFor('已停止', 'Stopped'),
      DockerService.missing => c.textFor('当前账号未发现套件', 'Package not visible'),
      DockerService.unknown => c.textFor('无法确认服务状态', 'Unable to verify'),
    };

void _settings(
  BuildContext context,
  DockerCubit cubit,
  ValueChanged<String?>? onPackages,
) {
  _detailSheet(context, (ctx, s) {
    final theme = Theme.of(ctx);
    final serviceColor = switch (s.service) {
      DockerService.running => _color(ctx, DockerGroup.running),
      DockerService.stopped => theme.colorScheme.error,
      _ => theme.colorScheme.onSurfaceVariant,
    };
    const options = [
      (5, '5 秒', '5s'),
      (15, '15 秒', '15s'),
      (30, '30 秒', '30s'),
      (0, '手动', 'Manual'),
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                ctx.textFor('Docker 设置', 'Docker settings'),
                style: theme.textTheme.titleLarge,
              ),
            ),
            const CloseButton(),
          ],
        ),
        const SizedBox(height: 12),
        GlassPanel(
          radius: 18,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              InkWell(
                borderRadius: const BorderRadius.vertical(
                  top: Radius.circular(18),
                ),
                onTap: onPackages == null
                    ? null
                    : () {
                        Navigator.pop(ctx);
                        onPackages(s.packageId);
                      },
                child: ConstrainedBox(
                  constraints: const BoxConstraints(minHeight: 52),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 12,
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            ctx.textFor('服务状态', 'Service status'),
                            style: theme.textTheme.titleSmall
                                ?.copyWith(fontWeight: FontWeight.w600),
                          ),
                        ),
                        Text(
                          _serviceLabel(ctx, s.service),
                          style: theme.textTheme.bodyMedium?.copyWith(
                            color: serviceColor,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        if (onPackages != null) ...[
                          const SizedBox(width: 6),
                          const Icon(CupertinoIcons.chevron_right, size: 14),
                        ],
                      ],
                    ),
                  ),
                ),
              ),
              if (s.volume != null && s.volume!.isNotEmpty) ...[
                const Divider(height: 1, indent: 16, endIndent: 16),
                ConstrainedBox(
                  constraints: const BoxConstraints(minHeight: 52),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 12,
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            ctx.textFor('套件位置', 'Package volume'),
                            style: theme.textTheme.titleSmall
                                ?.copyWith(fontWeight: FontWeight.w600),
                          ),
                        ),
                        Text(
                          s.volume!,
                          style: theme.textTheme.bodyMedium?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
              const Divider(height: 1, indent: 16, endIndent: 16),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      ctx.textFor('资源刷新', 'Resource refresh'),
                      style: theme.textTheme.titleSmall
                          ?.copyWith(fontWeight: FontWeight.w600),
                    ),
                    const SizedBox(height: 10),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        for (final (seconds, zh, en) in options)
                          Semantics(
                            selected: s.interval == seconds,
                            button: true,
                            child: ChoiceChip(
                              materialTapTargetSize:
                                  MaterialTapTargetSize.padded,
                              label: Text(ctx.textFor(zh, en)),
                              selected: s.interval == seconds,
                              showCheckmark: false,
                              onSelected: (_) => cubit.setInterval(seconds),
                            ),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        GlassPanel(
          radius: 18,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              InkWell(
                borderRadius: const BorderRadius.vertical(
                  top: Radius.circular(18),
                ),
                onTap: !_canReadLists(s)
                    ? null
                    : () {
                        Navigator.pop(ctx);
                        if (context.mounted) _openDockerEvents(context);
                      },
                child: ConstrainedBox(
                  constraints: const BoxConstraints(minHeight: 52),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 12,
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            ctx.textFor('事件日志', 'Event logs'),
                            style: theme.textTheme.titleSmall?.copyWith(
                              fontWeight: FontWeight.w600,
                              color: _canReadLists(s)
                                  ? null
                                  : theme.colorScheme.onSurfaceVariant,
                            ),
                          ),
                        ),
                        const Icon(CupertinoIcons.chevron_right, size: 14),
                      ],
                    ),
                  ),
                ),
              ),
              const Divider(height: 1, indent: 16, endIndent: 16),
              InkWell(
                borderRadius: const BorderRadius.vertical(
                  bottom: Radius.circular(18),
                ),
                onTap: !_canReadLists(s)
                    ? null
                    : () {
                        Navigator.pop(ctx);
                        if (context.mounted) _showDockerGpu(context);
                      },
                child: ConstrainedBox(
                  constraints: const BoxConstraints(minHeight: 52),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 12,
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            ctx.textFor('GPU 信息', 'GPU info'),
                            style: theme.textTheme.titleSmall?.copyWith(
                              fontWeight: FontWeight.w600,
                              color: _canReadLists(s)
                                  ? null
                                  : theme.colorScheme.onSurfaceVariant,
                            ),
                          ),
                        ),
                        const Icon(CupertinoIcons.chevron_right, size: 14),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        Text(
          ctx.textFor(
            '服务启停请前往套件中心。套件位置仅指安装卷，不含容器数据迁移或开机自启设置。',
            'Manage service start and stop in Package Center. Volume refers only to the package install location.',
          ),
          style: theme.textTheme.bodySmall?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
      ],
    );
  });
}

void _showDockerGpu(BuildContext context) =>
    _detailSheet(context, (_, state) => const _DockerGpuSheet());

class _DockerGpuSheet extends StatefulWidget {
  const _DockerGpuSheet();

  @override
  State<_DockerGpuSheet> createState() => _DockerGpuSheetState();
}

class _DockerGpuSheetState extends State<_DockerGpuSheet> {
  late final cubit = context.read<DockerCubit>();
  DockerGpuSession? _session;
  DockerGpuInfo? _info;
  DockerStatus _status = DockerStatus.loading;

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
    _info = null;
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
    final request = _session = cubit.repository.openGpuInfo();
    void reset() {
      _info = null;
      _status = DockerStatus.loading;
    }

    if (notify) {
      setState(reset);
    } else {
      reset();
    }
    try {
      final result = await request.load();
      if (!mounted ||
          request != _session ||
          cubit.isClosed ||
          !_canReadLists(cubit.state)) {
        return;
      }
      setState(() {
        _info = result;
        _status = DockerStatus.ready;
      });
    } catch (e) {
      if (!mounted || request != _session || cubit.isClosed) return;
      final failure = request.failure(e);
      setState(() => _status = failure);
      if (failure == DockerStatus.expired) cubit.reportSessionError(e);
    }
  }

  String _flag(BuildContext context, bool? value) => switch (value) {
        true => context.textFor('是', 'Yes'),
        false => context.textFor('否', 'No'),
        null => context.textFor('未知', 'Unknown'),
      };

  Widget _row(ThemeData theme, String label, String value,
          {bool tabular = false}) =>
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        child: Row(
          children: [
            Expanded(
              child: Text(
                label,
                style: theme.textTheme.titleSmall
                    ?.copyWith(fontWeight: FontWeight.w600),
              ),
            ),
            const SizedBox(width: 12),
            Flexible(
              child: Text(
                value,
                textAlign: TextAlign.end,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                  fontFeatures:
                      tabular ? const [FontFeature.tabularFigures()] : null,
                ),
              ),
            ),
          ],
        ),
      );

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final info = _info;
    final canRead = _canReadLists(cubit.state);
    return BlocListener<DockerCubit, DockerState>(
      listener: (_, s) {
        if (!_canReadLists(s)) setState(() => _invalidate(s));
      },
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  context.textFor('GPU 信息', 'GPU info'),
                  style: theme.textTheme.titleLarge,
                ),
              ),
              if (_status != DockerStatus.loading && canRead)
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
          const SizedBox(height: 12),
          if (_status == DockerStatus.idle)
            _Notice(context.textFor(
                '数据已失效，请关闭后重新打开。', 'Data unavailable. Close and reopen.'))
          else if (info == null)
            _Notice(
              _problem(context, _status),
              action: _status == DockerStatus.failed ? context.tr('重试') : null,
              onTap: _load,
            )
          else
            GlassPanel(
              radius: 18,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _row(theme, context.textFor('机型支持', 'Model support'),
                      _flag(context, info.modelSupported)),
                  const Divider(height: 1, indent: 16, endIndent: 16),
                  _row(theme, context.textFor('检测到 GPU', 'GPU detected'),
                      _flag(context, info.detected)),
                  const Divider(height: 1, indent: 16, endIndent: 16),
                  _row(theme, context.textFor('驱动兼容', 'Compatibility'),
                      _flag(context, info.compatible)),
                  const Divider(height: 1, indent: 16, endIndent: 16),
                  _row(
                    theme,
                    context.textFor('驱动版本', 'Driver version'),
                    info.driverVersion.isEmpty ? '—' : info.driverVersion,
                    tabular: true,
                  ),
                  const Divider(height: 1, indent: 16, endIndent: 16),
                  _row(
                    theme,
                    context.textFor('CUDA 版本', 'CUDA version'),
                    info.cudaVersion.isEmpty ? '—' : info.cudaVersion,
                    tabular: true,
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}
