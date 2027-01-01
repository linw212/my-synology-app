import 'package:flutter/cupertino.dart' show CupertinoIcons;
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../app/l10n.dart';
import '../../../core/docker/docker_cubit.dart';
import '../../../shared/widgets/glass.dart';

import '../../../core/docker/docker_repository.dart';

part 'docker_reads.dart';
part 'images_page.dart';
part 'networks_page.dart';
part 'events_page.dart';
part 'registry_page.dart';
part 'containers_page.dart';
part 'container_detail.dart';
part 'projects_page.dart';
part 'docker_settings.dart';
part 'docker_overview.dart';

extension _Labels on BuildContext {
  String textFor(String zh, String en) => english ? en : zh;
}

enum _Page { overview, containers, projects }

class DockerPage extends StatefulWidget {
  const DockerPage({super.key, this.onPackages});
  final ValueChanged<String?>? onPackages;
  @override
  State<DockerPage> createState() => _DockerPageState();
}

class _DockerPageState extends State<DockerPage> with WidgetsBindingObserver {
  late final DockerCubit cubit = context.read<DockerCubit>();
  _Page page = _Page.overview;
  DockerGroup? filter;
  bool searching = false, active = true, visible = false;
  String query = '';
  final search = TextEditingController();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    active =
        (WidgetsBinding.instance.lifecycleState ?? AppLifecycleState.resumed) ==
            AppLifecycleState.resumed;
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    visible = TickerMode.valuesOf(context).enabled;
    cubit.setVisible(active && visible);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    active = state == AppLifecycleState.resumed;
    cubit.setVisible(active && visible);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    cubit.setVisible(false);
    search.dispose();
    super.dispose();
  }

  void show(_Page next, [DockerGroup? group]) {
    FocusScope.of(context).unfocus();
    setState(() {
      page = next;
      filter = group;
      query = '';
      searching = false;
      search.clear();
    });
  }

  @override
  Widget build(BuildContext context) {
    final state = context.watch<DockerCubit>().state;
    final home = page == _Page.overview;
    final containers = page == _Page.containers;
    final title = home
        ? 'Docker'
        : containers
            ? context.textFor('容器', 'Containers')
            : 'Compose';
    final status = containers ? state.containersStatus : state.projectsStatus;
    final canRead = _canReadLists(state);
    return PopScope(
        canPop: home,
        onPopInvokedWithResult: (popped, _) {
          if (!popped && !home) show(_Page.overview);
        },
        child: GlassScaffold(
            appBar: GlassBar(
                title: FittedBox(fit: BoxFit.scaleDown, child: Text(title)),
                actions: [
                  if (home)
                    IconButton(
                        tooltip: context.textFor('镜像列表', 'Images'),
                        icon: const Icon(CupertinoIcons.layers),
                        onPressed:
                            canRead ? () => openDockerImages(context) : null),
                  if (home)
                    IconButton(
                        tooltip: context.textFor('网络列表', 'Networks'),
                        icon: const Icon(Icons.hub_outlined),
                        onPressed:
                            canRead ? () => _openNetworks(context) : null),
                  if (!home)
                    IconButton(
                        icon: Icon(searching
                            ? CupertinoIcons.xmark
                            : CupertinoIcons.search),
                        tooltip: context.tr(searching ? '关闭' : '搜索'),
                        onPressed: () => setState(() {
                              searching = !searching;
                              query = '';
                              search.clear();
                            })),
                  if (home)
                    IconButton(
                        tooltip: context.tr('刷新'),
                        icon: const Icon(CupertinoIcons.arrow_clockwise),
                        onPressed: cubit.refresh),
                  IconButton(
                      tooltip: context.textFor('Docker 设置', 'Docker settings'),
                      icon: const Icon(CupertinoIcons.ellipsis),
                      onPressed: () =>
                          _settings(context, cubit, widget.onPackages)),
                ]),
            body: SafeArea(
                top: false,
                child: Center(
                    child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 880),
                        child: Column(children: [
                          if (searching)
                            Padding(
                                padding: GlassLayout.list,
                                child: TextField(
                                    autofocus: true,
                                    controller: search,
                                    decoration: InputDecoration(
                                        prefixIcon:
                                            const Icon(CupertinoIcons.search),
                                        hintText: containers
                                            ? context.textFor(
                                                '名称或镜像', 'Name or image')
                                            : context.textFor(
                                                '项目名称', 'Project name')),
                                    onChanged: (s) => setState(
                                        () => query = s.trim().toLowerCase()))),
                          if (!home && _readable(status))
                            _Filters(
                                project: !containers,
                                value: filter,
                                onChange: (value) =>
                                    setState(() => filter = value)),
                          Expanded(
                              child: RefreshIndicator.adaptive(
                                  onRefresh: cubit.refresh,
                                  child: home
                                      ? _Overview(
                                          state: state,
                                          show: show,
                                          onPackages: widget.onPackages)
                                      : !_readable(status)
                                          ? ListView(
                                              physics:
                                                  const AlwaysScrollableScrollPhysics(),
                                              padding: GlassLayout.page,
                                              children: [
                                                  _Notice(
                                                      _problem(context, status),
                                                      action: context.tr('重试'),
                                                      onTap: cubit.refresh)
                                                ])
                                          : _Browser(
                                              key: ValueKey(
                                                  (page, filter, query)),
                                              state: state,
                                              project: !containers,
                                              filter: filter,
                                              query: query,
                                              reset: () => show(page))))
                        ]))))));
  }
}

