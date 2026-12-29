import 'dart:ui' show ImageFilter;
import 'dart:typed_data';
import 'package:flutter/cupertino.dart' show CupertinoIcons;
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import '../../../app/l10n.dart';
import '../../../core/auth/bloc/auth_bloc.dart';
import '../../../core/music/audio_station.dart';
import '../../../core/music/music_cubit.dart';
import '../../../shared/widgets/glass.dart';
import '../../../shared/widgets/nas_problem.dart';

import 'player.dart';
export 'player.dart';
part 'music_space.dart';

void openMusic(BuildContext context) {
  final music = context.read<MusicCubit>();
  final auth = context.read<AuthBloc>();
  Navigator.push(
      context,
      MaterialPageRoute(
          builder: (_) => BlocProvider.value(
              value: music,
              child: BlocProvider(
                  create: (_) => LibraryCubit(music.station, () {
                        if (!auth.isClosed) {
                          auth.add(const AuthRefreshSession());
                        }
                      })
                        ..load(),
                  child: const MusicPage()))));
}

String _clock(int seconds) {
  final m = (seconds ~/ 60) % 60;
  final s = (seconds % 60).toString().padLeft(2, '0');
  return seconds >= 3600
      ? '${seconds ~/ 3600}:${m.toString().padLeft(2, '0')}:$s'
      : '$m:$s';
}

String _title(BuildContext context, Song song) =>
    song.title.isEmpty ? context.tr('未命名曲目') : song.title;
String _subtitle(BuildContext context, Song song) => [
      song.artist.isEmpty ? context.tr('未知艺术家') : song.artist,
      if (song.album.isNotEmpty) song.album
    ].join(' · ');

class MusicPage extends StatefulWidget {
  const MusicPage({super.key});
  @override
  State<MusicPage> createState() => _MusicPageState();
}

class _MusicPageState extends State<MusicPage> {
  int tab = 0;
  void select(int index) {
    FocusScope.of(context).unfocus();
    if (index == 1 && tab == 1 && browsing) {
      leaveBrowser();
      return;
    }
    setState(() => tab = index);
  }

  final searchFocus = FocusNode();
  final query = TextEditingController();
  @override
  void dispose() {
    searchFocus.dispose();
    query.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final dock = MediaQuery.viewInsetsOf(context).bottom > 0
        ? null
        : _MusicDock(tab, select);
    if (tab != 1 || !browsing) {
      return _MusicSpace(
          tab: tab,
          dock: dock,
          browse: (name) {
            setState(() {
              tab = 1;
              browsing = true;
              section = name == '搜索' ? '歌曲' : name;
              if (name == '搜索') searchFocus.requestFocus();
              query.clear();
            });
          });
    }
    return PopScope(
        canPop: false,
        onPopInvokedWithResult: (done, _) {
          if (!done) leaveBrowser();
        },
        child: _browser(context, dock));
  }

  bool browsing = false;
  void leaveBrowser() {
    FocusScope.of(context).unfocus();
    setState(() => browsing = false);
  }

