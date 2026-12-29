part of 'page.dart';

const _types = {
  'movie': '电影',
  'series': '电视剧',
  'anime': '动漫',
  'documentary': '纪录片',
  'other': '其他'
};

Future<String?> _choose(BuildContext context, CinemaCubit c) =>
    showModalBottomSheet<String>(
        context: context,
        useSafeArea: true,
        isScrollControlled: true,
        builder: (_) => _Folders(c));

Future<void> _chooseBase(BuildContext context, CinemaCubit c) async {
  final path = await _choose(context, c);
  if (path != null && context.mounted) await c.changeBase(path);
}

class _Folders extends StatefulWidget {
  const _Folders(this.c);
  final CinemaCubit c;
  @override
  State<_Folders> createState() => _FoldersState();
}

class _FoldersState extends State<_Folders> {
  String? path;
  late Future<List<String>> folders = widget.c.folders(null);
  void go(String? p) => setState(() {
        path = p;
        folders = widget.c.folders(p);
      });
  @override
  Widget build(BuildContext context) {
    final p = path;
    return SafeArea(
        child: SizedBox(
            height: MediaQuery.sizeOf(context).height * .75,
            child: Column(children: [
              ListTile(
                  leading: IconButton(
                      icon: const Icon(Icons.arrow_upward),
                      onPressed: p == null
                          ? null
                          : () => go(p.lastIndexOf('/') == 0
                              ? null
                              : p.substring(0, p.lastIndexOf('/')))),
                  title: Text(p ?? context.tr('共享文件夹')),
                  trailing:
                      CloseButton(onPressed: () => Navigator.pop(context))),
              Expanded(
                  child: FutureBuilder(
                      future: folders,
                      builder: (_, snap) {
                        if (snap.connectionState != ConnectionState.done) {
                          return const Center(
                              child: CircularProgressIndicator());
                        }
                        if (snap.hasError) {
                          return Center(
                              child: TextButton(
                                  onPressed: () => go(p),
                                  child: Text(context.tr('无法读取，点击重试'))));
                        }
                        final rows = snap.requireData;
                        return Column(children: [
                          Expanded(
                              child: rows.isEmpty
                                  ? Center(child: Text(context.tr('没有子目录')))
                                  : ListView.builder(
                                      itemCount: rows.length,
                                      itemBuilder: (_, i) => ListTile(
                                          leading:
                                              const Icon(Icons.folder_rounded),
                                          title: Text(rows[i].split('/').last),
                                          onTap: () => go(rows[i])))),
                          if (p != null)
                            FilledButton(
                                onPressed: () => Navigator.pop(context, p),
                                child: Text(context.tr('选择当前目录'))),
                          const SizedBox(height: 12)
                        ]);
                      }))
            ])));
  }
}

class _Manage extends StatelessWidget {
  const _Manage(this.c);
  final CinemaCubit c;
  @override
  Widget build(BuildContext context) =>
      ListView(padding: const EdgeInsets.all(16), children: [
        GlassPanel(
            child: ListTile(
                leading: const Icon(Icons.dns_outlined),
                title: Text(context.tr('配置目录')),
                subtitle: Text(c.base),
                trailing: const Icon(Icons.chevron_right),
                onTap: c.saving ? null : () => _chooseBase(context, c))),
        Padding(
            padding: const EdgeInsets.symmetric(vertical: 14),
            child: Text(context.tr(c.manager
                ? '请在 DSM 将配置目录设为仅管理员可写，读取范围不得超过媒体目录。'
                : '当前为只读。请选择管理员共享的配置目录，或检查 DSM 管理身份与写入权限。'))),
        if (c.manager)
          FilledButton.icon(
              onPressed: c.saving ? null : () => _edit(context, c),
              icon: const Icon(Icons.add),
              label: Text(context.tr('添加媒体库'))),
        for (final s in c.managedSources)
          GlassPanel(
              margin: const EdgeInsets.only(top: 12),
              child: ListTile(
                  title: Text(s.missing
                      ? '${s.name} · ${context.tr("目录不存在")}'
                      : s.name),
                  subtitle: Text(
                      '${context.tr(_types[s.type]!)} · ${c.items.where((e) => e.source == s.id).length}\n${s.path}${s.conflict ? '\n${context.tr("版本冲突，请核对后重新发布")}' : ''}'),
                  trailing: c.manager
                      ? Icon(s.missing
                          ? Icons.delete_outline
                          : Icons.edit_outlined)
                      : null,
                  onTap: !c.manager || c.saving
                      ? null
                      : () => _edit(context, c, s))),
        if (c.saving) const LinearProgressIndicator(),
      ]);
}