bool _canReadLists(DockerState state) =>
    state.service != DockerService.missing &&
    state.service != DockerService.stopped &&
    (state.containersStatus == DockerStatus.ready ||
        state.projectsStatus == DockerStatus.ready);

bool _readable(DockerStatus status) =>
    status == DockerStatus.ready || status == DockerStatus.stale;

String _problem(BuildContext c, DockerStatus status) => switch (status) {
      DockerStatus.loading ||
      DockerStatus.idle =>
        c.textFor('正在读取…', 'Loading…'),
      DockerStatus.denied => c.textFor('当前账号没有权限', 'Access denied'),
      DockerStatus.expired =>
        c.textFor('会话已过期，请重试', 'Session expired. Try again.'),
      DockerStatus.unsupported =>
        c.textFor('此设备未提供该接口', 'Unavailable on this device'),
      DockerStatus.stale =>
        c.textFor('刷新失败，显示上次读取的数据', 'Refresh failed. Showing older data.'),
      _ => c.textFor('无法读取，请检查网络后重试', 'Could not load. Check your connection.'),
    };

String _groupName(BuildContext c, DockerGroup? group) => switch (group) {
      null => c.textFor('全部', 'All'),
      DockerGroup.running => c.textFor('运行中', 'Running'),
      DockerGroup.abnormal => c.textFor('异常', 'Issues'),
      DockerGroup.stopped => c.textFor('已停止', 'Stopped'),
      DockerGroup.other => c.textFor('其他', 'Other'),
    };

Color _color(BuildContext context, DockerGroup group) => switch (group) {
      DockerGroup.running =>
        isNight(context) ? const Color(0xff58d7b6) : const Color(0xff00795b),
      DockerGroup.abnormal => Theme.of(context).colorScheme.error,
      _ => Theme.of(context).colorScheme.onSurfaceVariant,
    };

class _Notice extends StatelessWidget {
  const _Notice(this.message, {this.action, this.onTap, this.empty = false});
  final String message;
  final String? action;
  final VoidCallback? onTap;
  final bool empty;
  @override
  Widget build(BuildContext context) => Padding(
      padding: EdgeInsets.symmetric(vertical: empty ? 48 : 12, horizontal: 12),
      child: Column(children: [
        if (empty) ...[
          Icon(CupertinoIcons.tray,
              size: 64,
              color:
                  Theme.of(context).colorScheme.outline.withValues(alpha: .52)),
          const SizedBox(height: 16)
        ],
        Text(message,
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                color: Theme.of(context).colorScheme.onSurfaceVariant)),
        if (action != null && onTap != null)
          TextButton(onPressed: onTap, child: Text(action!))
      ]));
}
