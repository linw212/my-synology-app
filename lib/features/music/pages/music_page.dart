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

void _nowPlaying(BuildContext context) {
  final music = context.read<MusicCubit>();
  Navigator.push(
      context,
      MaterialPageRoute(
          fullscreenDialog: true,
          builder: (_) =>
              BlocProvider.value(value: music, child: const _PlayerPage())));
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
  final query = TextEditingController();
  @override
  void dispose() {
    query.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final library = context.read<LibraryCubit>();
    final state = context.watch<LibraryCubit>().state;
    final selected =
        context.select<MusicCubit, String?>((c) => c.state.song?.id);
    final matches = query.text.trim().isEmpty
        ? state.items
        : state.items.where((s) => s.matches(query.text)).toList();
    final color = Theme.of(context).colorScheme;
    return GlassScaffold(
        appBar: GlassBar(title: const Text('Audio Station'), actions: [
          IconButton(
              tooltip: context.tr('刷新'),
              onPressed: state.loading ? null : () => library.load(),
              icon: const Icon(CupertinoIcons.arrow_clockwise))
        ]),
        bottomNavigationBar: MediaQuery.viewInsetsOf(context).bottom > 0
            ? null
            : const MiniPlayer(inLibrary: true),
        body: SafeArea(
            top: false,
            child: RefreshIndicator.adaptive(
                onRefresh: () => library.load(),
                child: ListView.builder(
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: GlassLayout.page,
                    keyboardDismissBehavior:
                        ScrollViewKeyboardDismissBehavior.onDrag,
                    itemCount: matches.length + 2,
                    itemBuilder: (context, i) {
                      if (i == 0) {
                        return Column(children: [
                          TextField(
                              controller: query,
                              onChanged: (_) => setState(() {}),
                              textInputAction: TextInputAction.search,
                              decoration: InputDecoration(
                                  hintText: context.tr('筛选已载入的歌曲、艺术家或专辑'),
                                  prefixIcon: const Icon(CupertinoIcons.search,
                                      size: 20),
                                  suffixIcon: query.text.isEmpty
                                      ? null
                                      : IconButton(
                                          tooltip: context.tr('清空'),
                                          onPressed: () =>
                                              setState(query.clear),
                                          icon: const Icon(CupertinoIcons
                                              .xmark_circle_fill)))),
                          Padding(
                              padding: const EdgeInsets.symmetric(vertical: 12),
                              child: Row(children: [
                                Expanded(
                                    child: Text(
                                        context.english
                                            ? 'Songs · ${matches.length}'
                                            : '歌曲 · ${matches.length}',
                                        style: Theme.of(context)
                                            .textTheme
                                            .titleMedium)),
                                if (matches.isNotEmpty)
                                  TextButton.icon(
                                      onPressed: () => _start(matches, 0),
                                      icon: const Icon(
                                          CupertinoIcons.play_circle_fill,
                                          size: 20),
                                      label: Text(context.tr('播放全部')))
                              ]))
                        ]);
                      }
                      if (i <= matches.length) {
                        final song = matches[i - 1];
                        return GlassPanel(
                            margin: GlassLayout.row,
                            radius: 21,
                            onTap: () => _start(matches, i - 1),
                            padding: GlassLayout.rowPadding,
                            child: _Track(song, active: song.id == selected));
                      }
                      final error = state.error;
                      if (state.loading) {
                        return const Padding(
                            padding: EdgeInsets.all(32),
                            child: Center(
                                child: CircularProgressIndicator.adaptive()));
                      }
                      if (error != null) {
                        return NasProblem(message: error, retry: library.retry);
                      }
                      return Column(children: [
                        if (matches.isEmpty)
                          GlassPanel(
                              padding: GlassLayout.inset,
                              child: Column(children: [
                                Icon(CupertinoIcons.music_note_list,
                                    size: 38, color: color.primary),
                                const SizedBox(height: 12),
                                Text(
                                    context.tr(state.items.isEmpty
                                        ? '曲库为空，请检查音乐索引与访问权限'
                                        : '已载入的歌曲中没有匹配项'),
                                    textAlign: TextAlign.center)
                              ])),
                        if (state.more)
                          TextButton.icon(
                              onPressed: () => library.load(more: true),
                              icon:
                                  const Icon(CupertinoIcons.arrow_down_circle),
                              label: Text(context.tr('加载更多')))
                      ]);
                    }))));
  }

  void _start(List<Song> songs, int index) {
    FocusScope.of(context).unfocus();
    context.read<MusicCubit>().play(songs, index);
    _nowPlaying(context);
  }
}

