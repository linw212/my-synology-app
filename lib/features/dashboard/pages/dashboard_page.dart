import '../home_layout.dart';
import '../../management_navigation.dart';
import '../../cinema/page.dart';
import '../../music/pages/music_page.dart';
import '../../packages/pages/packages_page.dart';
import '../../../shared/widgets/nas_problem.dart';
import 'package:flutter/cupertino.dart'
    show CupertinoIcons, CupertinoActivityIndicator;
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import '../../../app/l10n.dart';
import '../../../core/activity/activity_cubit.dart';
import '../../../core/auth/bloc/auth_bloc.dart';
import '../../../core/system/bloc/system_bloc.dart';
import '../../../core/system/models/system_info.dart';
import '../../../shared/widgets/glass.dart';
import '../../performance/pages/performance_page.dart';

class DashboardPage extends StatelessWidget {
  final ValueChanged<int>? onNavigate;
  const DashboardPage({super.key, this.onNavigate});

  @override
  Widget build(BuildContext context) {
    final editor = context.watch<HomeLayoutCubit?>();
    final quick = editor?.state.quick ?? defaultQuick;
    final auth = context.watch<AuthBloc>().state;
    final name = auth is Authenticated ? auth.user.username : context.tr('用户');
    final activity = context.watch<ActivityCubit?>()?.state ?? const [];
    final theme = Theme.of(context);
    return RefreshIndicator.adaptive(
        onRefresh: () => refreshSystem(context),
        child: SingleChildScrollView(
            primary: true,
            physics: const AlwaysScrollableScrollPhysics(),
            padding: EdgeInsets.fromLTRB(GlassLayout.gutter, 16,
                GlassLayout.gutter, MediaQuery.paddingOf(context).bottom + 22),
            child: Center(
                child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 850),
                    child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Row(children: [
                            IconButton(
                                tooltip: context.english ? 'Profile' : '我的',
                                onPressed: () =>
                                    Scaffold.of(context).openDrawer(),
                                icon: CircleAvatar(
                                    radius: 21,
                                    backgroundColor: const Color(0xff2479e5),
                                    foregroundColor: Colors.white,
                                    child: Text(
                                        name.isEmpty
                                            ? 'U'
                                            : name.characters.first
                                                .toUpperCase(),
                                        style: const TextStyle(
                                            fontWeight: FontWeight.w700)))),
                            const SizedBox(width: 10),
                            Expanded(
                                child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                  Text(context.english ? 'Home' : '首页',
                                      style: theme.textTheme.headlineMedium),
                                  Text(
                                      context.english
                                          ? 'Welcome, $name'
                                          : '欢迎回来，$name',
                                      style: theme.textTheme.bodyMedium
                                          ?.copyWith(
                                              color: theme.colorScheme
                                                  .onSurfaceVariant),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis),
                                ])),
                          ]),
                          const SizedBox(height: 20),
                          BlocBuilder<SystemBloc, SystemState>(
                              builder: (context, state) {
                            final loaded = state is SystemLoaded ? state : null;
                            final info = loaded?.info;
                            return Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  GlassPanel(
                                      radius: 30,
                                      onTap: () =>
                                          openPerformance(context, 'storage'),
                                      padding: const EdgeInsets.fromLTRB(
                                          20, 16, 16, 18),
                                      child: Column(children: [
                                        Row(children: [
                                          Expanded(
                                              child: Column(
                                                  crossAxisAlignment:
                                                      CrossAxisAlignment.start,
                                                  children: [
                                                Text(
                                                    info?.model.isNotEmpty ==
                                                            true
                                                        ? info!.model
                                                        : 'Synology NAS',
                                                    style: theme
                                                        .textTheme.titleLarge,
                                                    maxLines: 1,
                                                    overflow:
                                                        TextOverflow.ellipsis),
                                                const SizedBox(height: 4),
                                                if (info != null &&
                                                    info.dsmVersionText
                                                        .isNotEmpty)
                                                  Text(info.dsmVersionText,
                                                      style: theme
                                                          .textTheme.bodySmall),
                                                if (auth is Authenticated)
                                                  Text(auth.user.server,
                                                      style: theme
                                                          .textTheme.bodySmall,
                                                      maxLines: 1,
                                                      overflow: TextOverflow
                                                          .ellipsis),
                                              ])),
                                          const SizedBox(width: 12),
                                          const CustomPaint(
                                              size: Size(86, 84),
                                              painter: _DiskStation()),
                                        ]),
                                        if (loaded?.storage?.isNotEmpty ==
                                            true) ...[
                                          const Divider(height: 24),
                                          StorageSummary(loaded!.storage!),
                                        ] else if (state is SystemInitial ||
                                            state is SystemLoading)
                                          const LinearProgressIndicator()
                                        else if (loaded?.utilization?.disks
                                                    .isNotEmpty ==
                                                true &&
                                            !loaded!.noPermission &&
                                            !loaded.storageNoPermission)
                                          ListTile(
                                              contentPadding: EdgeInsets.zero,
                                              title: Text(context.english
                                                  ? 'Disk I/O'
                                                  : '磁盘负载'),
                                              trailing: Text(
                                                  '${(loaded.utilization!.disks.fold<int>(0, (a, d) => a + d.utilization) / loaded.utilization!.disks.length).round()}%')),
                                      ])),
                                  const SizedBox(height: 24),
                                  Row(children: [
                                    Expanded(
                                        child: Text(context.tr('快捷操作'),
                                            style: theme.textTheme.titleMedium
                                                ?.copyWith(fontSize: 19))),
                                    if (editor != null)
                                      TextButton(
                                          onPressed: () => Navigator.push(
                                              context,
                                              MaterialPageRoute(
                                                  builder: (_) =>
                                                      HomeEditor(editor))),
                                          child: Text(
                                              context.english ? 'Edit' : '编辑'))
                                  ]),
                                  GlassPanel(
                                      radius: 26,
                                      padding: const EdgeInsets.symmetric(
                                          horizontal: 8, vertical: 16),
                                      child: Wrap(runSpacing: 16, children: [
                                        for (final id in quick)
                                          FractionallySizedBox(
                                              widthFactor: 1 /
                                                  (quick.length.clamp(1, 4)),
                                              child: InkWell(
                                                  onTap: () {
                                                    switch (id) {
                                                      case 'packages':
                                                        openPackages(context);
                                                      case 'docker':
                                                        openDocker(context);
                                                      case 'cinema':
                                                        openCinema(context);
                                                      case 'notes':
                                                        openNotes(context);
                                                      case 'music':
                                                        openMusic(context);
                                                      case 'performance':
                                                        openPerformance(
                                                            context);
                                                      case 'files':
                                                        onNavigate?.call(1);
                                                      case 'photos':
                                                        onNavigate?.call(2);
                                                      case 'downloads':
                                                        onNavigate?.call(3);
                                                      case 'settings':
                                                        onNavigate?.call(4);
                                                    }
                                                  },
                                                  borderRadius:
                                                      BorderRadius.circular(16),
                                                  child: Column(children: [
                                                    GlassGlyph(
                                                        quickApps[id]!.$1,
                                                        quickApps[id]!.$2,
                                                        size: MediaQuery.sizeOf(
                                                                        context)
                                                                    .width <
                                                                365
                                                            ? 37
                                                            : 42),
                                                    const SizedBox(height: 9),
                                                    FittedBox(
                                                        fit: BoxFit.scaleDown,
                                                        child: Padding(
                                                            padding:
                                                                const EdgeInsets
                                                                    .symmetric(
                                                                    horizontal:
                                                                        4),
                                                            child: Text(
                                                                appLabel(
                                                                    context,
                                                                    id),
                                                                textAlign:
                                                                    TextAlign
                                                                        .center,
                                                                style: theme
                                                                    .textTheme
                                                                    .labelMedium)))
                                                  ])))
                                      ])),
                                  ...[
                                    const SizedBox(height: 10),
                                    Row(children: [
                                      Expanded(
                                          child: Text(
                                              context.english
                                                  ? 'Overview'
                                                  : '运行概览',
                                              style: theme.textTheme.titleMedium
                                                  ?.copyWith(fontSize: 19))),
                                      TextButton(
                                          onPressed: () =>
                                              openPerformance(context),
                                          child: Row(
                                              mainAxisSize: MainAxisSize.min,
                                              children: [
                                                Text(context.tr('系统监控')),
                                                const Icon(
                                                    CupertinoIcons
                                                        .chevron_forward,
                                                    size: 14)
                                              ]))
                                    ]),
                                    if (state is SystemInitial ||
                                        state is SystemLoading ||
                                        loaded?.utilization == null &&
                                            loaded?.pending.contains(
                                                    SystemPart.utilization) ==
                                                true)
                                      const Padding(
                                          padding: EdgeInsets.all(28),
                                          child: CupertinoActivityIndicator())
                                    else if (loaded?.utilization != null)
                                      _metrics(context, loaded!)
                                    else
                                      NasProblem(
                                          message: loaded?.errors[
                                                  SystemPart.utilization] ??
                                              'NAS 暂未返回监控数据',
                                          retry: () => refreshSystem(context)),
                                  ],
                                ]);
                          }),
                          if (activity.isNotEmpty)
                            GlassPanel(
                                margin: const EdgeInsets.only(top: 16),
                                child: Column(children: [
                                  ListTile(
                                      title: Text(context.tr('最近活动')),
                                      trailing: TextButton(
                                          onPressed: context
                                              .read<ActivityCubit>()
                                              .clear,
                                          child: Text(context.tr('清空')))),
                                  for (final item in activity.take(5))
                                    ListTile(
                                        dense: true,
                                        leading:
                                            const Icon(CupertinoIcons.clock),
                                        title: Text(item.text,
                                            overflow: TextOverflow.ellipsis),
                                        trailing: Text(
                                            TimeOfDay.fromDateTime(item.time)
                                                .format(context))),
                                ])),
                        ])))));
  }

  Widget _metrics(BuildContext context, SystemLoaded state) {
    final u = state.utilization!;
    final systemTemp = state.info?.temperature ?? 0;
    final diskOnly = systemTemp == 0 && state.highestDiskTemperature > 0;
    final temp = diskOnly ? state.highestDiskTemperature : systemTemp;
    final hot = temp >= 50 || state.info?.temperatureWarn == true;
    final list = [
      (
        'CPU',
        CupertinoIcons.gauge,
        '${u.cpu.total.round()}%',
        context.tr('处理器负载'),
        const Color(0xff087bf5),
        'cpu'
      ),
      (
        context.tr('内存'),
        CupertinoIcons.layers_fill,
        '${u.memory.usagePercent.round()}%',
        '${u.memory.usedText} / ${u.memory.totalText}',
        const Color(0xff7754d9),
        'cpu'
      ),
      (
        context.tr('下载'),
        CupertinoIcons.arrow_down,
        u.network.rxText,
        '${context.tr('上传')} ${u.network.txText}',
        const Color(0xff008778),
        'network'
      ),
      (
        context.tr('温度'),
        CupertinoIcons.thermometer,
        temp > 0 ? '$temp °C' : context.tr('暂无读数'),
        context.tr(diskOnly
            ? '硬盘最高温度'
            : temp == 0
                ? 'NAS 未返回温度'
                : hot
                    ? '系统温度偏高'
                    : '系统温度'),
        hot ? const Color(0xffce2535) : const Color(0xffe4770b),
        diskOnly ? 'storage' : 'cpu'
      )
    ];
    return LayoutBuilder(builder: (ctx, box) {
      final columns = box.maxWidth >= 700
          ? 4
          : box.maxWidth < 285 ||
                  MediaQuery.textScalerOf(context).scale(14) > 19
              ? 1
              : 2;
      return Wrap(spacing: 14, runSpacing: 14, children: [
        for (final (label, icon, value, detail, color, tab) in list)
          SizedBox(
              width: (box.maxWidth - (columns - 1) * 14) / columns,
              child: GlassPanel(
                  padding: const EdgeInsets.all(16),
                  onTap: () => openPerformance(context, tab),
                  child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(children: [
                          Icon(icon,
                              color: isNight(context)
                                  ? Color.lerp(color, Colors.white, .4)
                                  : color,
                              size: 19),
                          const SizedBox(width: 6),
                          Expanded(
                              child: Text(label,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                      fontSize: 14,
                                      fontWeight: FontWeight.w600))),
                          Icon(CupertinoIcons.chevron_forward,
                              size: 13,
                              color: Theme.of(context)
                                  .colorScheme
                                  .onSurfaceVariant)
                        ]),
                        const SizedBox(height: 11),
                        SizedBox(
                            height: MediaQuery.textScalerOf(context).scale(30),
                            child: FittedBox(
                                fit: BoxFit.scaleDown,
                                alignment: Alignment.centerLeft,
                                child: Text(value,
                                    style: const TextStyle(
                                        fontSize: 25,
                                        fontFeatures: [
                                          FontFeature.tabularFigures()
                                        ],
                                        fontWeight: FontWeight.w700,
                                        letterSpacing: -.65)))),
                        const SizedBox(height: 4),
                        Text(detail,
                            style: Theme.of(context).textTheme.bodySmall,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis)
                      ])))
      ]);
    });
  }
}

