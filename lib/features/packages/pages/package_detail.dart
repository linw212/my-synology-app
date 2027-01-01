part of 'packages_page.dart';

class _PackageIcon extends StatelessWidget {
  const _PackageIcon(this.id, this.data, this.remote, this.category, this.size);
  final List<Future<Uint8List?>? Function()> remote;
  final String category;
  final double size;
  final String id;
  final Uint8List? data;
  @override
  Widget build(BuildContext context) {
    final (icon, color) = switch (id.toLowerCase()) {
      'notestation' => (Icons.sticky_note_2_rounded, 0xffe59a16),
      'audiostation' => (CupertinoIcons.music_note_2, 0xff8052df),
      'synologyphotos' || 'photostation' => (
          CupertinoIcons.photo_fill,
          0xffed516e
        ),
      'downloadstation' => (CupertinoIcons.arrow_down_circle_fill, 0xff14a481),
      'filestation' => (CupertinoIcons.folder_fill, 0xff177def),
      'surveillancestation' => (CupertinoIcons.video_camera_solid, 0xff565bb3),
      'hyperbackup' => (CupertinoIcons.cloud_upload_fill, 0xff3875b6),
      'containermanager' || 'docker' => (Icons.view_in_ar_rounded, 0xff177def),
      'videostation' => (CupertinoIcons.film_fill, 0xff565bb3),
      'synologydrive' || 'cloudsync' => (CupertinoIcons.cloud_fill, 0xff177def),
      _ => switch (category.toLowerCase()) {
          'multimedia' || '多媒体' => (
              CupertinoIcons.play_circle_fill,
              0xff8052df
            ),
          'backup' || '备份' => (CupertinoIcons.cloud_upload_fill, 0xff3875b6),
          'business' || '商业' => (CupertinoIcons.briefcase_fill, 0xff5578be),
          'security' || '安全' || '安全性' => (CupertinoIcons.lock_fill, 0xff14a481),
          'productivity' || '工作效率' => (
              CupertinoIcons.checkmark_seal_fill,
              0xff177def
            ),
          'devtools' || '开发工具' => (CupertinoIcons.hammer_fill, 0xff565bb3),
          'management_tools' || '管理' => (CupertinoIcons.gear_solid, 0xff5578be),
          'utilities' || '实用工具' => (CupertinoIcons.wrench_fill, 0xff5578be),
          _ => (CupertinoIcons.cube_box_fill, 0xff5578be)
        }
    };
    final fallback = GlassGlyph(icon, Color(color), size: size);
    Widget render(Uint8List? bytes) {
      if (bytes == null) return fallback;
      return ClipRRect(
          borderRadius: BorderRadius.circular(size * .25),
          child: ColoredBox(
              color: Theme.of(context).colorScheme.surfaceContainerHigh,
              child: Image.memory(bytes,
                  width: size,
                  height: size,
                  fit: BoxFit.contain,
                  cacheWidth: 160,
                  cacheHeight: 160,
                  excludeFromSemantics: true,
                  errorBuilder: (_, __, ___) => fallback)));
    }

    // Keep the cache's Future identity across rebuilds and start each
    // subsequent request only after the previous candidate has failed.
    Widget attempt(int index) {
      if (index == remote.length) return fallback;
      final future = remote[index]();
      if (future == null) return attempt(index + 1);
      return FutureBuilder<Uint8List?>(
          key: ObjectKey(future),
          future: future,
          builder: (_, snapshot) {
            if (snapshot.connectionState != ConnectionState.done) {
              return fallback;
            }
            final bytes = snapshot.data;
            return bytes == null || bytes.isEmpty
                ? attempt(index + 1)
                : render(bytes);
          });
    }

    return data == null ? attempt(0) : render(data);
  }
}

class _Status extends StatelessWidget {
  const _Status(this.status);
  final PackageStatus status;
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final color = switch (status) {
      PackageStatus.running => theme.brightness == Brightness.dark
          ? const Color(0xff67edbb)
          : const Color(0xff007052),
      PackageStatus.pending => theme.colorScheme.primary,
      _ => theme.colorScheme.onSurfaceVariant
    };
    return Row(mainAxisSize: MainAxisSize.min, children: [
      Icon(CupertinoIcons.circle_fill, size: 7, color: color),
      const SizedBox(width: 5),
      Flexible(
          child: Text(context.tr(status.label),
              style: theme.textTheme.labelMedium?.copyWith(color: color)))
    ]);
  }
}

