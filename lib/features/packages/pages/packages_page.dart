import 'package:flutter/cupertino.dart' show CupertinoIcons;
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../app/l10n.dart';
import '../../../core/packages/package_cubit.dart';
import '../../../core/packages/package_repository.dart';
import '../../../shared/widgets/glass.dart';
import '../../../shared/widgets/nas_problem.dart';

void openPackages(BuildContext context) {
  final cubit = context.read<PackageCubit>()..load();
  Navigator.push(
      context,
      MaterialPageRoute(
          builder: (_) =>
              BlocProvider.value(value: cubit, child: const PackagesPage())));
}

class PackagesPage extends StatefulWidget {
  const PackagesPage({super.key});
  @override
  State<PackagesPage> createState() => _PackagesPageState();
}

enum _Filter {
  installed('已安装'),
  running('运行中'),
  stopped('已停止'),
  starred('常用'),
  updates('可更新'),
  pending('状态变更中'),
  unknown('状态未知');

  const _Filter(this.label);
  final String label;

  bool accepts(NasPackage item, PackageCubit cubit) => switch (this) {
        installed => true,
        running => item.status == PackageStatus.running,
        stopped => item.status == PackageStatus.stopped,
        pending => item.status == PackageStatus.pending,
        unknown => item.status == PackageStatus.unknown,
        starred => cubit.starred(item.id),
        updates => item.hasUpdate,
      };
}

enum _Sort {
  name('按名称'),
  status('按状态'),
  publisher('按发布者'),
  updates('更新优先');

  const _Sort(this.label);
  final String label;
}

class _PackagesPageState extends State<PackagesPage> {
  final _query = TextEditingController();
  final _scroll = ScrollController();
  _Filter _filter = _Filter.installed;
  _Sort _sort = _Sort.name;

  int _compare(NasPackage a, NasPackage b, PackageCubit cubit) {
    if (cubit.starred(a.id) != cubit.starred(b.id)) {
      return cubit.starred(a.id) ? -1 : 1;
    }
    final order = switch (_sort) {
      _Sort.name => 0,
      _Sort.status => a.status.index.compareTo(b.status.index),
      _Sort.publisher =>
        a.publisher.toLowerCase().compareTo(b.publisher.toLowerCase()),
      _Sort.updates => a.hasUpdate == b.hasUpdate
          ? 0
          : a.hasUpdate
              ? -1
              : 1,
    };
    if (order != 0) return order;
    final name = a.name.toLowerCase().compareTo(b.name.toLowerCase());
    return name != 0 ? name : a.id.compareTo(b.id);
  }