class StorageSummary extends StatelessWidget {
  final List<StorageVolume> volumes;
  const StorageSummary(this.volumes, {super.key});
  @override
  Widget build(BuildContext context) {
    final sum = StorageVolume(
        totalSize: volumes.fold(0, (a, v) => a + v.totalSize),
        usedSize: volumes.fold(0, (a, v) => a + v.usedSize));
    final theme = Theme.of(context);
    final percent = sum.usedPercent.clamp(0.0, 100.0);
    final warn = percent > 90;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Row(children: [
        Expanded(
            child:
                Text(context.tr('存储空间'), style: theme.textTheme.titleMedium)),
        if (!warn &&
            sum.totalSize > 0 &&
            MediaQuery.sizeOf(context).width >= 375 &&
            MediaQuery.textScalerOf(context).scale(14) <= 16) ...[
          Text(context.tr('正常'), style: theme.textTheme.bodySmall),
          const SizedBox(width: 8)
        ],
        Text(
            '${warn ? context.tr('即将满') : context.english ? 'Used' : '已用'} ${percent.round()}%',
            style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: warn
                    ? theme.colorScheme.error
                    : theme.colorScheme.primary)),
        const SizedBox(width: 4),
        const Icon(CupertinoIcons.chevron_forward, size: 15)
      ]),
      const SizedBox(height: 12),
      ClipRRect(
          borderRadius: BorderRadius.circular(8),
          child: ColoredBox(
              color: theme.colorScheme.outlineVariant,
              child: TweenAnimationBuilder<double>(
                  tween: Tween(begin: 0, end: percent / 100),
                  duration: glassMotion(context, 500),
                  curve: Curves.easeOutCubic,
                  builder: (_, v, __) => Align(
                      alignment: Alignment.centerLeft,
                      child: FractionallySizedBox(
                          widthFactor: v,
                          child: Container(
                              height: 8,
                              decoration: BoxDecoration(
                                  borderRadius: BorderRadius.circular(8),
                                  gradient: LinearGradient(
                                      colors: warn
                                          ? const [
                                              Color(0xffffad32),
                                              Color(0xffff4047)
                                            ]
                                          : const [
                                              Color(0xff1769ff),
                                              Color(0xff0dc2ec)
                                            ])))))))),
      const SizedBox(height: 12),
      Wrap(spacing: 16, runSpacing: 6, children: [
        Text('${sum.usedSizeText} / ${sum.totalSizeText}',
            style: theme.textTheme.bodySmall),
        Text('${context.english ? 'Free' : '可用'} ${sum.freeSizeText}',
            style: theme.textTheme.bodySmall)
      ]),
      if (volumes.length > 1)
        for (final v in volumes)
          Padding(
              padding: const EdgeInsets.only(top: 9),
              child: Row(children: [
                Expanded(
                    child: Text(v.name.isEmpty ? 'volume${v.id}' : v.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodySmall)),
                Text('${v.usedSizeText} / ${v.totalSizeText}',
                    style: theme.textTheme.bodySmall)
              ]))
    ]);
  }
}