class _History extends StatelessWidget {
  const _History(this.records);
  final List<PackageRecord> records;
  @override
  Widget build(BuildContext context) {
    final local = MaterialLocalizations.of(context);
    final theme = Theme.of(context);
    return SafeArea(
        top: false,
        child: ListView(shrinkWrap: true, padding: GlassLayout.page, children: [
          Row(children: [
            Expanded(
                child: Text(context.tr('操作记录'),
                    style: theme.textTheme.titleLarge)),
            const CloseButton(),
          ]),
          if (records.isEmpty)
            Padding(
                padding: GlassLayout.inset,
                child: Center(child: Text(context.tr('暂无操作记录')))),
          for (final record in records)
            GlassPanel(
                margin: GlassLayout.row,
                child: ListTile(
                    leading: Icon(
                        record.success
                            ? CupertinoIcons.checkmark_circle_fill
                            : CupertinoIcons.exclamationmark_circle,
                        color: record.success
                            ? theme.colorScheme.primary
                            : theme.colorScheme.error),
                    title: Text(record.name),
                    subtitle: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(context.tr(record.message)),
                          const SizedBox(height: 4),
                          Text(
                              [
                                context.tr(switch (record.action) {
                                  'start' => '启动',
                                  'stop' => '停止',
                                  'install' => '安装',
                                  'upgrade' => '更新',
                                  _ => '重启'
                                }),
                                local.formatShortDate(record.time.toLocal()),
                                local.formatTimeOfDay(TimeOfDay.fromDateTime(
                                    record.time.toLocal()))
                              ].join(' · '),
                              style: theme.textTheme.bodySmall)
                        ])))
        ]));
  }
}

extension _Detail on _PackagesPageState {
  Widget packageIconFor(String id, NasPackage? item, CatalogEntry? entry,
      {double size = 44}) {
    final bytes = item?.icon ??
        entry?.icon ??
        (item?.iconPath != null ? cubit.cachedIcon(item!.iconPath!) : null) ??
        (entry?.iconPath != null ? cubit.cachedIcon(entry!.iconPath!) : null) ??
        (item != null ? cubit.cachedInstalledThumb(item) : null) ??
        (entry != null ? cubit.cachedCatalogThumb(entry) : null);
    final remote = <Future<Uint8List?>? Function()>[
      if (item?.iconPath case final path?) () => cubit.loadIcon(path),
      if (entry?.iconPath case final path?) () => cubit.loadIcon(path),
      if (item != null) () => cubit.loadInstalledThumb(item),
      if (entry != null) () => cubit.loadCatalogThumb(entry),
    ];
    return _PackageIcon(id, bytes, remote, entry?.category ?? '', size);
  }