  Widget _browser(BuildContext context, Widget? dock) {
    final library = context.watch<LibraryCubit>();
    final state = library.state;
    final searching = query.text.trim().isNotEmpty;
    final songs = searching
        ? state.items.where((song) => song.matches(query.text)).toList()
        : state.items;
    final grouped = _groups(songs, byArtist: section == '艺人');

    final error = state.error;
    return GlassScaffold(
        appBar: GlassBar(
            leading: BackButton(onPressed: leaveBrowser),
            title: Text(context.tr('音乐库')),
            actions: [
              IconButton(
                  tooltip: context.tr('刷新'),
                  onPressed: state.loading ? null : () => library.load(),
                  icon: const Icon(CupertinoIcons.arrow_clockwise))
            ]),
        bottomNavigationBar: dock,
        body: SafeArea(
            top: false,
            child: RefreshIndicator.adaptive(
                onRefresh: () => library.load(),
                child: CustomScrollView(
                    key: const PageStorageKey('music-library'),
                    physics: const AlwaysScrollableScrollPhysics(),
                    keyboardDismissBehavior:
                        ScrollViewKeyboardDismissBehavior.onDrag,
                    slivers: [
                      SliverPadding(
                          padding: GlassLayout.page,
                          sliver: SliverMainAxisGroup(slivers: [
                            SliverList.list(children: [
                              TextField(
                                  focusNode: searchFocus,
                                  controller: query,
                                  onChanged: (_) => setState(() {}),
                                  textInputAction: TextInputAction.search,
                                  decoration: InputDecoration(
                                      labelText: context.tr('筛选已载入的歌曲、艺术家或专辑'),
                                      prefixIcon: const Icon(
                                          CupertinoIcons.search,
                                          size: 20),
                                      suffixIcon: query.text.isEmpty
                                          ? null
                                          : IconButton(
                                              tooltip: context.tr('清空'),
                                              onPressed: () =>
                                                  setState(query.clear),
                                              icon: const Icon(CupertinoIcons
                                                  .xmark_circle_fill)))),
                              if (!searching) ...[
                                if (songs.isNotEmpty) ...[
                                  const SizedBox(height: 16),
                                  _Albums(section == '艺人'
                                      ? _groups(songs, byArtist: false)
                                      : grouped),
                                ],
                              ],
                              Wrap(spacing: 8, children: [
                                for (final name in ['歌曲', '专辑', '艺人'])
                                  ChoiceChip(
                                      label: Text(context.tr(name)),
                                      selected: section == name,
                                      showCheckmark: false,
                                      onSelected: (_) =>
                                          setState(() => section = name)),
                              ]),
                              _heading(
                                  context,
                                  searching ? '匹配的$section' : '已载入的$section',
                                  _playAll(context, songs),
                                  count: section == '歌曲'
                                      ? songs.length
                                      : grouped.length),
                            ]),
                            if (section == '歌曲')
                              _tracks(songs)
                            else
                              SliverList.builder(
                                  itemCount: grouped.length,
                                  itemBuilder: (_, i) {
                                    final group = grouped[i];
                                    final title = section == '艺人'
                                        ? _artist(context, group.first)
                                        : _album(context, group.first);
                                    return ListTile(
                                        contentPadding: EdgeInsets.zero,
                                        leading: _Cover(group.first, 48),
                                        title: _line(title),
                                        subtitle: section == '艺人'
                                            ? null
                                            : _line(
                                                _artist(context, group.first)),
                                        trailing: Text('${group.length}'),
                                        onTap: () => _open(context,
                                            _Collection(title, songs: group)));
                                  }),
                            SliverList.list(children: [
                              if (state.loading)
                                const Padding(
                                    padding: EdgeInsets.all(32),
                                    child: Center(
                                        child: CircularProgressIndicator
                                            .adaptive()))
                              else if (error != null)
                                NasProblem(message: error, retry: library.retry)
                              else ...[
                                if (songs.isEmpty)
                                  GlassPanel(
                                      padding: GlassLayout.inset,
                                      child: Text(
                                          context.tr(state.items.isEmpty
                                              ? '曲库为空，请检查音乐索引与访问权限'
                                              : '已载入的歌曲中没有匹配项'),
                                          textAlign: TextAlign.center)),
                                if (state.more)
                                  TextButton.icon(
                                      onPressed: () => library.load(more: true),
                                      icon: const Icon(
                                          CupertinoIcons.arrow_down_circle),
                                      label: Text(context.tr('加载更多'))),
                              ]
                            ])
                          ]))
                    ]))));
  }

  String section = '歌曲';
}

List<List<Song>> _groups(List<Song> songs, {required bool byArtist}) {
  final groups = <(String, String), List<Song>>{};
  for (final song in songs) {
    final key = (song.artist, byArtist ? '' : song.album);
    (groups[key] ??= []).add(song);
  }
  return groups.values.toList();
}

String _album(BuildContext context, Song song) =>
    song.album.isEmpty ? context.tr('未知专辑') : song.album;
String _artist(BuildContext context, Song song) =>
    song.artist.isEmpty ? context.tr('未知艺术家') : song.artist;
Widget _line(String value, [TextStyle? style]) =>
    Text(value, maxLines: 1, overflow: TextOverflow.ellipsis, style: style);
Widget? _mini(BuildContext context) =>
    MediaQuery.viewInsetsOf(context).bottom > 0 ? null : const MiniPlayer();

void _open(BuildContext context, Widget child) {
  FocusScope.of(context).unfocus();
  final music = context.read<MusicCubit>();
  Navigator.push(
      context,
      MaterialPageRoute(
          builder: (_) => BlocProvider.value(value: music, child: child)));
}

void _start(BuildContext context, List<Song> songs, int index) {
  FocusScope.of(context).unfocus();
  context.read<MusicCubit>().play(List.of(songs), index);
  nowPlaying(context);
}

Widget _heading(BuildContext context, String title, Widget action,
        {int? count}) =>
    Row(children: [
      Expanded(
          child: Text([context.tr(title), if (count != null) count].join(' · '),
              style: Theme.of(context).textTheme.titleMedium)),
      action
    ]);