class _DiskStation extends CustomPainter {
  const _DiskStation();
  @override
  void paint(Canvas c, Size s) {
    void facet(List<Offset> points, Color a, Color b) {
      final path = Path()..addPolygon(points, true);
      c.drawPath(
          path,
          Paint()
            ..shader = LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [a, b]).createShader(path.getBounds()));
    }

    c.drawOval(
        const Rect.fromLTWH(9, 68, 69, 9),
        Paint()
          ..color = const Color(0x44345e96)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 5));
    facet(const [Offset(9, 16), Offset(29, 6), Offset(78, 10), Offset(60, 21)],
        const Color(0xff8196ad), const Color(0xff33415b));
    facet(
        const [Offset(60, 21), Offset(78, 10), Offset(78, 64), Offset(60, 76)],
        const Color(0xff384e68),
        const Color(0xff111d32));
    facet(const [Offset(9, 16), Offset(60, 21), Offset(60, 76), Offset(9, 71)],
        const Color(0xff334055), const Color(0xff0e182b));
    c.save();
    c.translate(9, 16);
    c.skew(0, .098);
    for (final x in [4.0, 22.0]) {
      c.drawRRect(
          RRect.fromRectAndRadius(
              Rect.fromLTWH(x, 4, 16, 47), const Radius.circular(2)),
          Paint()..color = const Color(0xff090f1c));
      c.drawRRect(
          RRect.fromRectAndRadius(
              Rect.fromLTWH(x + 1.5, 5.5, 13, 37), const Radius.circular(1.5)),
          Paint()
            ..shader = const LinearGradient(
                    colors: [Color(0xff556579), Color(0xff202d41)])
                .createShader(Rect.fromLTWH(x, 4, 15, 10)));
      c.drawCircle(Offset(x + 8, 46), 1.8, Paint()..color = Colors.blueGrey);
    }
    for (var i = 0; i < 4; i++) {
      c.drawCircle(
          Offset(44, 8 + i * 5), 1.1, Paint()..color = const Color(0xff53ffb2));
    }
    c.drawCircle(
        const Offset(44, 46), 2.3, Paint()..color = const Color(0xff49baff));
    c.restore();
  }

  @override
  bool shouldRepaint(_DiskStation old) => false;
}