  @override
  void dispose() {
    _query.dispose();
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _details(NasPackage item) async {
    FocusScope.of(context).unfocus();
    final cubit = context.read<PackageCubit>();
    final request = await showModalBottomSheet<bool>(
        context: context,
        isScrollControlled: true,
        useSafeArea: true,
        builder: (sheet) => BlocBuilder<PackageCubit, PackageState>(
            bloc: cubit, builder: (_, state) => _Details(item, state)));
    if (request != null && mounted) await _confirm(item, restart: request);
  }

  Future<void> _confirm(NasPackage item, {required bool restart}) async {
    final cubit = context.read<PackageCubit>();
    if (!cubit.state.canChange(item)) return;
    FocusScope.of(context).unfocus();
    final stop = item.action == 'stop';
    final confirmed = await showDialog<bool>(
        context: context,
        builder: (dialog) => GlassAlert(
                title: Text(context.tr(restart
                    ? '重启套件？'
                    : stop
                        ? '停止套件？'
                        : '启动套件？')),
                content: Column(mainAxisSize: MainAxisSize.min, children: [
                  Text(item.name,
                      style: Theme.of(context).textTheme.titleMedium),
                  Text(item.id, style: Theme.of(context).textTheme.bodySmall),
                  const SizedBox(height: 12),
                  Text(context.tr(restart
                      ? '重启会先停止套件，正在使用的服务和任务将暂时中断。如果启动失败，套件可能保持停止状态。'
                      : stop
                          ? '停止后，正在使用的服务和依赖此套件的任务可能中断。'
                          : '启动后，套件将恢复运行并使用 NAS 资源。'))
                ]),
                actions: [
                  TextButton(
                      onPressed: () => Navigator.pop(dialog, false),
                      child: Text(context.tr('取消'))),
                  FilledButton(
                      style: stop
                          ? FilledButton.styleFrom(
                              backgroundColor:
                                  Theme.of(context).colorScheme.error,
                              foregroundColor:
                                  Theme.of(context).colorScheme.onError)
                          : null,
                      onPressed: () => Navigator.pop(dialog, true),
                      child: Text(context.tr(restart
                          ? '重启'
                          : stop
                              ? '停止'
                              : '启动')))
                ]));
    if (confirmed != true || !mounted) return;
    if (_scroll.hasClients) _scroll.jumpTo(0);
    await cubit.change(item, restart: restart);
  }

  @override
  Widget build(BuildContext context) {
    final cubit = context.read<PackageCubit>();
    final state = context.watch<PackageCubit>().state;
    final list = state.list;
    final matches = list?.items
            .where((item) =>
                _filter.accepts(item, cubit) && item.matches(_query.text))
            .toList() ??
        <NasPackage>[];
    matches.sort((a, b) => _compare(a, b, cubit));
    return GlassScaffold(
        appBar: GlassBar(title: Text(context.tr('套件管理')), actions: [
          IconButton(
              tooltip: context.tr('操作记录'),
              icon: const Icon(CupertinoIcons.clock),
              onPressed: () => showModalBottomSheet<void>(
                  context: context,
                  useSafeArea: true,
                  isScrollControlled: true,
                  builder: (_) => _History(cubit.history))),
          IconButton(
              tooltip: context.tr('检查更新'),
              icon: const Icon(CupertinoIcons.arrow_up_circle),
              onPressed: state.busy || list == null
                  ? null
                  : () {
                      if (_scroll.hasClients) _scroll.jumpTo(0);
                      cubit.checkUpdates();
                    }),
          IconButton(
              tooltip: context.tr('刷新'),
              onPressed: state.busy
                  ? null
                  : () {
                      if (_scroll.hasClients) _scroll.jumpTo(0);
                      cubit.load();
                    },
              icon: const Icon(CupertinoIcons.arrow_clockwise))
        ]),
        body: SafeArea(
            minimum: EdgeInsets.symmetric(
                horizontal: (MediaQuery.sizeOf(context).width - 820)
                        .clamp(0.0, double.infinity) /
                    2),
            top: false,
            child: list == null
                ? state.error == null
                    ? const Center(child: CircularProgressIndicator.adaptive())
                    : NasProblem(
                        message: state.error!,
                        retry: cubit.load,
                        fullPage: true)
                : RefreshIndicator.adaptive(
                    onRefresh: cubit.load,
                    child: ListView.builder(
                        controller: _scroll,
                        physics: const AlwaysScrollableScrollPhysics(),
                        keyboardDismissBehavior:
                            ScrollViewKeyboardDismissBehavior.onDrag,
                        padding: GlassLayout.page,
                        itemCount: matches.length + 1,
                        itemBuilder: (context, i) {
                          if (i > 0) {
                            final item = matches[i - 1];
                            return _PackageRow(
                              item: item,
                              starred: cubit.starred(item.id),
                              onStar: () => cubit.toggleStar(item.id),
                              onOpen: () => _details(item),
                              onChange: state.canChange(item)
                                  ? (restart) =>
                                      _confirm(item, restart: restart)
                                  : null,
                            );
                          }
                          return Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                if (state.error != null)
                                  Padding(
                                      padding: GlassLayout.row,
                                      child: NasProblem(
                                          message: state.error!,
                                          retry: cubit.load)),
                                if (state.busy || state.notice != null)
                                  GlassPanel(
                                      margin: GlassLayout.row,
                                      padding: GlassLayout.rowPadding,
                                      child: Row(children: [
                                        if (state.busy)
                                          const SizedBox.square(
                                              dimension: 18,
                                              child: CircularProgressIndicator(
                                                  strokeWidth: 2))
                                        else
                                          const Icon(CupertinoIcons.info_circle,
                                              size: 20),
                                        const SizedBox(width: 10),
                                        Expanded(
                                            child: Semantics(
                                                liveRegion: true,
                                                child: Text(state.operating !=
                                                        null
                                                    ? '${context.tr("正在核对套件状态")} · ${state.operating}'
                                                    : context.tr(state.notice ??
                                                        '加载中...'))))
                                      ])),
                                _Overview(
                                    list.items,
                                    _filter,
                                    (filter) =>
                                        setState(() => _filter = filter)),
                                const SizedBox(height: GlassLayout.rowGap),
                                Row(children: [
                                  Expanded(
                                      child: TextField(
                                          controller: _query,
                                          onChanged: (_) => setState(() {}),
                                          textInputAction:
                                              TextInputAction.search,
                                          decoration: InputDecoration(
                                              hintText:
                                                  context.tr('搜索套件、标识或发布者'),
                                              prefixIcon: const Icon(
                                                  CupertinoIcons.search,
                                                  size: 20),
                                              suffixIcon: _query.text.isEmpty
                                                  ? null
                                                  : IconButton(
                                                      tooltip: context.tr('清空'),
                                                      onPressed: () => setState(
                                                          _query.clear),
                                                      icon: const Icon(
                                                          CupertinoIcons
                                                              .xmark_circle_fill))))),
                                  PopupMenuButton<_Sort>(
                                    tooltip: context.tr('排序'),
                                    icon: const Icon(CupertinoIcons.sort_down),
                                    initialValue: _sort,
                                    onSelected: (sort) =>
                                        setState(() => _sort = sort),
                                    itemBuilder: (_) => [
                                      for (final option in _Sort.values)
                                        CheckedPopupMenuItem(
                                            value: option,
                                            checked: _sort == option,
                                            child:
                                                Text(context.tr(option.label)))
                                    ],
                                  )
                                ]),
                                const SizedBox(height: 8),
                                Wrap(children: [
                                  for (final filter in [
                                    _Filter.starred,
                                    _Filter.updates,
                                    _Filter.pending,
                                    _Filter.unknown
                                  ])
                                    Padding(
                                        padding:
                                            const EdgeInsets.only(right: 8),
                                        child: ChoiceChip(
                                          label: Text(context.tr(filter.label)),
                                          avatar: filter == _Filter.starred
                                              ? const Icon(
                                                  CupertinoIcons.star_fill,
                                                  size: 15)
                                              : filter == _Filter.updates
                                                  ? const Icon(
                                                      CupertinoIcons
                                                          .arrow_up_circle,
                                                      size: 17)
                                                  : null,
                                          selected: _filter == filter,
                                          onSelected: (active) => setState(() =>
                                              _filter = active
                                                  ? filter
                                                  : _Filter.installed),
                                        ))
                                ]),
                                const SizedBox(height: GlassLayout.rowGap),
                                if (!list.control)
                                  Padding(
                                      padding: GlassLayout.row,
                                      child: Text(
                                          context.tr('当前 DSM 未提供启停接口，仅可查看'),
                                          style: Theme.of(context)
                                              .textTheme
                                              .bodySmall)),
                                if (matches.isEmpty)
                                  GlassPanel(
                                      padding: GlassLayout.inset,
                                      child: Column(children: [
                                        const Icon(CupertinoIcons.cube_box,
                                            size: 36),
                                        const SizedBox(height: 10),
                                        Text(context.tr(list.items.isEmpty
                                            ? '当前账号下暂无可见套件'
                                            : '没有匹配的套件')),
                                        if (list.items.isNotEmpty)
                                          TextButton(
                                              onPressed: () => setState(() {
                                                    _filter = _Filter.installed;
                                                    _query.clear();
                                                  }),
                                              child: Text(context.tr('清除筛选')))
                                      ]))
                              ]);
                        }))));
  }
}

