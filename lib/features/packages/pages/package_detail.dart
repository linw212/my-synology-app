part of 'packages_page.dart';

class _PackageIcon extends StatelessWidget {
  const _PackageIcon(this.id, this.data);
  final String id;
  final Uint8List? data;
  @override
  Widget build(BuildContext context) {
    final (icon, color) = switch (id.toLowerCase()) {
      'audiostation' => (CupertinoIcons.music_note_2, 0xff8052df),
      'synologyphotos' || 'photostation' => (
          CupertinoIcons.photo_fill,
          0xffed516e
        ),
      'downloadstation' => (CupertinoIcons.arrow_down_circle_fill, 0xff14a481),
      'filestation' => (CupertinoIcons.folder_fill, 0xff177def),
      'surveillancestation' => (CupertinoIcons.video_camera_solid, 0xff565bb3),
      'hyperbackup' => (CupertinoIcons.cloud_upload_fill, 0xff3875b6),
      _ => (CupertinoIcons.cube_box_fill, 0xff5578be)
    };
    final fallback = GlassGlyph(icon, Color(color), size: 44);

    if (data == null) return fallback;
    return ClipRRect(
        borderRadius: BorderRadius.circular(11),
        child: Image.memory(data!,
            width: 44,
            height: 44,
            cacheWidth: 126,
            errorBuilder: (_, __, ___) => fallback));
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
                    _PackageIcon(id, p?.icon ?? e?.icon),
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
                  ],
                  if (p == null)
                    Text(guide(s, e)
                        ? label('在 DSM 套件中心搜索「$name」，核对来源与依赖后选择安装，并按向导操作。',
                            'Search for $name in DSM Package Center. Check the source and dependencies, then select Install and follow the wizard.')
                        : label('无法确认安装状态，请在 DSM 套件中心核对。',
                            'Verify installation status in DSM Package Center.')),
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
}
