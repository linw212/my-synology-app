import 'dart:typed_data';
import 'package:flutter/cupertino.dart' show CupertinoIcons;
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../app/l10n.dart';
import '../../../core/packages/package_cubit.dart';
import '../../../core/packages/package_repository.dart';
import '../../../shared/widgets/glass.dart';
import '../../../shared/widgets/nas_problem.dart';

import '../../../core/packages/package_catalog.dart';
import '../../../shared/widgets/glass_dock.dart';
import '../../management_navigation.dart';

part 'catalog_tab.dart';
part 'community_page.dart';
part 'installed_tab.dart';
part 'package_detail.dart';

void openPackages(BuildContext context, {String? focusId}) {
  final cubit = context.read<PackageCubit>()..load();
  final page = provideManagement(context,
      BlocProvider.value(value: cubit, child: PackagesPage(focusId: focusId)));
  Navigator.push(
      context,
      MaterialPageRoute(
          settings: const RouteSettings(name: '/packages'),
          builder: (_) => page));
}

class PackagesPage extends StatefulWidget {
  const PackagesPage({super.key, this.focusId});
  final String? focusId;
  @override
  State<PackagesPage> createState() => _PackagesPageState();
}

enum _Menu { refresh, check, history }

class _TabMemory {
  final query = TextEditingController();
  final scroll = ScrollController();
  bool searching = false;
  double saved = 0;
  void dispose() {
    query.dispose();
    scroll.dispose();
  }
}

final _lastTab = Expando<int>();

class _PackagesPageState extends State<PackagesPage> {
  final tabs = [_TabMemory(), _TabMemory()];
  late final cubit = context.read<PackageCubit>();
  late int index = widget.focusId == null ? _lastTab[cubit] ?? 1 : 1;
  late String? pending = widget.focusId;
  String? selected;
  CatalogEntry? selectedEntry;
  _TabMemory get tab => tabs[index];
  _Filter filter = _Filter.installed;
  _Sort sort = _Sort.name;
  String category = '';
  final expanded = <String>{};

  @override
  void dispose() {
    for (final t in tabs) {
      t.dispose();
    }
    super.dispose();
  }

  void select(int i) {
    FocusScope.of(context).unfocus();
    setState(() {
      index = i;
      selected = null;
      selectedEntry = null;
    });
    if (i == 0 &&
        cubit.state.catalog == null &&
        cubit.state.catalogError == null) {
      cubit.loadCatalog();
    }
    if (cubit.state.catalog != null) {
      _lastTab[cubit] = i;
    }
  }

  void search(String text, {bool close = false}) {
    final t = tab;
    final restore = text.isEmpty;
    setState(() {
      if (restore) {
        t.query.clear();
      }
      if (close) {
        t.searching = false;
      }
    });
    if (t.scroll.hasClients) {
      t.scroll.jumpTo(restore ? t.saved : 0);
    }
  }

  void menu(Object action) {
    if (action is _Sort) {
      setState(() => sort = action);
      return;
    }
    if (action == _Menu.history) {
      showModalBottomSheet<void>(
          context: context,
          useSafeArea: true,
          isScrollControlled: true,
          builder: (_) => _History(cubit.history));
      return;
    }
    if (tab.scroll.hasClients) {
      tab.scroll.jumpTo(0);
    }
    if (action == _Menu.check) {
      cubit.checkUpdates();
    } else if (index == 0) {
      cubit.loadCatalog();
    } else {
      cubit.load();
    }
  }