  Widget detail(
      String id, CatalogEntry? entry, PackageState s, VoidCallback close) {
    final installed = s.list?.find(id);
    final p =
        installed != null && (entry == null || s.entryFor(installed) == entry)
            ? installed
            : null;
    final e = entry != null
        ? (s.catalog?.entries.contains(entry) == true ? entry : null)
        : (p == null ? null : s.entryFor(p));
    final name = p?.name ?? e?.name ?? id;
    final stop = p?.action == 'stop';
    final theme = Theme.of(context);
    final evidence = p == null ? UpdateEvidence.unknown : s.evidence(p);
    void change(bool restart) {
      close();
      _confirm(p!, restart: restart);
    }

    return SafeArea(
        top: false,
        child: SingleChildScrollView(
            padding: GlassLayout.page,
            child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(children: [
                    packageIconFor(id, p, e, size: 56),
                    const SizedBox(width: 12),
                    Expanded(
                        child: Text(name, style: theme.textTheme.titleLarge)),
                    CloseButton(onPressed: close)
                  ]),
                  if (p != null) _Status(p.status),
                  const SizedBox(height: 16),
                  GlassPanel(
                      padding: GlassLayout.inset,
                      child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            for (final (key, value) in [
                              ('套件标识', id),
                              ('版本', p?.version ?? e?.version ?? ''),
                              (
                                '发布者',
                                p != null && p.publisher.isNotEmpty
                                    ? p.publisher
                                    : e?.publisher ?? ''
                              ),
                              if (e != null)
                                (
                                  label('来源', 'Source'),
                                  [
                                    source(e.source),
                                    if (e.sourceId.isNotEmpty) e.sourceId
                                  ].join(' · ')
                                ),
                              ('安装位置', p?.location ?? ''),
                              (
                                '关联套件',
                                {...?p?.dependencies, ...?e?.dependencies}
                                    .join(' · ')
                              ),
                              (
                                '说明',
                                p != null && p.description.isNotEmpty
                                    ? p.description
                                    : e?.description ?? ''
                              ),
                            ])
                              if (value.isNotEmpty)
                                Padding(
                                    padding:
                                        const EdgeInsets.symmetric(vertical: 6),
                                    child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(context.tr(key),
                                              style: theme.textTheme.bodySmall),
                                          Text(value)
                                        ]))
                          ])),
                  const SizedBox(height: 18),
                  if (p != null &&
                      (evidence == UpdateEvidence.confirmed ||
                          evidence == UpdateEvidence.newer)) ...[
                    Text(
                        [
                          evidence == UpdateEvidence.confirmed
                              ? context.tr('可更新')
                              : label('发现较新版本', 'Newer version found'),
                          s.versionFor(p)
                        ].join(' '),
                        style: theme.textTheme.titleMedium),
                    if (notes(p, e).isNotEmpty) Text(notes(p, e)),
                    Text(context.tr('请在 DSM 套件中心查看并安装更新。')),
                    if (cubit.canUpgrade(p))
                      FilledButton(
                        onPressed: () {
                          close();
                          _confirmUpgrade(p, s.versionFor(p));
                        },
                        child: Text(context.tr('更新套件')),
                      ),
                  ],
                  if (p == null) ...[
                    Text(guide(s, e)
                        ? label('在 DSM 套件中心搜索「$name」，核对来源与依赖后选择安装，并按向导操作。',
                            'Search for $name in DSM Package Center. Check the source and dependencies, then select Install and follow the wizard.')
                        : label('无法确认安装状态，请在 DSM 套件中心核对。',
                            'Verify installation status in DSM Package Center.')),
                    if (e != null && cubit.canInstall(e))
                      FilledButton(
                        onPressed: () {
                          close();
                          _confirmInstall(e);
                        },
                        child: Text(context.tr('安装套件')),
                      ),
                  ],
                  if (p != null &&
                      p.status == PackageStatus.running &&
                      !canOpenPackage(context, p.id))
                    Text(label('当前账号或应用不支持直接打开此套件。',
                        'This package cannot be opened directly with this account or app.')),
                  if (p != null && canOpen(s, p))
                    OutlinedButton(
                        onPressed: () {
                          close();
                          openPackageApp(context, id);
                        },
                        child: Text(context.tr('打开'))),
                  if (p != null && s.canChange(p)) ...[
                    if (stop)
                      OutlinedButton(
                          onPressed: () => change(true),
                          child: Text(context.tr('重启套件'))),
                    FilledButton(
                        style: stop
                            ? FilledButton.styleFrom(
                                backgroundColor: theme.colorScheme.error,
                                foregroundColor: theme.colorScheme.onError)
                            : null,
                        onPressed: () => change(false),
                        child: Text(context.tr(stop ? '停止套件' : '启动套件')))
                  ] else if (p != null) ...[
                    Text(context.tr(s.list?.control != true
                        ? '当前 DSM 未提供启停接口，仅可查看'
                        : p.status == PackageStatus.pending ||
                                p.status == PackageStatus.unknown
                            ? '状态不明确，请刷新后再试'
                            : !p.startable
                                ? '此套件未声明可启停，仅可查看'
                                : '请先刷新套件状态')),
                    TextButton(
                        onPressed: s.busy ? null : cubit.load,
                        child: Text(context.tr('刷新')))
                  ]
                ])));
  }

  String _installFeedback(PackageInstallResult result,
          {required bool upgrade}) =>
      context.tr(switch (result) {
        PackageInstallResult.confirmed => upgrade ? '套件已更新' : '套件已安装',
        PackageInstallResult.pending => '操作结果尚未确认，请刷新查看，勿重复操作',
        PackageInstallResult.busy => '另一个操作正在进行，请稍后再试',
        PackageInstallResult.changed => '套件状态已变化，请重新查看',
        PackageInstallResult.rejected => 'DSM 不支持此安装或更新请求',
        PackageInstallResult.denied => '当前账号没有访问权限，请检查 NAS 授权',
        PackageInstallResult.requiresDsmWizard => '此套件需要许可或安装向导，请前往 DSM 完成',
        PackageInstallResult.dependencyConflict => '存在依赖冲突，请前往 DSM 套件中心处理',
        PackageInstallResult.insufficientSpace => '目标存储空间不足，请前往 DSM 核对',
        PackageInstallResult.failed =>
          upgrade ? '套件更新未完成，请前往 DSM 查看' : '套件安装未完成，请前往 DSM 查看',
        PackageInstallResult.expired => '登录已失效，请重新登录',
      });

  Future<void> _showInstallResult(String title, PackageInstallResult result,
      {required bool upgrade}) async {
    if (!mounted) return;
    await showDialog<void>(
      context: context,
      builder: (dialog) => GlassAlert(
        title: Text(title),
        content: Text(_installFeedback(result, upgrade: upgrade)),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialog),
            child: Text(context.tr('关闭')),
          ),
        ],
      ),
    );
  }

  Future<void> _confirmInstall(CatalogEntry entry) async {
    final volume = await showDialog<String>(
      context: context,
      builder: (_) => _InstallPackageDialog(
        entry: entry,
        volumes: cubit.knownVolumes,
        sourceLabel: source(entry.source),
      ),
    );
    if (volume == null || !mounted) return;
    final result = await cubit.installPackage(entry, volumePath: volume);
    await _showInstallResult(entry.name, result, upgrade: false);
  }

  Future<void> _confirmUpgrade(NasPackage item, String targetVersion) async {
    final managesDocker =
        const {'ContainerManager', 'Docker'}.contains(item.id);
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialog) => GlassAlert(
        title: Text(context.tr('更新套件？')),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(item.name, style: Theme.of(dialog).textTheme.titleMedium),
            Text(
              [item.version, if (targetVersion.isNotEmpty) targetVersion]
                  .join(' → '),
              style: Theme.of(dialog).textTheme.bodySmall,
            ),
            const SizedBox(height: 12),
            if (managesDocker)
              Text(
                context.english
                    ? 'This may interrupt all container services on this NAS.'
                    : '可能中断此 NAS 上的所有容器服务。',
                textAlign: TextAlign.center,
              ),
            Text(
              context.tr('更新期间套件服务将暂时中断，请在确认来源后继续。'),
              textAlign: TextAlign.center,
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialog, false),
            child: Text(context.tr('取消')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialog, true),
            child: Text(context.tr('更新')),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    final result = await cubit.upgradePackage(item);
    await _showInstallResult(item.name, result, upgrade: true);
  }
}