Widget _playAll(BuildContext context, List<Song> songs) => TextButton.icon(
    onPressed: songs.isEmpty ? null : () => _start(context, songs, 0),
    icon: const Icon(CupertinoIcons.play_circle_fill),
    label: Text(context.tr('播放全部')));

class _Albums extends StatelessWidget {
  const _Albums(this.groups);
  final List<List<Song>> groups;
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context).textTheme;
    return SizedBox(
        height: 128 + MediaQuery.textScalerOf(context).scale(48),
        child: ListView.separated(
            scrollDirection: Axis.horizontal,
            itemCount: groups.length,
            separatorBuilder: (_, __) => const SizedBox(width: 14),
            itemBuilder: (context, i) {
              final song = groups[i].first;
              final name = _album(context, song);
              return SizedBox(
                  width: 120,
                  child: InkWell(
                      onTap: () =>
                          _open(context, _Collection(name, songs: groups[i])),
                      child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            _Cover(song, 120),
                            const SizedBox(height: 6),
                            _line(name, theme.titleSmall),
                            _line(_artist(context, song), theme.bodySmall)
                          ])));
            }));
  }
}

class _Cover extends StatefulWidget {
  _Cover(this.song, this.size) : super(key: ValueKey(song.id));
  final Song song;
  final double size;
  @override
  State<_Cover> createState() => _CoverState();
}

class _CoverState extends State<_Cover> {
  late final cover = context.read<MusicCubit>().station.cover(widget.song.id);
  @override
  Widget build(BuildContext context) => FutureBuilder<Uint8List?>(
      future: cover,
      builder: (_, snapshot) =>
          PlayerArt(widget.song, widget.size, bytes: snapshot.data));
}

class _Collection extends StatelessWidget {
  const _Collection(this.name,
      {this.songs, this.playlist = false, this.recent = false});
  final String name;
  final List<Song>? songs;
  final bool playlist, recent;
  @override
  Widget build(BuildContext context) {
    context.select<MusicCubit, int>((m) => m.shelf.revision);
    final shelf = context.read<MusicCubit>().shelf;
    final tracks = songs ??
        (playlist
            ? shelf.playlists[name] ?? <Song>[]
            : recent
                ? shelf.recent
                : shelf.favorites);
    return GlassScaffold(
        appBar: GlassBar(
            title: _line(playlist || songs != null ? name : context.tr(name)),
            actions: [
              if (playlist)
                IconButton(
                    tooltip: context.tr('删除歌单'),
                    icon: const Icon(CupertinoIcons.trash),
                    onPressed: () async {
                      final yes = await showDialog<bool>(
                          context: context,
                          builder: (dialog) => AlertDialog(
                                  title: Text(context.tr('删除歌单')),
                                  content: Text(name),
                                  actions: [
                                    TextButton(
                                        onPressed: () => Navigator.pop(dialog),
                                        child: Text(context.tr('取消'))),
                                    TextButton(
                                        onPressed: () =>
                                            Navigator.pop(dialog, true),
                                        child: Text(context.tr('删除')))
                                  ]));
                      if (yes == true && context.mounted) {
                        shelf.delete(name);
                        Navigator.pop(context);
                      }
                    })
            ]),
        bottomNavigationBar: _mini(context),
        body: SafeArea(
            top: false,
            child: CustomScrollView(key: PageStorageKey(name), slivers: [
              SliverToBoxAdapter(
                  child: tracks.isEmpty
                      ? Center(child: Text(context.tr('暂无歌曲')))
                      : _playAll(context, tracks)),
              SliverPadding(
                  padding: GlassLayout.page,
                  sliver: _tracks(tracks,
                      playlist: playlist ? name : null, recent: recent)),
            ])));
  }
}

Widget _tracks(List<Song> tracks, {String? playlist, bool recent = false}) =>
    SliverList.builder(
        itemCount: tracks.length,
        itemBuilder: (_, index) =>
            _Track(tracks, index, playlist: playlist, recent: recent));

class _Track extends StatelessWidget {
  const _Track(this.songs, this.index, {this.playlist, this.recent = false});
  final List<Song> songs;
  final int index;
  final String? playlist;
  final bool recent;
  @override
  Widget build(BuildContext context) {
    final song = songs[index];
    final active =
        context.select<MusicCubit, bool>((m) => m.state.song?.id == song.id);
    final theme = Theme.of(context);
    void menu() => _menu(context, song, playlist: playlist, recent: recent);
    return InkWell(
        onTap: () => _start(context, songs, index),
        onLongPress: menu,
        child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: Row(children: [
              _Cover(song, 48),
              const SizedBox(width: 12),
              Expanded(
                  child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                    _line(
                        _title(context, song),
                        theme.textTheme.titleSmall?.copyWith(
                            color: active ? theme.colorScheme.primary : null)),
                    _line(_subtitle(context, song), theme.textTheme.bodySmall)
                  ])),
              if (active)
                Icon(CupertinoIcons.waveform, color: theme.colorScheme.primary)
              else if (song.seconds > 0)
                Text(_clock(song.seconds), style: theme.textTheme.bodySmall),
              IconButton(
                  tooltip: context.tr('更多操作'),
                  onPressed: menu,
                  icon: const Icon(CupertinoIcons.ellipsis))
            ])));
  }
}