class _Count extends StatelessWidget {
  const _Count(
      {required this.label,
      required this.count,
      required this.selected,
      required this.choose});
  final String label;
  final int count;
  final bool selected;
  final VoidCallback choose;
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final color =
        selected ? theme.colorScheme.primary : theme.colorScheme.onSurface;
    return Semantics(
        selected: selected,
        button: true,
        child: InkWell(
            onTap: choose,
            borderRadius: BorderRadius.circular(19),
            child: AnimatedContainer(
                duration: glassMotion(context),
                padding:
                    const EdgeInsets.symmetric(vertical: 12, horizontal: 3),
                decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(19),
                    color: selected
                        ? color.withValues(alpha: .12)
                        : Colors.transparent),
                child: Column(children: [
                  Text('$count',
                      style: theme.textTheme.headlineSmall?.copyWith(
                          color: color, fontWeight: FontWeight.w700)),
                  const SizedBox(height: 4),
                  Text(label,
                      textAlign: TextAlign.center,
                      style: theme.textTheme.labelLarge?.copyWith(color: color))
                ]))));
  }
}

class _PackageIcon extends StatelessWidget {
  const _PackageIcon(this.item);
  final NasPackage item;
  @override
  Widget build(BuildContext context) {
    final (icon, color) = switch (item.id.toLowerCase()) {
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
    final fallback = GlassGlyph(icon, Color(color), size: 42);
    final data = item.icon;
    if (data == null) return fallback;
    return ClipRRect(
        borderRadius: BorderRadius.circular(11),
        child: Image.memory(data,
            width: 42,
            height: 42,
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

class _Details extends StatelessWidget {
  const _Details(this.item, this.state);
  final NasPackage item;
  final PackageState state;
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final stop = item.action == 'stop';
    final reason = state.list?.control != true
        ? '当前 DSM 未提供启停接口，仅可查看'
        : item.status == PackageStatus.unknown ||
                item.status == PackageStatus.pending
            ? '状态不明确，请刷新后再试'
            : !item.startable
                ? '此套件未声明可启停，仅可查看'
                : '请先刷新套件状态';
    return SafeArea(
        top: false,
        child: SingleChildScrollView(
            padding: GlassLayout.page,
            child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(children: [
                    _PackageIcon(item),
                    const SizedBox(width: 12),
                    Expanded(
                        child:
                            Text(item.name, style: theme.textTheme.titleLarge)),
                    CloseButton(onPressed: () => Navigator.pop(context))
                  ]),
                  const SizedBox(height: 16),
                  _Status(item.status),
                  const SizedBox(height: 16),
                  GlassPanel(
                      padding: GlassLayout.inset,
                      child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            for (final (key, value) in [
                              ('套件标识', item.id),
                              ('版本', item.version),
                              ('发布者', item.publisher),
                              ('安装位置', item.location),
                              ('关联套件', item.dependencies.join(' · ')),
                              ('说明', item.description)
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
                                          const SizedBox(height: 4),
                                          Text(value)
                                        ]))
                          ])),
                  const SizedBox(height: 18),
                  if (item.hasUpdate)
                    Padding(
                        padding: GlassLayout.row,
                        child: ListTile(
                          contentPadding: EdgeInsets.zero,
                          leading: Icon(CupertinoIcons.arrow_up_circle_fill,
                              color: theme.colorScheme.primary),
                          title: Text([
                            context.tr('可更新'),
                            if (item.updateVersion.isNotEmpty)
                              item.updateVersion
                          ].join(' · ')),
                          subtitle: Text(context.tr('请在 DSM 套件中心查看并安装更新。')),
                        )),
                  if (state.canChange(item) && stop)
                    OutlinedButton.icon(
                        onPressed: () => Navigator.pop(context, true),
                        icon: const Icon(CupertinoIcons.restart),
                        label: Text(context.tr('重启套件'))),
                  if (state.canChange(item))
                    FilledButton.icon(
                        style: stop
                            ? FilledButton.styleFrom(
                                backgroundColor: theme.colorScheme.error,
                                foregroundColor: theme.colorScheme.onError)
                            : null,
                        onPressed: () => Navigator.pop(context, false),
                        icon: Icon(
                            stop
                                ? CupertinoIcons.stop_fill
                                : CupertinoIcons.play_fill,
                            size: 16),
                        label: Text(context.tr(stop ? '停止套件' : '启动套件')))
                  else
                    Text(context.tr(reason),
                        textAlign: TextAlign.center,
                        style: theme.textTheme.bodyMedium)
                ])));
  }
}