class _InstallPackageDialog extends StatefulWidget {
  const _InstallPackageDialog({
    required this.entry,
    required this.volumes,
    required this.sourceLabel,
  });
  final CatalogEntry entry;
  final List<String> volumes;
  final String sourceLabel;

  @override
  State<_InstallPackageDialog> createState() => _InstallPackageDialogState();
}

class _InstallPackageDialogState extends State<_InstallPackageDialog> {
  late final TextEditingController _volume = TextEditingController(
    text: widget.volumes.isNotEmpty ? widget.volumes.first : '/volume1',
  );

  @override
  void dispose() {
    _volume.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final selected = _volume.text.trim();
    final valid = installVolumePattern.hasMatch(selected) &&
        widget.volumes.contains(selected);
    final theme = Theme.of(context);
    return GlassAlert(
      title: Text(context.tr('安装套件？')),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            widget.entry.name,
            style: theme.textTheme.titleMedium,
            textAlign: TextAlign.center,
          ),
          Text(
            [
              widget.entry.id,
              if (widget.entry.version.isNotEmpty) widget.entry.version,
              widget.sourceLabel,
            ].join(' · '),
            style: theme.textTheme.bodySmall,
            textAlign: TextAlign.center,
          ),
          if (widget.entry.dependencies.isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(
              '${context.tr('关联套件')}: ${widget.entry.dependencies.join(' · ')}',
              style: theme.textTheme.bodySmall,
              textAlign: TextAlign.center,
            ),
          ],
          const SizedBox(height: 12),
          Text(
            context.tr('选择安装卷'),
            style: theme.textTheme.labelLarge,
            textAlign: TextAlign.start,
          ),
          if (widget.volumes.isNotEmpty) ...[
            const SizedBox(height: 6),
            Wrap(
              spacing: 8,
              runSpacing: 4,
              children: [
                for (final v in widget.volumes)
                  ChoiceChip(
                    materialTapTargetSize: MaterialTapTargetSize.padded,
                    label: Text(v),
                    selected: selected == v,
                    showCheckmark: false,
                    onSelected: (_) => setState(() => _volume.text = v),
                  ),
              ],
            ),
          ],
          const SizedBox(height: 8),
          TextField(
            controller: _volume,
            onChanged: (_) => setState(() {}),
            decoration: InputDecoration(
              hintText: '/volume1',
              errorText: valid ? null : context.tr('请输入有效的卷路径，例如 /volume1'),
            ),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(context.tr('取消')),
        ),
        FilledButton(
          onPressed: valid ? () => Navigator.pop(context, selected) : null,
          child: Text(context.tr('安装')),
        ),
      ],
    );
  }
}