  void details(String id, {CatalogEntry? entry}) {
    FocusScope.of(context).unfocus();
    if (MediaQuery.sizeOf(context).width >= 600) {
      setState(() {
        selected = id;
        selectedEntry = entry;
      });
      return;
    }
    showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        useSafeArea: true,
        builder: (sheet) => BlocBuilder<PackageCubit, PackageState>(
            bloc: cubit,
            builder: (_, state) =>
                detail(id, entry, state, () => Navigator.pop(sheet))));
  }

  void closeDetail() => setState(() {
        selected = null;
        selectedEntry = null;
      });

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
                  if (stop && ['ContainerManager', 'Docker'].contains(item.id))
                    Text(context.english
                        ? 'This may interrupt all container services on this NAS.'
                        : '可能中断此 NAS 上的所有容器服务。'),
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
    if (tab.scroll.hasClients) tab.scroll.jumpTo(0);
    await cubit.change(item, restart: restart);
  }

  void update(VoidCallback fn) => setState(fn);
  String label(String zh, String en) => context.english ? en : zh;
  @override
  Widget build(BuildContext context) {
    final s = context.watch<PackageCubit>().state;
    final wide = MediaQuery.sizeOf(context).width >= 600;
    final id = pending;
    if (id != null && !s.loading && s.list != null) {
      pending = null;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          details(id);
        }
      });
    }
    if (s.catalog != null && widget.focusId == null) {
      _lastTab[cubit] = index;
    }
    final showDetail = wide && selected != null;
    return PopScope(
        canPop: !showDetail,
        onPopInvokedWithResult: (pop, _) {
          if (!pop && showDetail) closeDetail();
        },
        child: GlassScaffold(
            appBar: GlassBar(
                title: FittedBox(
                    fit: BoxFit.scaleDown, child: Text(context.tr('套件中心'))),
                actions: [
                  if (index == 0)
                    IconButton(
                      tooltip: label('社区套件', 'Community packages'),
                      icon: const Icon(CupertinoIcons.person_2),
                      onPressed: () {
                        if (cubit.isClosed) return;
                        Navigator.of(context).push(MaterialPageRoute<void>(
                            settings: const RouteSettings(
                                name: '/packages/community'),
                            builder: (_) => BlocProvider(
                                create: (_) => cubit.communityBrowser()..load(),
                                child: const _CommunityPage())));
                      },
                    ),
                  IconButton(
                      tooltip: context.tr(tab.searching ? '关闭' : '搜索'),
                      icon: Icon(tab.searching
                          ? CupertinoIcons.xmark
                          : CupertinoIcons.search),
                      onPressed: () {
                        if (tab.searching) {
                          search('', close: true);
                        } else {
                          setState(() {
                            tab.searching = true;
                            tab.saved =
                                tab.scroll.hasClients ? tab.scroll.offset : 0;
                          });
                        }
                      }),
                  PopupMenuButton<Object>(
                      tooltip: context.tr('更多'),
                      icon: const Icon(CupertinoIcons.ellipsis),
                      onSelected: menu,
                      itemBuilder: (_) => [
                            PopupMenuItem(
                                value: _Menu.refresh,
                                enabled:
                                    index == 0 ? !s.catalogLoading : !s.busy,
                                child: Text(context.tr('刷新'))),
                            PopupMenuItem(
                                value: _Menu.check,
                                enabled: !s.busy &&
                                    !s.catalogLoading &&
                                    s.list != null,
                                child: Text(context.tr('检查更新'))),
                            PopupMenuItem(
                                value: _Menu.history,
                                child: Text(context.tr('操作记录'))),
                            if (index == 1) ...[
                              const PopupMenuDivider(),
                              for (final o in _Sort.values)
                                CheckedPopupMenuItem(
                                    value: o,
                                    checked: o == sort,
                                    child: Text(context.tr(o.label))),
                            ]
                          ])
                ]),
            bottomNavigationBar: MediaQuery.viewInsetsOf(context).bottom > 0
                ? null
                : GlassDock(index: index, onSelect: select, badges: {
                    if (s.updateCount > 0 && s.error == null) 1: s.updateCount
                  }, items: [
                    (
                      Icons.grid_view_outlined,
                      Icons.grid_view_rounded,
                      label('全部套件', 'All packages')
                    ),
                    (
                      CupertinoIcons.cube_box,
                      CupertinoIcons.cube_box_fill,
                      context.tr('已安装')
                    )
                  ]),
            body: SafeArea(
                top: false,
                bottom: false,
                child: Center(
                    child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 1120),
                        child: Row(children: [
                          Expanded(
                              child: Column(children: [
                            if (tab.searching)
                              Padding(
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 18),
                                  child: TextField(
                                      key: ValueKey(index),
                                      autofocus: true,
                                      controller: tab.query,
                                      onChanged: search,
                                      textInputAction: TextInputAction.search,
                                      decoration: InputDecoration(
                                          hintText: context.tr('搜索套件、标识或发布者'),
                                          prefixIcon:
                                              const Icon(CupertinoIcons.search),
                                          suffixIcon: IconButton(
                                              tooltip: context.tr('清空'),
                                              onPressed: () =>
                                                  search('', close: true),
                                              icon: const Icon(CupertinoIcons
                                                  .xmark_circle_fill))))),
                            Expanded(
                                child: IndexedStack(
                                    index: index,
                                    children: [catalogTab(s), installedTab(s)]))
                          ])),
                          if (wide) ...[
                            const VerticalDivider(width: 1),
                            Expanded(
                                child: showDetail
                                    ? detail(selected!, selectedEntry, s,
                                        closeDetail)
                                    : Center(
                                        child: Text(label('选择套件查看详情',
                                            'Choose a package to see details'))))
                          ]
                        ]))))));
  }

  Widget strip(Map<String, String> options, String current,
      ValueChanged<String> choose) {
    final color = Theme.of(context).colorScheme.primary;
    return SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 8),
        child: Row(children: [
          for (final o in options.entries)
            Semantics(
                selected: current == o.key,
                button: true,
                child: InkWell(
                    onTap: () {
                      if (tab.scroll.hasClients) tab.scroll.jumpTo(0);
                      tab.saved = 0;
                      choose(o.key);
                    },
                    child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 10),
                        child:
                            Column(mainAxisSize: MainAxisSize.min, children: [
                          const SizedBox(height: 13),
                          Text(o.value,
                              style: TextStyle(
                                  fontSize: 15,
                                  fontWeight: FontWeight.w600,
                                  color: current == o.key ? color : null)),
                          const SizedBox(height: 9),
                          AnimatedContainer(
                              duration: glassMotion(context),
                              height: 3,
                              width: 24,
                              decoration: BoxDecoration(
                                  borderRadius: BorderRadius.circular(2),
                                  color: current == o.key
                                      ? color
                                      : Colors.transparent)),
                          const SizedBox(height: 5),
                        ]))))
        ]));
  }

  Widget section(String title, int count) => Padding(
      padding: const EdgeInsets.only(top: 16, bottom: 6),
      child: Text('$title · $count',
          style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w600)));
  Widget empty(bool filtered) => Padding(
      padding: GlassLayout.inset,
      child: Column(children: [
        const Icon(CupertinoIcons.cube_box, size: 36),
        const SizedBox(height: 10),
        Text(context.tr(filtered ? '没有匹配的套件' : '当前账号下暂无可见套件')),
        if (filtered)
          TextButton(
              onPressed: () {
                search('', close: true);
                setState(() {
                  if (index == 1) {
                    filter = _Filter.installed;
                  } else {
                    category = '';
                  }
                });
              },
              child: Text(context.tr('清除筛选')))
      ]));
  Widget feed(int i, List<Widget> rows, Future<void> Function() refresh) =>
      Expanded(
          child: RefreshIndicator.adaptive(
              onRefresh: refresh,
              child: ListView.builder(
                  controller: tabs[i].scroll,
                  physics: const AlwaysScrollableScrollPhysics(),
                  keyboardDismissBehavior:
                      ScrollViewKeyboardDismissBehavior.onDrag,
                  padding: const EdgeInsets.fromLTRB(18, 0, 18, 24),
                  itemCount: rows.length,
                  itemBuilder: (_, n) => rows[n])));
}