Future<void> _edit(BuildContext context, CinemaCubit c,
    [CinemaSource? old]) async {
  var name = old?.name ?? '';
  var order = '${old?.order ?? c.sources.length}';
  var changed = false;
  final library = old?.library ?? CinemaSource.newId();
  final paths = <String, String>{if (old != null) old.path: old.id};
  var type = old?.type ?? 'movie',
      recursive = old?.recursive ?? true,
      samples = old?.ignoreSamples ?? true,
      metadata = old?.localMetadata ?? true,
      subs = old?.matchSubtitles ?? true;
  var saving = false;
  String? error;
  await showModalBottomSheet<void>(
      context: context,
      useSafeArea: true,
      isScrollControlled: true,
      builder: (ctx) => StatefulBuilder(builder: (ctx, set) {
            Future<void> save(bool remove) async {
              if (saving) return;
              if (!remove &&
                  (paths.isEmpty ||
                      name.trim().isEmpty ||
                      int.tryParse(order) == null)) {
                set(() => error = ctx.tr('请填写名称、整数排序并选择目录'));
                return;
              }
              if (remove || old?.conflict == true) {
                final ok = await showDialog<bool>(
                    context: ctx,
                    builder: (d) => AlertDialog(
                            title: Text(d.tr(remove
                                ? '仅移除此来源配置，保留 NAS 文件？'
                                : '确认用当前配置解决冲突？')),
                            actions: [
                              TextButton(
                                  onPressed: () => Navigator.pop(d),
                                  child: Text(d.tr('取消'))),
                              FilledButton(
                                  onPressed: () => Navigator.pop(d, true),
                                  child: Text(d.tr('确认')))
                            ]));
                if (ok != true || !ctx.mounted) return;
              }
              set(() => saving = true);
              final failed = await c.publish(
                  remove
                      ? [old!]
                      : [
                          for (final path in paths.keys)
                            CinemaSource(
                                library: library,
                                id: paths[path]!,
                                path: path,
                                name: name.trim(),
                                order: int.parse(order),
                                type: type,
                                recursive: recursive,
                                ignoreSamples: samples,
                                localMetadata: metadata,
                                matchSubtitles: subs,
                                revision: old?.revision,
                                conflict: old?.conflict ?? false)
                        ],
                  remove: remove);
              changed |= failed.length < paths.length;
              if (!ctx.mounted) return;
              if (failed.isEmpty) {
                Navigator.pop(ctx);
                return;
              }
              set(() {
                saving = false;
                paths.removeWhere((p, _) => !failed.contains(p));
                error = '${ctx.tr("以下目录未发布，请检查权限或刷新版本")}\n${failed.join('\n')}';
              });
            }

            return PopScope(
                canPop: !saving,
                child: SingleChildScrollView(
                    padding: EdgeInsets.fromLTRB(
                        20, 16, 20, MediaQuery.viewInsetsOf(ctx).bottom + 28),
                    child: AbsorbPointer(
                        absorbing: saving,
                        child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Text(ctx.tr(old == null ? '添加媒体库' : '编辑此来源'),
                                  style: Theme.of(ctx).textTheme.titleLarge),
                              if (old?.missing == true)
                                Text('${old!.name}\n${old.path}')
                              else ...[
                                TextFormField(
                                    initialValue: name,
                                    onChanged: (value) => name = value,
                                    maxLength: 128,
                                    decoration: InputDecoration(
                                        labelText: ctx.tr('媒体库名称'))),
                                Row(children: [
                                  Expanded(
                                      child: DropdownButton<String>(
                                          isExpanded: true,
                                          value: type,
                                          items: [
                                            for (final t in _types.entries)
                                              DropdownMenuItem(
                                                  value: t.key,
                                                  child: Text(ctx.tr(t.value)))
                                          ],
                                          onChanged: (v) =>
                                              set(() => type = v!))),
                                  const SizedBox(width: 18),
                                  Expanded(
                                      child: TextFormField(
                                          initialValue: order,
                                          onChanged: (value) => order = value,
                                          keyboardType: TextInputType.number,
                                          decoration: InputDecoration(
                                              labelText: ctx.tr('排序'))))
                                ]),
                                for (final path in paths.keys)
                                  ListTile(
                                      contentPadding: EdgeInsets.zero,
                                      title: Text(path),
                                      trailing: old != null
                                          ? null
                                          : IconButton(
                                              icon: const Icon(
                                                  Icons.remove_circle_outline),
                                              onPressed: () => set(
                                                  () => paths.remove(path)))),
                                if (old == null)
                                  TextButton.icon(
                                      icon: const Icon(
                                          Icons.create_new_folder_outlined),
                                      label: Text(ctx.tr('添加文件夹')),
                                      onPressed: () async {
                                        final p = await _choose(ctx, c);
                                        if (p == null || !ctx.mounted) return;
                                        final all = [
                                          ...paths.keys,
                                          ...c.sources.map((e) => e.path)
                                        ];
                                        set(() {
                                          if (p == c.base ||
                                              p.startsWith('${c.base}/') ||
                                              all.any((x) =>
                                                  x == p ||
                                                  x.startsWith('$p/') ||
                                                  p.startsWith('$x/'))) {
                                            error = ctx.tr('目录与已有来源或配置目录重叠');
                                            return;
                                          }
                                          paths[p] = CinemaSource.newId();
                                          error = null;
                                        });
                                      }),
                                for (final row
                                    in <(String, bool, ValueChanged<bool>)>[
                                  ('递归扫描', recursive, (v) => recursive = v),
                                  ('忽略样片', samples, (v) => samples = v),
                                  ('读取本地元数据', metadata, (v) => metadata = v),
                                  ('自动匹配字幕', subs, (v) => subs = v)
                                ])
                                  SwitchListTile(
                                      contentPadding: EdgeInsets.zero,
                                      title: Text(ctx.tr(row.$1)),
                                      value: row.$2,
                                      onChanged: (v) => set(() => row.$3(v))),
                              ],
                              if (error != null)
                                Text(error!,
                                    style: TextStyle(
                                        color:
                                            Theme.of(ctx).colorScheme.error)),
                              if (saving)
                                const LinearProgressIndicator()
                              else if (old?.missing != true)
                                FilledButton(
                                    onPressed: () => save(false),
                                    child: Text(ctx.tr('保存并扫描'))),
                              if (old != null)
                                TextButton(
                                    onPressed: () => save(true),
                                    child: Text(ctx.tr('移除来源'))),
                            ]))));
          }));
  if (changed && !c.isClosed) unawaited(c.refresh());
}
