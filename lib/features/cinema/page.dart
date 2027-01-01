import '../../shared/widgets/glass_dock.dart';
import 'dart:async';
import 'dart:ui' as ui;
import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import '../../app/l10n.dart';
import '../../core/cinema/config.dart';
import '../../core/cinema/catalog.dart';
import '../../core/cinema/frame.dart';
import '../../core/cinema/online_metadata.dart';
import '../../core/cinema/video_station.dart';
import '../../core/cinema/cubit.dart';
import '../../core/cinema/scan.dart';
import '../../core/music/music_cubit.dart';
import '../../shared/widgets/glass.dart';
import 'player.dart';
part 'manage.dart';
part 'station.dart';
part 'search.dart';
part 'episodes.dart';
part 'cover.dart';
part 'editor.dart';
part 'detail_ui.dart';
part 'detail_hero.dart';
part 'episode_shelf.dart';

void openCinema(BuildContext context, {bool manage = false}) {
  final cubit = context.read<CinemaCubit>()..refresh();
  if (!manage) unawaited(cubit.discoverVideo());
  final music = context.read<MusicCubit>();
  Navigator.push(
      context,
      MaterialPageRoute<void>(
          builder: (_) => BlocProvider.value(
              value: cubit,
              child: CinemaPage(manage: manage, pauseMusic: music.pause))));
}

class CinemaPage extends StatefulWidget {
  const CinemaPage({super.key, this.manage = false, this.pauseMusic});
  final bool manage;
  final VoidCallback? pauseMusic;
  @override
  State<CinemaPage> createState() => _CinemaPageState();
}

class _CinemaPageState extends State<CinemaPage> with WidgetsBindingObserver {
  late final c = context.read<CinemaCubit>();
  String _label(CinemaItem e) => e.episode == null
      ? c.fileProfile(e).year?.toString() ??
          e.path.split('.').last.toUpperCase()
      : 'S${(e.season ?? 1).toString().padLeft(2, "0")} · E${e.episode.toString().padLeft(2, "0")}';