class _Art extends StatelessWidget {
  final Song song;
  final double size;
  final Uint8List? bytes;
  const _Art(this.song, this.size, [this.bytes]);
  @override
  Widget build(BuildContext context) {
    const colors = [
      Color(0xff684de5),
      Color(0xff0987b8),
      Color(0xffdf4674),
      Color(0xff258383),
      Color(0xffc95821)
    ];
    final color = colors[
        (song.album.isEmpty ? song.title : song.album).hashCode %
            colors.length];
    final shape = BorderRadius.circular(size > 80 ? 26 : 12);
    Widget fallback() => DecoratedBox(
        decoration: BoxDecoration(
            gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [
              Color.lerp(color, Colors.white, .36)!,
              color,
              Color.lerp(color, const Color(0xff162049), .58)!
            ])),
        child: Icon(CupertinoIcons.music_note_2,
            color: Colors.white, size: size * .49));
    return Container(
        width: size,
        height: size,
        decoration: BoxDecoration(borderRadius: shape, boxShadow: [
          BoxShadow(
              color: color.withValues(alpha: .24),
              blurRadius: size * .11,
              offset: Offset(0, size * .04))
        ]),
        child: ClipRRect(
            borderRadius: shape,
            child: bytes == null
                ? fallback()
                : Image.memory(bytes!,
                    fit: BoxFit.cover,
                    cacheWidth: (size * MediaQuery.devicePixelRatioOf(context))
                        .ceil()
                        .clamp(32, 1200),
                    errorBuilder: (_, __, ___) => fallback())));
  }
}

class _Track extends StatelessWidget {
  final Song song;
  final bool active;
  const _Track(this.song, {required this.active});
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Row(children: [
      _Art(song, 44),
      const SizedBox(width: 13),
      Expanded(
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(_title(context, song),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.titleSmall
                ?.copyWith(color: active ? theme.colorScheme.primary : null)),
        const SizedBox(height: 4),
        Text(_subtitle(context, song),
            style: theme.textTheme.bodySmall,
            maxLines: 1,
            overflow: TextOverflow.ellipsis)
      ])),
      const SizedBox(width: 10),
      if (active)
        Icon(CupertinoIcons.waveform, color: theme.colorScheme.primary)
      else if (song.seconds > 0)
        Text(_clock(song.seconds), style: theme.textTheme.bodySmall)
      else
        const Icon(CupertinoIcons.play_fill, size: 15)
    ]);
  }
}

class MiniPlayer extends StatelessWidget {
  final bool inLibrary;
  const MiniPlayer({super.key, this.inLibrary = false});
  @override
  Widget build(BuildContext context) {
    final player = context.read<MusicCubit>();
    final (song, art, loading, playing, error) = context
        .select<MusicCubit, (Song?, Uint8List?, bool, bool, String?)>((c) {
      final s = c.state;
      return (s.song, s.art, s.loading, s.playing, s.error);
    });
    if (song == null) return const SizedBox.shrink();
    return SafeArea(
        top: false,
        bottom: inLibrary,
        minimum: EdgeInsets.fromLTRB(14, 6, 14, inLibrary ? 10 : 2),
        child: GlassPanel(
            radius: 30,
            blur: true,
            onTap: () => _nowPlaying(context),
            padding: const EdgeInsets.fromLTRB(12, 8, 6, 8),
            child: Row(children: [
              _Art(song, 40, art),
              const SizedBox(width: 10),
              Expanded(
                  child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                    Text(_title(context, song),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.titleSmall),
                    Text(
                        error != null
                            ? context.tr('播放失败，点此重试')
                            : _subtitle(context, song),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.bodySmall)
                  ])),
              if (loading)
                const Padding(
                    padding: EdgeInsets.all(12),
                    child: SizedBox.square(
                        dimension: 20,
                        child: CircularProgressIndicator(strokeWidth: 2)))
              else
                IconButton(
                    tooltip: context.tr(error != null
                        ? '重试'
                        : playing
                            ? '暂停'
                            : '播放'),
                    onPressed: player.toggle,
                    icon: Icon(error != null
                        ? CupertinoIcons.arrow_clockwise
                        : playing
                            ? CupertinoIcons.pause_fill
                            : CupertinoIcons.play_fill)),
              IconButton(
                  tooltip: context.tr('下一首'),
                  onPressed: () => player.skip(1),
                  icon: const Icon(CupertinoIcons.forward_end_fill)),
              IconButton(
                  tooltip: context.tr('停止播放'),
                  onPressed: player.stop,
                  icon: const Icon(CupertinoIcons.xmark, size: 18))
            ])));
  }
}