class _Overview extends StatelessWidget {
  const _Overview(this.items, this.selected, this.onChoose);
  final List<NasPackage> items;
  final _Filter selected;
  final ValueChanged<_Filter> onChoose;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final counts = <PackageStatus, int>{};
    for (final item in items) {
      counts.update(item.status, (value) => value + 1, ifAbsent: () => 1);
    }
    return GlassPanel(
        padding: const EdgeInsets.all(6),
        child: Column(children: [
          Row(children: [
            for (final (filter, count) in [
              (_Filter.installed, items.length),
              (_Filter.running, counts[PackageStatus.running] ?? 0),
              (_Filter.stopped, counts[PackageStatus.stopped] ?? 0),
            ])
              Expanded(
                  child: _Count(
                      label: context.tr(filter.label),
                      count: count,
                      selected: filter == selected,
                      choose: () => onChoose(filter))),
          ]),
          if (items.isNotEmpty)
            Padding(
                padding: const EdgeInsets.fromLTRB(14, 10, 14, 12),
                child: ClipRRect(
                    borderRadius: BorderRadius.circular(4),
                    child: Row(children: [
                      for (final status in PackageStatus.values)
                        if (counts.containsKey(status))
                          Expanded(
                              flex: counts[status]!,
                              child: Tooltip(
                                  message:
                                      '${context.tr(status.label)} · ${counts[status]}',
                                  child: ColoredBox(
                                    color: switch (status) {
                                      PackageStatus.running =>
                                        theme.brightness == Brightness.dark
                                            ? const Color(0xff67edbb)
                                            : const Color(0xff007052),
                                      PackageStatus.stopped =>
                                        theme.colorScheme.outlineVariant,
                                      PackageStatus.pending =>
                                        theme.colorScheme.primary,
                                      PackageStatus.unknown =>
                                        theme.colorScheme.outline,
                                    },
                                    child: const SizedBox(height: 6),
                                  )))
                    ])))
        ]));
  }
}