  late bool manage = widget.manage;
  String? library, detail;
  final search = TextEditingController();
  static const tabs = ['影视', '媒体库', '设置'];
  int tab = 0;
  String? collection;
  String get filter => collection ?? '全部';
  void enter(String name, {String? id}) => setState(() {
        collection = name;
        library = id;
      });
  bool searching = false, opening = false, hidden = false;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    if (!c.isClosed) c.cancel(hide: true);
    search.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.hidden) {
      hidden = true;
      c.cancel(hide: true);
    } else if (state == AppLifecycleState.resumed && hidden) {
      hidden = false;
      if (!widget.manage) unawaited(c.discoverVideo());
      c.refresh();
    }
  }

  Future<void> play(CinemaItem item, {bool restart = false}) async {
    if (opening || hidden || c.isClosed) return;
    setState(() => opening = true);
    final queue = episodes(c.items, item);
    final index = queue.indexOf(item);
    final next =
        index >= 0 && index + 1 < queue.length ? queue[index + 1] : null;
    final allowed = await c.authorized(item);
    if (!mounted) return;
    setState(() => opening = false);
    if (hidden || c.isClosed || ModalRoute.of(context)?.isCurrent != true) {
      return;
    }
    if (!allowed) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(context.tr('无法确认播放权限，请刷新'))));
      c.refresh();
      return;
    }

    bool advance = false;
    await Navigator.push(
        context,
        MaterialPageRoute<void>(
            builder: (_) => CinemaPlayer(
                title: '${c.fileProfile(item).title}  ${_label(item)}',
                url: c.url(item),
                beforePlay: widget.pauseMusic,
                startMs:
                    restart || c.fraction(item) >= .99 ? 0 : c.position(item),
                onProgress: (p, d) => c.progress(item, p, d),
                revalidate: () => c.authorized(item),
                subtitle: item.subtitle == null
                    ? null
                    : c.scanner.read(item.subtitle!, 2097152),
                autoNext: c.autoNext,
                nextTitle: next == null
                    ? null
                    : '${c.fileProfile(next).title} · ${_label(next)}',
                onNext: next == null
                    ? null
                    : () {
                        advance = true;
                      })));
    if (mounted && advance && next != null) {
      setState(() => detail = next.path);
      await play(next);
    }
  }

  bool get root =>
      detail == null &&
      collection == null &&
      !searching &&
      manage == widget.manage;
  void back() => setState(() {
        if (detail != null) {
          detail = null;
        } else if (searching) {
          searching = false;
          search.clear();
          if (collection == null) library = null;
        } else if (manage) {
          manage = widget.manage;
        } else {
          collection = null;
          library = null;
        }
      });
  @override
  Widget build(BuildContext context) => BlocConsumer<CinemaCubit, int>(
      listener: (_, __) {
        // A refresh temporarily clears the index. Wait for the completed scan.
        if (!c.busy &&
            !hidden &&
            detail != null &&
            !c.items.any((item) => item.path == detail)) {
          detail = null;
        }
      },
      builder: (context, _) => _page(context));

  Widget _page(BuildContext context) {
    final selected = c.items.where((e) => e.path == detail).firstOrNull;
    final title = manage
        ? '影视库管理'
        : selected == null
            ? tabs[tab]
            : '影片详情';
    return PopScope(
        canPop: root,
        onPopInvokedWithResult: (ok, _) {
          if (!ok) back();
        },
        child: GlassScaffold(
            appBar: GlassBar(
                title: Text(context.tr(title)),
                leading: root ? null : BackButton(onPressed: back),
                actions: [
                  if (!manage && selected == null && tab != 2) ...[
                    IconButton(
                        tooltip: context.tr('搜索'),
                        icon: const Icon(Icons.search),
                        onPressed: () => setState(() {
                              searching = !searching;
                              search.clear();
                            })),
                    IconButton(
                        tooltip: context.tr('影视库管理'),
                        icon: const Icon(Icons.tune_rounded),
                        onPressed: () => setState(() {
                              manage = true;
                              searching = false;
                              search.clear();
                            })),
                  ],
                  IconButton(
                      tooltip: context.tr(c.busy ? '停止扫描' : '刷新'),
                      icon: Icon(
                          c.busy ? Icons.stop_circle_outlined : Icons.refresh),
                      onPressed: c.saving
                          ? null
                          : () {
                              if (c.busy) {
                                c.cancel();
                                return;
                              }
                              if (!manage) unawaited(c.discoverVideo());
                              c.refresh();
                            })
                ]),
            bottomNavigationBar: manage ||
                    detail != null ||
                    MediaQuery.viewInsetsOf(context).bottom > 0
                ? null
                : GlassDock(
                    index: tab,
                    onSelect: (index) {
                      FocusScope.of(context).unfocus();
                      setState(() {
                        tab = index;
                        collection = null;
                        library = null;
                        searching = false;
                        search.clear();
                      });
                    },
                    items: [
                        (Icons.movie_outlined, Icons.movie, context.tr('影视')),
                        (
                          Icons.folder_outlined,
                          Icons.folder,
                          context.tr('媒体库')
                        ),
                        (
                          Icons.settings_outlined,
                          Icons.settings,
                          context.tr('设置')
                        ),
                      ]),
            body: SafeArea(
                child: Column(children: [
              if (opening || c.busy)
                const LinearProgressIndicator(minHeight: 2),
              if (c.busy ||
                  c.errors > 0 ||
                  (c.notice != null && c.videoLibraries.isEmpty) ||
                  manage)
                Padding(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                    child: Text(
                        c.notice != null
                            ? context.tr(c.notice!)
                            : '${c.directories} ${context.tr("目录")} · ${c.items.length} ${context.tr("视频")} · ${c.skipped} ${context.tr("跳过")} · ${c.errors} ${context.tr("失败")}',
                        style: Theme.of(context).textTheme.bodySmall)),
              Expanded(
                  child: manage
                      ? _Manage(c)
                      : selected != null
                          ? _details(selected)
                          : tab == 2
                              ? _settings()
                              : tab == 1 && collection == null && !searching
                                  ? _library()
                                  : _browse())
            ]))));
  }

  Widget _browse() {
    final homeResume = c.videoResume
        .where((v) => v.lib.kind != VideoKind.home)
        .take(3)
        .toList();
    final libs = {for (final s in c.sources) s.library: s.name};
    if (library != null && !libs.containsKey(library) && !c.busy) {
      library = null;
    }
    final query = search.text.trim().toLowerCase();
    final remote = searching && c.videoLibraries.isNotEmpty;
    final rows = c.items
        .where((e) =>
            (library == null || library == e.library) &&
            (query.isEmpty ||
                c.fileProfile(e).title.toLowerCase().contains(query) ||
                e.path.split('/').last.toLowerCase().contains(query)) &&
            _matches(e, filter))
        .toList();
    final recent = filter == '观看历史' || filter == '继续观看';
    rows.sort((a, b) => recent
        ? c.watched(b).compareTo(c.watched(a))
        : b.modified.compareTo(a.modified));
    final resume = rows
        .where((e) => c.position(e) > 0 && c.fraction(e) < .99)
        .fold<CinemaItem?>(
            null, (a, b) => a == null || c.watched(b) > c.watched(a) ? b : a);

    final grouped = <(String, String)>{};
    final cards = rows
        .where((e) =>
            filter != '全部' ||
            e.episode == null ||
            grouped.add((e.library, e.title)))
        .toList();
    void show(CinemaItem e) {
      FocusScope.of(context).unfocus();
      setState(() => detail = e.path);
    }

    if (tab == 0 &&
        !searching &&
        collection == null &&
        (cards.isNotEmpty || c.videoLibraries.isNotEmpty)) {
      final groups = <String, List<CinemaItem>>{};
      for (final e in cards) {
        (groups[e.library] ??= []).add(e);
      }
      return ListView(
          key: const PageStorageKey('cinema-home'),
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
          children: [
            if (homeResume.isNotEmpty) ...[
              Text(context.tr('继续观看'),
                  style: Theme.of(context).textTheme.titleLarge),
              for (final v in homeResume)
                _resumeTile(context, c, v, widget.pauseMusic),
            ],
            _StationSection(c, widget.pauseMusic, previews: true),
            if (c.videoLibraries.isNotEmpty && c.notice != null)
              ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('File Station'),
                  subtitle: Text(context.tr(c.notice!)),
                  trailing: IconButton(
                      onPressed: c.refresh,
                      tooltip: context.tr('重试'),
                      icon: const Icon(Icons.refresh))),
            if (resume != null) _banner(resume, () => show(resume)),
            const SizedBox(height: 12),
            if (libs.isNotEmpty)
              SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(children: [
                    for (final l in libs.entries)
                      Padding(
                          padding: const EdgeInsets.only(right: 8),
                          child: ActionChip(
                              avatar: const Icon(Icons.video_library_outlined),
                              label: Text(l.value),
                              onPressed: () => enter('全部', id: l.key)))
                  ])),
            for (final l in libs.entries)
              if (groups.containsKey(l.key)) ...[
                ListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(l.value,
                        style: Theme.of(context).textTheme.titleLarge),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () => enter('全部', id: l.key)),
                SizedBox(
                    height: 180,
                    child: ListView.separated(
                        key: PageStorageKey(('shelf', l.key)),
                        scrollDirection: Axis.horizontal,
                        itemCount: groups[l.key]!.length,
                        separatorBuilder: (_, __) => const SizedBox(width: 10),
                        itemBuilder: (_, i) {
                          final e = groups[l.key]![i];
                          return SizedBox(
                              width: 120, child: _card(e, () => show(e)));
                        }))
              ]
          ]);
    }
    return CustomScrollView(
        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
        key: PageStorageKey(('cinema', tab, searching, library, filter)),
        slivers: [
          SliverToBoxAdapter(
              child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                  child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        if (!searching && filter == '继续观看' && library == null)
                          for (final v in c.videoResume)
                            _resumeTile(context, c, v, widget.pauseMusic),
                        if (!searching && collection == null)
                          _StationSection(c, widget.pauseMusic),
                        if (searching)
                          TextField(
                              controller: search,
                              autofocus: search.text.isEmpty,
                              textInputAction: TextInputAction.search,
                              decoration: InputDecoration(
                                  prefixIcon: const Icon(Icons.search),
                                  suffixIcon: search.text.isEmpty
                                      ? null
                                      : IconButton(
                                          tooltip: context.tr('清空搜索'),
                                          icon: const Icon(Icons.clear),
                                          onPressed: () =>
                                              setState(search.clear),
                                        ),
                                  hintText: remote
                                      ? context.tr('搜索')
                                      : context.tr('搜索已扫描的影片')),
                              onChanged: (_) => setState(() {})),
                        if (remote && query.isNotEmpty)
                          _RemoteSearch(
                              key: ValueKey(
                                  (search.text.trim(), c.videoLibraries)),
                              c: c,
                              query: search.text.trim(),
                              pauseMusic: widget.pauseMusic),
                        if (libs.isNotEmpty)
                          SingleChildScrollView(
                              scrollDirection: Axis.horizontal,
                              padding: const EdgeInsets.only(top: 12),
                              child: Row(children: [
                                for (final entry in <String?, String>{
                                  null: context.tr('所有媒体库'),
                                  ...libs
                                }.entries)
                                  Padding(
                                      padding: const EdgeInsets.only(right: 8),
                                      child: ChoiceChip(
                                          showCheckmark: false,
                                          label: Text(entry.value),
                                          selected: library == entry.key,
                                          onSelected: (_) => setState(
                                              () => library = entry.key)))
                              ])),
                        if (!remote || libs.isNotEmpty)
                          Padding(
                              padding: const EdgeInsets.symmetric(vertical: 12),
                              child: Text(
                                  remote
                                      ? (context.english
                                          ? 'Scanned files'
                                          : '已扫描内容')
                                      : context.tr(switch (filter) {
                                          '全部' => '最近更新',
                                          '收藏' => '我的收藏',
                                          '待看' => '待看片单',
                                          _ => filter
                                        }),
                                  style:
                                      Theme.of(context).textTheme.titleLarge))
                      ]))),
          if ((remote && libs.isEmpty) ||
              (!searching &&
                  library == null &&
                  cards.isEmpty &&
                  filter == "继续观看" &&
                  c.videoResume.isNotEmpty))
            const SliverToBoxAdapter()
          else if (cards.isEmpty)
            SliverFillRemaining(
                hasScrollBody: false,
                child: Center(
                    child: Padding(
                        padding: const EdgeInsets.all(24),
                        child:
                            Column(mainAxisSize: MainAxisSize.min, children: [
                          const Icon(Icons.movie_filter_outlined, size: 48),
                          const SizedBox(height: 14),
                          Text(
                              context.tr(c.busy
                                  ? '正在扫描媒体库'
                                  : libs.isEmpty
                                      ? '暂无可访问的媒体库'
                                      : '暂无匹配影片'),
                              style: Theme.of(context).textTheme.titleMedium),
                          if (!c.busy && libs.isEmpty) ...[
                            const SizedBox(height: 8),
                            Text(c.base,
                                textAlign: TextAlign.center,
                                style: Theme.of(context).textTheme.bodySmall),
                            const SizedBox(height: 8),
                            Text(
                                context.tr(c.manager
                                    ? '创建媒体库，或选择已有的共享配置目录。'
                                    : '请选择管理员提供的配置目录。若目录正确，请联系管理员确认共享权限。'),
                                textAlign: TextAlign.center),
                            const SizedBox(height: 16),
                            if (c.manager)
                              FilledButton.icon(
                                  icon: const Icon(Icons.add),
                                  label: Text(context.tr('添加媒体库')),
                                  onPressed: c.saving
                                      ? null
                                      : () => _edit(context, c)),
                            TextButton.icon(
                                icon: const Icon(Icons.folder_open),
                                onPressed: c.saving
                                    ? null
                                    : () => _chooseBase(context, c),
                                label: Text(context.tr('选择配置目录')))
                          ]
                        ]))))
          else
            SliverPadding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
                sliver: SliverGrid.builder(
                    gridDelegate:
                        const SliverGridDelegateWithMaxCrossAxisExtent(
                            maxCrossAxisExtent: 170,
                            childAspectRatio: 2 / 3,
                            crossAxisSpacing: 10,
                            mainAxisSpacing: 14),
                    itemCount: cards.length,
                    itemBuilder: (_, i) {
                      final e = cards[i];
                      return _card(e, () => show(e));
                    }))
        ]);
  }

  Widget _card(CinemaItem e, VoidCallback tap) {
    final profile = c.fileProfile(e);
    final hasArtwork = profile.poster != null || e.poster != null;
    final progress = c.position(e) > 0 ? c.fraction(e) : 0.0;
    return InkWell(
      borderRadius: BorderRadius.circular(14),
      onTap: tap,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: ClipRRect(
              borderRadius: BorderRadius.circular(14),
              child: Stack(
                fit: StackFit.expand,
                children: [
                  _cover(
                    e,
                    hasArtwork
                        ? const SizedBox.shrink()
                        : Padding(
                            padding: const EdgeInsets.all(10),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              mainAxisAlignment: MainAxisAlignment.end,
                              children: [
                                Text(
                                  profile.title,
                                  maxLines: 3,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontSize: 15,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                Text(
                                  _label(e),
                                  style: const TextStyle(
                                    fontSize: 11,
                                    color: Colors.white70,
                                  ),
                                ),
                              ],
                            ),
                          ),
                    scrim: !hasArtwork,
                  ),
                  if (progress > 0)
                    Positioned(
                      left: 0,
                      right: 0,
                      bottom: 0,
                      child: LinearProgressIndicator(
                        value: progress.clamp(0.0, 1.0),
                        color: const Color(0xffffb17e),
                        backgroundColor: Colors.black26,
                        minHeight: 3,
                      ),
                    ),
                ],
              ),
            ),
          ),
          if (hasArtwork) ...[
            const SizedBox(height: 6),
            Text(
              profile.title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.titleSmall,
            ),
            Text(
              _label(e),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ],
        ],
      ),
    );
  }

  bool _matches(CinemaItem e, String kind) => switch (kind) {
        '收藏' => c.marked(e, 'star'),
        '待看' => c.marked(e, 'later'),
        '观看历史' => c.watched(e) > 0,
        '继续观看' => c.position(e) > 0 && c.fraction(e) < .99,
        _ => true
      };
  Widget _group(String title, List<Widget> rows) =>
      Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Padding(
            padding: const EdgeInsets.symmetric(vertical: 12),
            child: Text(context.tr(title),
                style: Theme.of(context).textTheme.titleMedium)),
        GlassPanel(
            child: Column(children: [
          for (final (i, row) in rows.indexed) ...[
            if (i > 0) const Divider(height: 1, indent: 54),
            row
          ]
        ]))
      ]);
  Widget _settings() {
    final en = context.english;
    return ListView(padding: const EdgeInsets.all(16), children: [
      _group('播放偏好', [
        SwitchListTile.adaptive(
            title: Text(context.tr('自动播放下一集')),
            value: c.autoNext,
            onChanged: c.setAutoNext),
        SwitchListTile.adaptive(
            title: Text(context.tr('读取 NAS 观看进度（实验性）')),
            subtitle: Text(context.tr('开启后合并 Video Station 只读进度；不向 NAS 写入记录')),
            value: c.syncRemoteProgress,
            onChanged: c.setSyncRemoteProgress),
      ]),
      _group('媒体库', [
        ListTile(
            leading: const Icon(Icons.folder_open),
            title: Text(context.tr('影视库管理')),
            subtitle: Text(c.base),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => setState(() => manage = true))
      ]),
      _group('服务能力状态', [
        ListTile(
          leading: const Icon(Icons.high_quality_outlined),
          title: Text(context.tr('服务端转码')),
          subtitle: Text(c.videoTranscodeSupported
              ? (en ? 'Supported (HLS qualities)' : '支持（HLS 多画质）')
              : (en ? 'Unavailable or disabled' : '未启用或不可用')),
        ),
        ListTile(
          leading: const Icon(Icons.cast_outlined),
          title: Text(context.tr('Video Station 投屏')),
          subtitle: Text(c.videoRendererAllowed && c.videoCastSupported
              ? (en ? 'Authorized' : '已授权')
              : (en
                  ? 'Not authorized for this account (renderer)'
                  : '当前账号未授权 (renderer)')),
        ),
        ListTile(
          leading: const Icon(Icons.collections_bookmark_outlined),
          title: Text(context.tr('Video Station 片单')),
          subtitle: Text(c.videoCollections.isNotEmpty
              ? (en
                  ? 'Available (${c.videoCollections.length})'
                  : '可用（${c.videoCollections.length} 个）')
              : (en ? 'None or unavailable' : '无或不可用')),
        ),
        ListTile(
          leading: const Icon(Icons.picture_in_picture_alt_outlined),
          title: Text(context.tr('本机画中画')),
          subtitle: Text(
              !kIsWeb && defaultTargetPlatform == TargetPlatform.android
                  ? (en ? 'Native Android support' : 'Android 原生支持')
                  : (en ? 'Android only' : '仅 Android 支持')),
        ),
        ListTile(
          leading: const Icon(Icons.screenshot_monitor_outlined),
          title: Text(context.tr('视频抽帧封面')),
          subtitle: Text(CinemaFrames.supported
              ? (en ? 'Manual capture on Android' : 'Android 手动截帧')
              : (en ? 'Android only' : '仅 Android 支持')),
        ),
      ]),
    ]);
  }

  Widget _library() {
    final libs = {for (final s in c.sources) s.library: s.name};
    final counts = <String, int>{};
    final seen = <(String, String)>{};
    for (final e in c.items) {
      if (e.episode == null || seen.add((e.library, e.title))) {
        counts[e.library] = (counts[e.library] ?? 0) + 1;
      }
    }
    Widget row(IconData icon, String title, int count, VoidCallback tap) =>
        ListTile(
            leading: Icon(icon),
            title: Text(title),
            trailing: Row(
                mainAxisSize: MainAxisSize.min,
                children: [Text('$count'), const Icon(Icons.chevron_right)]),
            onTap: tap);
    return ListView(
        key: const PageStorageKey('cinema-library'),
        padding: const EdgeInsets.all(16),
        children: [
          _StationSection(c, widget.pauseMusic),
          if (c.videoCollections.isNotEmpty)
            _group('Video Station 片单与收藏', [
              for (final col in c.videoCollections)
                ListTile(
                  leading: const Icon(Icons.collections_bookmark_outlined),
                  title: Text(_collectionLabel(context, col)),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => Navigator.push(
                    context,
                    MaterialPageRoute<void>(
                      builder: (_) => BlocProvider.value(
                        value: c,
                        child: _StationCollectionBrowser(
                            c, col, widget.pauseMusic),
                      ),
                    ),
                  ),
                ),
            ]),
          _group('个人片单', [
            for (final (name, icon) in [
              ('继续观看', Icons.play_circle_outline),
              ('收藏', Icons.favorite_border),
              ('待看', Icons.bookmark_border),
              ('观看历史', Icons.history)
            ])
              row(
                  icon,
                  context.tr(name),
                  c.items.where((e) => _matches(e, name)).length +
                      (name == '继续观看' ? c.videoResume.length : 0),
                  () => enter(name))
          ]),
          _group('媒体库', [
            row(Icons.grid_view, context.tr('全部'),
                counts.values.fold<int>(0, (a, b) => a + b), () => enter('全部')),
            for (final l in libs.entries)
              row(Icons.video_library_outlined, l.value, counts[l.key] ?? 0,
                  () => enter('全部', id: l.key))
          ])
        ]);
  }

  Widget _banner(CinemaItem e, VoidCallback? tap) => GestureDetector(
      onTap: tap,
      child: SizedBox(
          height: 224,
          child: ClipRRect(
              borderRadius: BorderRadius.circular(22),
              child: _cover(
                  e,
                  Padding(
                      padding: const EdgeInsets.all(18),
                      child: Column(
                          mainAxisAlignment: MainAxisAlignment.end,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(c.fileProfile(e).title,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                    fontWeight: FontWeight.w800,
                                    fontSize: 26,
                                    height: 1.1,
                                    letterSpacing: -.6)),
                            const SizedBox(height: 6),
                            Text(
                                '${_label(e)}${c.position(e) > 0 ? "   ·   ${(100 * c.fraction(e)).round()}%" : ""}'),
                            const SizedBox(height: 12),
                            FilledButton.icon(
                                style: FilledButton.styleFrom(
                                    shape: const StadiumBorder(),
                                    backgroundColor: Colors.white,
                                    foregroundColor: Colors.black),
                                onPressed: () => play(e),
                                icon: const Icon(Icons.play_arrow_rounded),
                                label: Text(context.tr(
                                    c.position(e) > 0 && c.fraction(e) < .99
                                        ? '继续观看'
                                        : '播放')))
                          ]))))));
  Widget _cover(CinemaItem e, Widget child, {bool scrim = true}) => ClipRRect(
      borderRadius: BorderRadius.circular(16),
      child: Stack(fit: StackFit.expand, children: [
        DecoratedBox(
            decoration: BoxDecoration(
                gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [
              const [
                Color(0xffa64e35),
                Color(0xff316e82),
                Color(0xff65548c),
                Color(0xff97704a)
              ][e.title.hashCode % 4],
              const Color(0xff101721)
            ]))),
        if (c.fileProfile(e).poster case final Uint8List bytes)
          Image.memory(bytes,
              fit: BoxFit.cover,
              errorBuilder: (_, __, ___) => const SizedBox.shrink())
        else if (e.poster != null)
          _Poster(key: ValueKey(e.poster), path: e.poster!),
        if (scrim)
          const DecoratedBox(
              decoration: BoxDecoration(
                  gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [Colors.transparent, Color(0xdd080d15)]))),
        DefaultTextStyle(
            style: const TextStyle(color: Colors.white), child: child)
      ]));
  OnlineMediaKind? _sharedOnlineKind(CinemaItem item) {
    final source = c.sources
        .where((s) => s.library == item.library && s.id == item.source)
        .firstOrNull;
    return switch (source?.type) {
      'anime' => OnlineMediaKind.anime,
      'movie' => OnlineMediaKind.movie,
      'series' => OnlineMediaKind.tv,
      'documentary' =>
        item.episode != null ? OnlineMediaKind.tv : OnlineMediaKind.movie,
      _ => null,
    };
  }

  Widget _details(CinemaItem item) {
    final profile = c.fileProfile(item);
    final list = episodes(c.items, item);
    final resuming = c.position(item) > 0 && c.fraction(item) < .99;
    final libName =
        c.sources.where((s) => s.library == item.library).firstOrNull?.name ??
            item.library;
    final ext =
        item.path.contains('.') ? item.path.split('.').last.toUpperCase() : '';
    final fileName = item.path.split('/').last;
    final metaLine = <String>[
      if (profile.year != null) '${profile.year}',
      if (item.genres.isNotEmpty) item.genres.join(' · '),
      item.episode != null
          ? (context.english ? 'Series' : '电视剧')
          : (context.english ? 'Movie' : '电影'),
      if (libName.isNotEmpty) libName,
    ];
    final badges = <String>[
      if (ext.isNotEmpty) ext,
      if (item.subtitle != null) context.tr('字幕'),
    ];
    final epCards = [
      for (final e in list)
        _EpisodeCardData(
          title: _label(e),
          subtitle: e.path.split('/').last,
          badge:
              e.path.contains('.') ? e.path.split('.').last.toUpperCase() : '',
          progress: c.position(e) > 0 ? c.fraction(e) : 0,
          selected: e.path == item.path,
          onTap: () {
            setState(() => detail = e.path);
            play(e);
          },
        ),
    ];
    final fileSize = _formatBytes(item.size);
    final modDate = _formatUnixDate(item.modified);

    return ListView(
      padding: const EdgeInsets.fromLTRB(
        GlassLayout.gutter,
        8,
        GlassLayout.gutter,
        32,
      ),
      children: [
        _CinemaHeroHeader(
          title: profile.title,
          subtitle: item.episode != null ? _label(item) : null,
          seed: item.title.hashCode,
          tag: item.episode != null ? 'SERIES' : 'FILM',
          posterBytes: profile.poster,
          posterPath: profile.poster == null ? item.poster : null,
          rounded: true,
          splitPoster: item.episode != null,
          rating: item.rating,
          year: profile.year,
          progress: resuming ? c.fraction(item) : null,
        ),
        const SizedBox(height: 16),
        _CinemaMetaBlock(
          rating: item.episode == null ? item.rating : null,
          metaLine: metaLine,
          badges: badges,
        ),
        const SizedBox(height: 16),
        _CinemaActionRow(
          primaryLabel: context.tr(resuming ? '继续观看' : '播放'),
          onPrimary: () => play(item),
          secondaryActions: [
            _RoundAction(
              icon: c.marked(item, 'star')
                  ? Icons.favorite
                  : Icons.favorite_border,
              tooltip: context.tr('收藏'),
              active: c.marked(item, 'star'),
              onTap: () => c.mark(item, 'star'),
            ),
            _RoundAction(
              icon: c.marked(item, 'later')
                  ? Icons.bookmark
                  : Icons.bookmark_border,
              tooltip: context.tr('待看'),
              active: c.marked(item, 'later'),
              onTap: () => c.mark(item, 'later'),
            ),
            if (resuming)
              _RoundAction(
                icon: Icons.replay_rounded,
                tooltip: context.tr('从头播放'),
                onTap: () => play(item, restart: true),
              ),
          ],
        ),
        const SizedBox(height: 10),
        Wrap(
          spacing: 8,
          runSpacing: 4,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            _editButton(
              context,
              c,
              profile,
              onlineKind: _sharedOnlineKind(item),
              extractFrame: () => CinemaFrames.extract(
                allowed: () => c.authorized(item),
                open: () async => VideoStream.direct(c.url(item)),
              ),
            ),
          ],
        ),
        if (profile.summary.isNotEmpty) ...[
          const SizedBox(height: 12),
          _ExpandableSynopsis(profile.summary),
        ],
        if (item.episode != null && epCards.isNotEmpty)
          _EpisodeShelf(
            episodes: epCards,
            totalCount: epCards.length,
            onShowAll: epCards.length > 1
                ? () => _showAllEpisodesSheet(context, epCards)
                : null,
          ),
        _CastStrip(item.credits),
        _CinemaInfoCard(
          title: context.tr('文件信息'),
          fields: [
            if (fileSize.isNotEmpty) _InfoField(context.tr('文件大小'), fileSize),
            if (modDate.isNotEmpty) _InfoField(context.tr('修改日期'), modDate),
            _InfoField(context.tr('所属媒体库'), libName),
            _InfoField(context.tr('路径'), item.path),
          ],
        ),
        _CinemaInfoCard(
          title: context.tr('视频信息'),
          fields: [
            if (ext.isNotEmpty)
              _InfoField(context.tr('视频'), ext, icon: Icons.videocam_outlined),
            if (item.subtitle != null)
              _InfoField(
                context.tr('字幕'),
                item.subtitle!.split('/').last,
                icon: Icons.subtitles_outlined,
              ),
            if (fileName.isNotEmpty && item.subtitle == null && ext.isEmpty)
              _InfoField(context.tr('文件名'), fileName),
          ],
        ),
      ],
    );
  }
}

class _Poster extends StatefulWidget {
  const _Poster({super.key, required this.path});
  final String path;
  @override
  State<_Poster> createState() => _PosterState();
}

class _PosterState extends State<_Poster> {
  late final bytes =
      context.read<CinemaCubit>().scanner.read(widget.path, 8388608);
  @override
  Widget build(BuildContext context) => FutureBuilder<Uint8List>(
      future: bytes,
      builder: (_, snap) => snap.hasData
          ? Image.memory(snap.requireData,
              fit: BoxFit.cover,
              cacheWidth: 560,
              errorBuilder: (_, __, ___) => const SizedBox())
          : const SizedBox());
}