class _PlayerPage extends StatefulWidget {
  const _PlayerPage();
  @override
  State<_PlayerPage> createState() => _PlayerPageState();
}

class _PlayerPageState extends State<_PlayerPage> {
  double? seeking;
  @override
  Widget build(BuildContext context) {
    final cubit = context.read<MusicCubit>();
    final state = context.watch<MusicCubit>().state;
    final song = state.song;
    if (song == null) return const SizedBox.shrink();
    final theme = Theme.of(context);
    final total = state.duration.isNegative ? 0 : state.duration.inMilliseconds;
    final position = seeking ?? state.position.inMilliseconds.toDouble();
    final canSeek = total > 0 && state.error == null;
    final (modeIcon, modeLabel) = switch (state.mode) {
      PlayMode.order => (CupertinoIcons.list_bullet, '顺序播放'),
      PlayMode.one => (CupertinoIcons.repeat_1, '单曲循环'),
      PlayMode.all => (CupertinoIcons.repeat, '列表循环'),
      PlayMode.shuffle => (CupertinoIcons.shuffle, '随机播放')
    };
    return GlassScaffold(
        vivid: true,
        appBar: GlassBar(
            title: Text(context.tr('正在播放')),
            leading: IconButton(
                tooltip: context.tr('收起'),
                onPressed: () => Navigator.pop(context),
                icon: const Icon(CupertinoIcons.chevron_down)),
            actions: [
              IconButton(
                  tooltip: context.tr('播放队列'),
                  onPressed: () => _queue(cubit),
                  icon: const Icon(CupertinoIcons.music_note_list))
            ]),
        body: SafeArea(
            top: false,
            child: LayoutBuilder(builder: (context, box) {
              final size = (box.maxWidth * .68)
                  .clamp(100.0, (box.maxHeight * .42).clamp(110.0, 360.0));
              return SingleChildScrollView(
                  padding: GlassLayout.page,
                  child: Center(
                      child: ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 460),
                          child: Column(children: [
                            const SizedBox(height: 12),
                            AnimatedScale(
                                scale: state.playing ? 1 : .94,
                                duration: glassMotion(context),
                                child: _Art(song, size, state.art)),
                            const SizedBox(height: 24),
                            GlassPanel(
                                blur: true,
                                padding: GlassLayout.inset,
                                child: Column(children: [
                                  Text(_title(context, song),
                                      textAlign: TextAlign.center,
                                      maxLines: 2,
                                      overflow: TextOverflow.ellipsis,
                                      style: theme.textTheme.titleLarge),
                                  const SizedBox(height: 6),
                                  Text(_subtitle(context, song),
                                      textAlign: TextAlign.center,
                                      maxLines: 2,
                                      overflow: TextOverflow.ellipsis,
                                      style: theme.textTheme.bodyMedium
                                          ?.copyWith(
                                              color: theme.colorScheme
                                                  .onSurfaceVariant)),
                                  if (state.error != null)
                                    Padding(
                                        padding: const EdgeInsets.only(top: 12),
                                        child: Text(context.tr(state.error!),
                                            textAlign: TextAlign.center,
                                            style: TextStyle(
                                                color:
                                                    theme.colorScheme.error))),
                                  Slider(
                                      value:
                                          position.clamp(0, total).toDouble(),
                                      max: total > 0 ? total.toDouble() : 1,
                                      onChanged: canSeek
                                          ? (v) => setState(() => seeking = v)
                                          : null,
                                      onChangeEnd: (v) {
                                        cubit.seek(
                                            Duration(milliseconds: v.round()));
                                        setState(() => seeking = null);
                                      }),
                                  Row(
                                      mainAxisAlignment:
                                          MainAxisAlignment.spaceBetween,
                                      children: [
                                        Text(_clock(position ~/ 1000),
                                            style: theme.textTheme.bodySmall),
                                        Text(
                                            total > 0
                                                ? _clock(total ~/ 1000)
                                                : song.seconds > 0
                                                    ? _clock(song.seconds)
                                                    : '–:––',
                                            style: theme.textTheme.bodySmall)
                                      ]),
                                  const SizedBox(height: 12),
                                  Row(
                                      mainAxisAlignment:
                                          MainAxisAlignment.spaceEvenly,
                                      children: [
                                        IconButton(
                                            iconSize: 26,
                                            tooltip: context.tr('上一首'),
                                            onPressed: () => cubit.skip(-1),
                                            icon: const Icon(CupertinoIcons
                                                .backward_end_fill)),
                                        if (state.loading)
                                          const SizedBox.square(
                                              dimension: 56,
                                              child: Center(
                                                  child:
                                                      CircularProgressIndicator
                                                          .adaptive()))
                                        else
                                          IconButton.filled(
                                              iconSize: 28,
                                              style: IconButton.styleFrom(
                                                  minimumSize:
                                                      const Size.square(60),
                                                  backgroundColor:
                                                      theme.colorScheme.primary,
                                                  foregroundColor: theme
                                                      .colorScheme.onPrimary),
                                              tooltip:
                                                  context.tr(state.error != null
                                                      ? '重试'
                                                      : state.playing
                                                          ? '暂停'
                                                          : '播放'),
                                              onPressed: cubit.toggle,
                                              icon: Icon(state.error != null
                                                  ? CupertinoIcons
                                                      .arrow_clockwise
                                                  : state.playing
                                                      ? CupertinoIcons
                                                          .pause_fill
                                                      : CupertinoIcons
                                                          .play_fill)),
                                        IconButton(
                                            iconSize: 26,
                                            tooltip: context.tr('下一首'),
                                            onPressed: () => cubit.skip(1),
                                            icon: const Icon(CupertinoIcons
                                                .forward_end_fill)),
                                      ]),
                                  const SizedBox(height: 10),
                                  Wrap(
                                      alignment: WrapAlignment.center,
                                      spacing: 10,
                                      crossAxisAlignment:
                                          WrapCrossAlignment.center,
                                      children: [
                                        TextButton.icon(
                                            onPressed: () => cubit.mode(PlayMode
                                                    .values[
                                                (state.mode.index + 1) %
                                                    PlayMode.values.length]),
                                            icon: Icon(modeIcon, size: 19),
                                            label: Text(context.tr(modeLabel))),
                                        TextButton(
                                            onPressed: () => _queue(cubit),
                                            child: Text(
                                                '${state.index + 1} / ${state.queue.length}')),
                                        if (state.buffering)
                                          const SizedBox.square(
                                              dimension: 16,
                                              child: CircularProgressIndicator(
                                                  strokeWidth: 2))
                                      ])
                                ]))
                          ]))));
            })));
  }

  void _queue(MusicCubit cubit) {
    showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        builder: (sheet) => SafeArea(
            child: FractionallySizedBox(
                heightFactor: .64,
                child: Column(children: [
                  Text(context.tr('播放队列'),
                      style: Theme.of(context).textTheme.titleMedium),
                  const SizedBox(height: 12),
                  Expanded(
                      child: BlocBuilder<MusicCubit, PlayerState>(
                          bloc: cubit,
                          buildWhen: (a, b) => a.index != b.index,
                          builder: (_, state) => ListView.builder(
                              itemCount: state.queue.length,
                              itemBuilder: (_, i) => InkWell(
                                  onTap: () {
                                    Navigator.pop(sheet);
                                    cubit.play(state.queue, i);
                                  },
                                  child: Padding(
                                      padding: GlassLayout.rowPadding,
                                      child: _Track(state.queue[i],
                                          active: i == state.index))))))
                ]))));
  }
}