Future<void> _menu(BuildContext context, Song song,
    {String? playlist, required bool recent}) async {
  final music = context.read<MusicCubit>();
  final shelf = music.shelf;
  final liked = shelf.liked(song);
  final actions = <String, (IconData, VoidCallback)>{
    '下一首播放': (
      CupertinoIcons.forward_end,
      () => music.enqueue(song, next: true)
    ),
    '加入队尾': (CupertinoIcons.text_append, () => music.enqueue(song)),
    liked ? '取消收藏' : '收藏': (
      liked ? CupertinoIcons.heart_slash : CupertinoIcons.heart,
      () => shelf.favorite(song)
    ),
    '加入本机歌单': (
      CupertinoIcons.music_note_list,
      () => _open(context, _Playlists(song: song))
    ),
    if (playlist != null)
      '从歌单移除': (
        CupertinoIcons.minus_circle,
        () => shelf.remove(playlist, song)
      ),
    if (recent)
      '从最近播放移除': (CupertinoIcons.minus_circle, () => shelf.forget(song)),
  };
  final action = await showModalBottomSheet<VoidCallback>(
      context: context,
      builder: (sheet) => SafeArea(
              child: ListView(shrinkWrap: true, children: [
            for (final entry in actions.entries)
              ListTile(
                  leading: Icon(entry.value.$1),
                  title: Text(context.tr(entry.key)),
                  onTap: () => Navigator.pop(sheet, entry.value.$2))
          ])));
  if (context.mounted) action?.call();
}

class _Playlists extends StatelessWidget {
  const _Playlists({this.song});
  final Song? song;
  @override
  Widget build(BuildContext context) {
    context.select<MusicCubit, int>((m) => m.shelf.revision);
    final shelf = context.read<MusicCubit>().shelf;
    final playlists = shelf.playlists;
    final track = song;
    void choose(String name) {
      if (track != null) {
        shelf.add(name, track);
        Navigator.pop(context);
      } else {
        _open(context, _Collection(name, playlist: true));
      }
    }

    Future<void> create() async {
      String draft = '';
      final name = await showDialog<String>(
          context: context,
          builder: (dialog) => StatefulBuilder(
              builder: (_, update) => AlertDialog(
                      title: Text(context.tr('新建歌单')),
                      content: TextField(
                          autofocus: true,
                          maxLength: 80,
                          decoration:
                              InputDecoration(labelText: context.tr('歌单名称')),
                          onChanged: (value) =>
                              update(() => draft = value.trim())),
                      actions: [
                        TextButton(
                            onPressed: () => Navigator.pop(dialog),
                            child: Text(context.tr('取消'))),
                        TextButton(
                            onPressed:
                                draft.isEmpty || playlists.containsKey(draft)
                                    ? null
                                    : () => Navigator.pop(dialog, draft),
                            child: Text(context.tr('创建')))
                      ])));
      if (name == null || !context.mounted) return;
      if (track == null) {
        shelf.create(name);
      } else {
        choose(name);
      }
    }

    return GlassScaffold(
        appBar: GlassBar(
            title: Text(context.tr(track == null ? '本机歌单' : '加入本机歌单'))),
        bottomNavigationBar: _mini(context),
        body: SafeArea(
            top: false,
            child: ListView(
                key: const PageStorageKey('music-playlists'),
                padding: GlassLayout.page,
                children: [
                  ListTile(
                      onTap: create,
                      leading: const Icon(CupertinoIcons.plus_circle),
                      title: Text(context.tr('新建歌单'))),
                  if (playlists.isEmpty)
                    Center(child: Text(context.tr('暂无歌单'))),
                  for (final entry in playlists.entries)
                    ListTile(
                        leading: const Icon(CupertinoIcons.music_note_list),
                        title: _line(entry.key),
                        trailing: track != null &&
                                entry.value.any((s) => s.id == track.id)
                            ? const Icon(CupertinoIcons.check_mark)
                            : Text('${entry.value.length}'),
                        onTap: () => choose(entry.key)),
                ])));
  }
}
