import 'dart:async';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import '../../app/l10n.dart';
import '../../core/cinema/config.dart';
import '../../core/cinema/cubit.dart';
import '../../core/cinema/scan.dart';
import '../../core/music/music_cubit.dart';
import '../../shared/widgets/glass.dart';
import 'player.dart';
part 'manage.dart';

void openCinema(BuildContext context, {bool manage = false}) {
  final cubit = context.read<CinemaCubit>()..refresh();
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

String _label(CinemaItem e) => e.episode == null
    ? e.year?.toString() ?? e.path.split('.').last.toUpperCase()
    : 'S${(e.season ?? 1).toString().padLeft(2, "0")} · E${e.episode.toString().padLeft(2, "0")}';

class _CinemaPageState extends State<CinemaPage> with WidgetsBindingObserver {
  late final c = context.read<CinemaCubit>();
  late bool manage = widget.manage;
  String? library, detail;
  String query = '', filter = '全部';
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
    widget.pauseMusic?.call();
    bool advance = false;
    await Navigator.push(
        context,
        MaterialPageRoute<void>(
            builder: (_) => CinemaPlayer(
                title: '${item.title}  ${_label(item)}',
                url: c.url(item),
                startMs:
                    restart || c.fraction(item) >= .99 ? 0 : c.position(item),
                onProgress: (p, d) => c.progress(item, p, d),
                revalidate: () => c.authorized(item),
                subtitle: item.subtitle == null
                    ? null
                    : c.scanner.read(item.subtitle!, 2097152),
                nextTitle:
                    next == null ? null : '${next.title} · ${_label(next)}',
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

  bool get root => detail == null && !searching && manage == widget.manage;
  void back() => setState(() {
        if (detail != null) {
          detail = null;
        } else if (searching) {
          searching = false;
          query = '';
        } else {
          manage = widget.manage;
        }
      });
  @override
  Widget build(BuildContext context) {
    context.watch<CinemaCubit>();
    final selected = c.items.where((e) => e.path == detail).firstOrNull;
    final title = manage
        ? '影视库管理'
        : selected == null
            ? '影视'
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
                  if (!manage && selected == null) ...[
                    IconButton(
                        tooltip: context.tr('搜索'),
                        icon: const Icon(Icons.search),
                        onPressed: () => setState(() {
                              searching = !searching;
                              query = '';
                            })),
                    IconButton(
                        tooltip: context.tr('影视库管理'),
                        icon: const Icon(Icons.tune_rounded),
                        onPressed: () => setState(() {
                              manage = true;
                              searching = false;
                              query = '';
                            })),
                  ],
                  IconButton(
                      tooltip: context.tr(c.busy ? '停止扫描' : '刷新'),
                      icon: Icon(
                          c.busy ? Icons.stop_circle_outlined : Icons.refresh),
                      onPressed: c.saving
                          ? null
                          : () => c.busy ? c.cancel() : c.refresh())
                ]),
            body: SafeArea(
                child: Column(children: [
              if (opening || c.busy)
                const LinearProgressIndicator(minHeight: 2),
              if (c.busy || c.errors > 0 || c.notice != null || manage)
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
                          : _browse())
            ]))));
  }

  Widget _browse() {
    final libs = {for (final s in c.sources) s.library: s.name};
    if (library != null && !libs.containsKey(library) && !c.busy) {
      library = null;
    }
    final rows = c.items
        .where((e) =>
            (library == null || library == e.library) &&
            (query.isEmpty ||
                e.title.toLowerCase().contains(query) ||
                e.path.split('/').last.toLowerCase().contains(query)) &&
            switch (filter) {
              '收藏' => c.marked(e, 'star'),
              '待看' => c.marked(e, 'later'),
              '观看历史' => c.watched(e) > 0,
              '继续观看' => c.position(e) > 0 && c.fraction(e) < .99,
              _ => true
            })
        .toList();
    final recent = filter == '观看历史' || filter == '继续观看';
    rows.sort((a, b) => recent
        ? c.watched(b).compareTo(c.watched(a))
        : b.modified.compareTo(a.modified));
    final resume = rows
        .where((e) => c.position(e) > 0 && c.fraction(e) < .99)
        .fold<CinemaItem?>(
            null, (a, b) => a == null || c.watched(b) > c.watched(a) ? b : a);
    final first = resume ?? rows.firstOrNull;
    final grouped = <(String, String)>{};
    final cards = rows
        .where((e) =>
            recent || e.episode == null || grouped.add((e.library, e.title)))
        .toList();
    void show(CinemaItem e) => setState(() => detail = e.path);
    return CustomScrollView(key: const PageStorageKey('cinema'), slivers: [
      SliverToBoxAdapter(
          child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (searching)
                      TextField(
                          autofocus: true,
                          decoration: InputDecoration(
                              prefixIcon: const Icon(Icons.search),
                              hintText: context.tr('搜索已扫描的影片')),
                          onChanged: (v) =>
                              setState(() => query = v.trim().toLowerCase()))
                    else if (first != null)
                      _banner(first, () => show(first)),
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
                                      onSelected: (_) =>
                                          setState(() => library = entry.key)))
                          ])),
                    Row(children: [
                      Expanded(
                          child: Text(
                              context.tr(filter == '全部' ? '最近更新' : filter),
                              style: Theme.of(context).textTheme.titleLarge)),
                      PopupMenuButton<String>(
                          icon: const Icon(Icons.filter_list),
                          initialValue: filter,
                          onSelected: (v) => setState(() => filter = v),
                          itemBuilder: (_) => [
                                for (final f in [
                                  '全部',
                                  '继续观看',
                                  '收藏',
                                  '待看',
                                  '观看历史'
                                ])
                                  PopupMenuItem(
                                      value: f, child: Text(context.tr(f)))
                              ])
                    ])
                  ]))),
      if (cards.isEmpty)
        SliverFillRemaining(
            hasScrollBody: false,
            child: Center(
                child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Column(mainAxisSize: MainAxisSize.min, children: [
                      const Icon(Icons.movie_filter_outlined, size: 48),
                      const SizedBox(height: 14),
                      Text(
                          context.tr(c.busy
                              ? '正在扫描媒体库'
                              : libs.isEmpty
                                  ? '暂无可访问的媒体库'
                                  : '暂无匹配影片'),
                          style: Theme.of(context).textTheme.titleMedium),
                      if (!c.busy && libs.isEmpty)
                        TextButton(
                            onPressed: () => setState(() => manage = true),
                            child: Text(context.tr('影视库管理')))
                    ]))))
      else
        SliverPadding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
            sliver: SliverGrid.builder(
                gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                    maxCrossAxisExtent: 170,
                    childAspectRatio: 2 / 3,
                    crossAxisSpacing: 10,
                    mainAxisSpacing: 14),
                itemCount: cards.length,
                itemBuilder: (_, i) {
                  final e = cards[i];
                  return GestureDetector(
                      onTap: () => show(e),
                      child: _cover(
                          e,
                          Padding(
                              padding: const EdgeInsets.all(10),
                              child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  mainAxisAlignment: MainAxisAlignment.end,
                                  children: [
                                    Text(e.title,
                                        maxLines: 3,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(
                                            fontSize: 16,
                                            fontWeight: FontWeight.w700)),
                                    Text(_label(e),
                                        style: const TextStyle(
                                            fontSize: 11,
                                            color: Colors.white70)),
                                    if (c.position(e) > 0)
                                      LinearProgressIndicator(
                                          value: c.fraction(e),
                                          color: const Color(0xffffb17e),
                                          minHeight: 2)
                                  ]))));
                }))
    ]);
  }

  Widget _banner(CinemaItem e, VoidCallback? tap) => GestureDetector(
      onTap: tap,
      child: SizedBox(
          height: 225,
          child: _cover(
              e,
              Padding(
                  padding: const EdgeInsets.all(18),
                  child: Column(
                      mainAxisAlignment: MainAxisAlignment.end,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(e.title,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                                fontWeight: FontWeight.w800,
                                fontSize: 29,
                                height: 1.08,
                                letterSpacing: -.7)),
                        const SizedBox(height: 6),
                        Text(
                            '${_label(e)}${c.position(e) > 0 ? "   ·   ${(100 * c.fraction(e)).round()}%" : ""}'),
                        const SizedBox(height: 12),
                        FilledButton.icon(
                            style: FilledButton.styleFrom(
                                backgroundColor: Colors.white,
                                foregroundColor: Colors.black),
                            onPressed: () => play(e),
                            icon: const Icon(Icons.play_arrow_rounded),
                            label: Text(context.tr(
                                c.position(e) > 0 && c.fraction(e) < .99
                                    ? '继续观看'
                                    : '播放')))
                      ])))));
  Widget _cover(CinemaItem e, Widget child) => ClipRRect(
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
        if (e.poster != null) _Poster(key: ValueKey(e.poster), path: e.poster!),
        const DecoratedBox(
            decoration: BoxDecoration(
                gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [Colors.transparent, Color(0xdd080d15)]))),
        DefaultTextStyle(
            style: const TextStyle(color: Colors.white), child: child)
      ]));
  Widget _details(CinemaItem item) {
    final list = episodes(c.items, item);
    return ListView.builder(
        padding: const EdgeInsets.all(16),
        itemCount: 1 + (item.episode == null ? 0 : list.length),
        itemBuilder: (_, i) {
          if (i > 0) {
            final e = list[i - 1];
            return ListTile(
                selected: e.path == item.path,
                title: Text(_label(e)),
                subtitle: Text(e.path.split('/').last),
                trailing: const Icon(Icons.play_circle_outline),
                onTap: () {
                  setState(() => detail = e.path);
                  play(e);
                });
          }
          return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _banner(item, null),
                Wrap(children: [
                  TextButton(
                      onPressed: () => play(item, restart: true),
                      child: Text(context.tr('从头播放'))),
                  for (final (key, label, icon) in [
                    ('star', '收藏', Icons.favorite),
                    ('later', '待看', Icons.bookmark)
                  ])
                    TextButton.icon(
                        onPressed: () => c.mark(item, key),
                        icon: Icon(icon,
                            color: c.marked(item, key)
                                ? Colors.deepOrange
                                : Colors.grey),
                        label: Text(context.tr(label)))
                ]),
                if (item.description != null) Text(item.description!),
                Padding(
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    child: Text(item.path,
                        style: Theme.of(context).textTheme.bodySmall)),
                if (item.episode != null)
                  Text(context.tr('选集'),
                      style: Theme.of(context).textTheme.titleLarge)
              ]);
        });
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