class _PackageRow extends StatelessWidget {
  const _PackageRow(
      {required this.item,
      required this.starred,
      required this.onOpen,
      required this.onStar,
      required this.onChange});
  final NasPackage item;
  final bool starred;
  final VoidCallback onOpen, onStar;
  final ValueChanged<bool>? onChange;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final stop = item.action == 'stop';
    return GlassPanel(
        margin: GlassLayout.row,
        padding: const EdgeInsets.fromLTRB(14, 12, 4, 12),
        onTap: onOpen,
        child: Row(children: [
          _PackageIcon(item),
          const SizedBox(width: 12),
          Expanded(
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                Text(item.name,
                    style: theme.textTheme.titleSmall,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis),
                const SizedBox(height: 5),
                Wrap(
                    spacing: 10,
                    runSpacing: 4,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      _Status(item.status),
                      if (item.version.isNotEmpty)
                        Text(item.version,
                            style: theme.textTheme.bodySmall,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis),
                      if (item.hasUpdate)
                        Text(context.tr('可更新'),
                            style: theme.textTheme.labelMedium
                                ?.copyWith(color: theme.colorScheme.primary))
                    ])
              ])),
          IconButton(
              tooltip: context.tr(starred ? '取消常用' : '加入常用'),
              onPressed: onStar,
              icon: Icon(
                  starred ? CupertinoIcons.star_fill : CupertinoIcons.star,
                  size: 20,
                  color: starred
                      ? theme.colorScheme.primary
                      : theme.colorScheme.onSurfaceVariant)),
          if (onChange != null)
            PopupMenuButton<bool>(
                tooltip: context.tr('快捷操作'),
                icon: const Icon(CupertinoIcons.ellipsis_circle),
                onSelected: onChange,
                itemBuilder: (_) => [
                      if (stop)
                        PopupMenuItem(
                            value: true, child: Text(context.tr('重启套件'))),
                      PopupMenuItem(
                          value: false,
                          child: Text(context.tr(stop ? '停止套件' : '启动套件'),
                              style: TextStyle(
                                  color:
                                      stop ? theme.colorScheme.error : null))),
                    ])
          else
            Padding(
                padding: const EdgeInsets.only(right: 12),
                child: Icon(CupertinoIcons.chevron_forward,
                    size: 15, color: theme.colorScheme.onSurfaceVariant))
        ]));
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
