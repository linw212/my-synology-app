import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;
import 'package:flutter/cupertino.dart' show CupertinoIcons;
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import '../../../app/l10n.dart';
import '../../../core/music/audio_station.dart';
import '../../../core/music/music_cubit.dart';
import '../../../shared/widgets/glass.dart';
import 'lyrics.dart';

void nowPlaying(BuildContext context) {
  final music = context.read<MusicCubit>();
  Navigator.push(
      context,
      PageRouteBuilder<void>(
          transitionDuration: glassMotion(context, 390),
          reverseTransitionDuration: glassMotion(context, 300),
          pageBuilder: (_, __, ___) =>
              BlocProvider.value(value: music, child: const PlayerPage()),
          transitionsBuilder: (_, animation, __, child) => SlideTransition(
              position: Tween(begin: const Offset(0, 1), end: Offset.zero)
                  .animate(CurvedAnimation(
                      parent: animation, curve: Curves.easeOutCubic)),
              child: child)));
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

const _mist = Color(0xff59779a), _dusk = Color(0xff695982);

Color _ink(BuildContext context) =>
    isNight(context) ? const Color(0xfffafafc) : const Color(0xff151722);

_Palette _albumColors(Song song) {
  final label = song.album.isEmpty ? song.title : song.album;
  final hue = label.runes.fold<int>(0, (v, n) => (v * 31 + n) % 360).toDouble();
  return (
    HSLColor.fromAHSL(1, hue, .46, .55).toColor(),
    HSLColor.fromAHSL(1, (hue + 55) % 360, .52, .24).toColor()
  );
}

class PlayerArt extends StatelessWidget {
  final Song song;
  final double size;
  final Uint8List? bytes;
  const PlayerArt(this.song, this.size, {super.key, this.bytes});
  @override
  Widget build(BuildContext context) {
    final title = song.album.isEmpty ? _title(context, song) : song.album;
    final colors = _albumColors(song);
    final fallback = DecoratedBox(
        decoration: BoxDecoration(
            gradient: RadialGradient(
                center: const Alignment(-.72, -.82),
                radius: 1.4,
                colors: [
              Color.lerp(colors.$1, Colors.white, .32)!,
              colors.$1,
              colors.$2
            ])),
        child: Stack(alignment: Alignment.center, children: [
          for (final factor in [.65, .76, .87, 1.0, 1.13, 1.26, 1.39])
            Positioned(
                left: size * (.74 - factor / 2),
                top: size * (.68 - factor / 2),
                child: Container(
                    width: size * factor,
                    height: size * factor,
                    decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        border: Border.all(
                            width: math.max(.5, size * .002),
                            color: Colors.white.withValues(alpha: .21))))),
          Center(
              child: Text(title.characters.first,
                  textScaler: TextScaler.noScaling,
                  style: TextStyle(
                      color: Colors.white,
                      fontSize: size * .36,
                      fontWeight: FontWeight.w300)))
        ]));
    final radius = BorderRadius.circular(math.min(size * .2, 26));
    return Container(
        width: size,
        height: size,
        decoration: BoxDecoration(borderRadius: radius, boxShadow: [
          BoxShadow(
              color: Colors.black.withValues(alpha: .2),
              blurRadius: size * .1,
              offset: Offset(0, size * .05))
        ]),
        child: ClipRRect(
            borderRadius: radius,
            child: bytes == null
                ? fallback
                : Image.memory(bytes!,
                    fit: BoxFit.cover,
                    cacheWidth: (size * MediaQuery.devicePixelRatioOf(context))
                        .ceil()
                        .clamp(32, 1200),
                    errorBuilder: (_, __, ___) => fallback)));
  }
}

Widget _toggle(BuildContext context, MusicCubit music, {bool large = false}) {
  final state = music.state;
  final failed = state.error != null;
  if (state.loading) {
    return SizedBox.square(
        dimension: large ? 68 : 48,
        child: const Center(child: CircularProgressIndicator.adaptive()));
  }
  final color = _ink(context);
  return IconButton(
      tooltip: context.tr(failed
          ? '重试'
          : state.playing
              ? '暂停'
              : '播放'),
      style: large
          ? IconButton.styleFrom(
              backgroundColor: color,
              foregroundColor: isNight(context) ? Colors.black : Colors.white,
              minimumSize: const Size.square(68))
          : null,
      iconSize: large ? 30 : 22,
      onPressed: music.toggle,
      icon: Icon(failed
          ? CupertinoIcons.arrow_clockwise
          : state.playing
              ? CupertinoIcons.pause_fill
              : CupertinoIcons.play_fill));
}

class MiniPlayer extends StatelessWidget {
  const MiniPlayer({super.key});
  @override
  Widget build(BuildContext context) {
    final music = context.watch<MusicCubit>();
    final state = music.state;
    final song = state.song;
    if (song == null) return const SizedBox.shrink();
    return SafeArea(
        top: false,
        minimum: const EdgeInsets.fromLTRB(14, 6, 14, 10),
        child: GlassPanel(
            radius: 30,
            blur: true,
            onTap: () => nowPlaying(context),
            padding: const EdgeInsets.fromLTRB(10, 6, 8, 4),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              Row(children: [
                Hero(tag: music, child: PlayerArt(song, 44, bytes: state.art)),
                const SizedBox(width: 12),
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
                          state.error == null
                              ? _subtitle(context, song)
                              : context.tr('播放失败，点此重试'),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: Theme.of(context).textTheme.bodySmall)
                    ])),
                _toggle(context, music),
                IconButton(
                    tooltip: context.tr('下一首'),
                    onPressed: () => music.skip(1),
                    icon: const Icon(CupertinoIcons.forward_end_fill)),
                IconButton(
                    tooltip: context.tr('停止播放'),
                    onPressed: music.stop,
                    icon: const Icon(CupertinoIcons.xmark, size: 18))
              ]),
              Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 18),
                  child: LinearProgressIndicator(
                      minHeight: 2,
                      value: state.duration.inMilliseconds > 0
                          ? (state.position.inMilliseconds /
                                  state.duration.inMilliseconds)
                              .clamp(0, 1)
                          : 0))
            ])));
  }
}

typedef _Palette = (Color, Color);
final _cache = Expando<Map<String, Future<_Palette>>>();

Future<_Palette> _sample(Uint8List bytes) async {
  ui.Codec? codec;
  ui.Image? image;
  try {
    codec = await ui.instantiateImageCodec(bytes,
        targetWidth: 18, targetHeight: 18);
    image = (await codec.getNextFrame()).image;
    final data = (await image.toByteData())!.buffer.asUint8List();
    final counts = <int, int>{};
    for (int i = 0; i < data.length; i += 4) {
      if (data[i + 3] < 128) continue;
      final rgb = ((data[i] & 224) << 16) |
          ((data[i + 1] & 224) << 8) |
          (data[i + 2] & 224);
      counts[rgb] = (counts[rgb] ?? 0) + 1;
    }
    final ranked = counts.keys.toList()
      ..sort((a, b) => counts[b]!.compareTo(counts[a]!));
    final first = Color(0xff101010 | ranked.first);
    for (final rgb in ranked.skip(1)) {
      final c = Color(0xff101010 | rgb);
      if ((first.r - c.r).abs() +
              (first.g - c.g).abs() +
              (first.b - c.b).abs() >
          .65) {
        return (first, c);
      }
    }
    return (first, _dusk);
  } catch (_) {
    return (_mist, _dusk);
  } finally {
    image?.dispose();
    codec?.dispose();
  }
}

class _Glow extends StatefulWidget {
  final MusicCubit music;
  final bool moving;
  const _Glow(this.music, this.moving);
  @override
  State<_Glow> createState() => _GlowState();
}

class _GlowState extends State<_Glow> with SingleTickerProviderStateMixin {
  late final motion =
      AnimationController(vsync: this, duration: const Duration(seconds: 14));
  @override
  void dispose() {
    motion.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final state = widget.music.state;
    final art = state.art;
    final cache = _cache[widget.music] ??= {};
    final palette = art == null
        ? null
        : cache.putIfAbsent(state.song!.id, () => _sample(art));
    if (widget.moving != motion.isAnimating) {
      if (widget.moving) {
        motion.repeat(reverse: true);
      } else {
        motion.stop();
      }
    }
    final dark = isNight(context);
    return RepaintBoundary(
        child: FutureBuilder<_Palette>(
            future: palette,
            builder: (_, snapshot) {
              final colors = palette == null
                  ? _albumColors(state.song!)
                  : snapshot.data ?? (_mist, _dusk);
              return AnimatedSwitcher(
                  duration: glassMotion(context, 600),
                  child: AnimatedBuilder(
                      key: ValueKey(colors),
                      animation: motion,
                      builder: (_, child) {
                        Widget glow(
                            Color color, Alignment center, Widget? child) {
                          final light = color.computeLuminance();
                          final opacity =
                              dark ? .49 - light * .27 : .24 + light * .3;
                          return DecoratedBox(
                              decoration: BoxDecoration(
                                  gradient: RadialGradient(
                                      center: center,
                                      radius: 1.16,
                                      colors: [
                                    color.withValues(alpha: opacity),
                                    color.withValues(alpha: 0)
                                  ])),
                              child: child);
                        }

                        final t = Curves.easeInOut.transform(motion.value);
                        return SizedBox.expand(
                            child: glow(
                                colors.$1,
                                Alignment(t * 1.6 - .9, -.7),
                                glow(colors.$2, Alignment(.9 - t * 1.6, .52),
                                    null)));
                      }));
            }));
  }
}

class PlayerPage extends StatefulWidget {
  const PlayerPage({super.key});
  @override
  State<PlayerPage> createState() => _PlayerPageState();
}

class _PlayerPageState extends State<PlayerPage> {
  double? seeking;
  bool lyrics = false, expanded = false;
  @override
  Widget build(BuildContext context) {
    final music = context.watch<MusicCubit>();
    final state = music.state;
    final song = state.song;
    if (song == null) {
      // A sheet can cover this route when playback stops. Recheck on reveal.
      if (ModalRoute.isCurrentOf(context) == true) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted &&
              music.state.song == null &&
              ModalRoute.isCurrentOf(context) == true) {
            Navigator.maybePop(context);
          }
        });
      }
      return const SizedBox.shrink();
    }
    final ink = _ink(context);
    final moving = state.playing &&
        !MediaQuery.disableAnimationsOf(context) &&
        TickerMode.valuesOf(context).enabled &&
        (ModalRoute.isCurrentOf(context) ?? true);
    return BlocListener<MusicCubit, PlayerState>(
        listenWhen: (a, b) => a.song != b.song,
        listener: (_, __) {
          seeking = null;
          expanded = false;
        },
        child: Scaffold(
            backgroundColor: isNight(context)
                ? const Color(0xff11131b)
                : const Color(0xfff5f6fa),
            body: Stack(fit: StackFit.expand, children: [
              _Glow(music, moving),
              SafeArea(
                  child: DefaultTextStyle.merge(
                      style: TextStyle(color: ink),
                      child: IconTheme.merge(
                          data: IconThemeData(color: ink),
                          child: Column(children: [
                            GestureDetector(
                                behavior: HitTestBehavior.opaque,
                                onVerticalDragEnd: _down,
                                child: Row(children: [
                                  IconButton(
                                      tooltip: context.tr('收起'),
                                      onPressed: () =>
                                          Navigator.maybePop(context),
                                      icon: const Icon(
                                          CupertinoIcons.chevron_down)),
                                  const Expanded(
                                      child: Text('Audio Station',
                                          textAlign: TextAlign.center,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: TextStyle(
                                              fontWeight: FontWeight.w600,
                                              letterSpacing: .4))),
                                  PopupMenuButton<String>(
                                      tooltip: context.tr('更多'),
                                      icon: const Icon(CupertinoIcons.ellipsis),
                                      onSelected: (value) {
                                        if (value == 'timer') {
                                          musicTimer(context, music);
                                        } else {
                                          music.stop();
                                        }
                                      },
                                      itemBuilder: (_) => [
                                            PopupMenuItem(
                                                value: 'timer',
                                                child:
                                                    Text(context.tr('定时停止'))),
                                            PopupMenuItem(
                                                value: 'stop',
                                                child: Text(context.tr('停止播放')))
                                          ])
                                ])),
                            Expanded(child: LayoutBuilder(builder: (_, box) {
                              final wide = box.maxWidth > box.maxHeight &&
                                  box.maxWidth >= 490;
                              final width = math.min(
                                      wide ? box.maxWidth * .5 : box.maxWidth,
                                      520.0) -
                                  40;
                              final side = math
                                  .min(
                                      width - 12,
                                      wide
                                          ? box.maxHeight - 30
                                          : math.max(
                                              130.0, box.maxHeight - 322))
                                  .clamp(48.0, 450.0);
                              final raw = music.shelf.lyrics(song);
                              final art = lyrics
                                  ? SizedBox(
                                      width: width,
                                      height: math.max(144.0, side),
                                      child: LyricsView(song, raw,
                                          key: ValueKey((song.id, raw))))
                                  : GestureDetector(
                                      onVerticalDragEnd: _down,
                                      onHorizontalDragEnd: (e) {
                                        if (seeking == null &&
                                            e.velocity.pixelsPerSecond.dx
                                                    .abs() >
                                                140) {
                                          music.skip(
                                              e.velocity.pixelsPerSecond.dx < 0
                                                  ? 1
                                                  : -1);
                                        }
                                      },
                                      child: AnimatedScale(
                                          scale: state.playing ? 1 : .94,
                                          duration: glassMotion(context),
                                          child: Hero(
                                              tag: music,
                                              child: AnimatedSwitcher(
                                                  duration:
                                                      glassMotion(context, 600),
                                                  child: KeyedSubtree(
                                                      key: ValueKey(
                                                          (song.id, state.art)),
                                                      child: PlayerArt(
                                                          song, side,
                                                          bytes:
                                                              state.art))))));
                              final controls = SizedBox(
                                  width: width, child: _controls(music, song));
                              if (wide) {
                                return Row(children: [
                                  Expanded(child: Center(child: art)),
                                  Expanded(
                                      child: SingleChildScrollView(
                                          child: Center(child: controls)))
                                ]);
                              }
                              return SingleChildScrollView(
                                  child: Center(
                                      child: Column(children: [
                                const SizedBox(height: 14),
                                art,
                                const SizedBox(height: 24),
                                controls
                              ])));
                            }))
                          ]))))
            ])));
  }

  void _down(DragEndDetails details) {
    if (details.velocity.pixelsPerSecond.dy > 150) Navigator.maybePop(context);
  }

  Widget _controls(MusicCubit music, Song song) {
    final state = music.state;
    final liked = music.shelf.liked(song);
    final total = math.max(0, state.duration.inMilliseconds);
    final position = seeking ?? state.position.inMilliseconds.toDouble();
    final deadline = music.deadline;
    return Column(mainAxisSize: MainAxisSize.min, children: [
      Row(children: [
        Expanded(
            child: InkWell(
                onTap: () => setState(() => expanded = !expanded),
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(_title(context, song),
                          maxLines: expanded ? null : 1,
                          overflow: expanded ? null : TextOverflow.ellipsis,
                          style: const TextStyle(
                              fontSize: 24,
                              fontWeight: FontWeight.w600,
                              letterSpacing: -.5)),
                      Text(_subtitle(context, song),
                          maxLines: expanded ? null : 1,
                          overflow: expanded ? null : TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 17))
                    ]))),
        IconButton(
            tooltip: context.tr(liked ? '取消收藏' : '收藏'),
            onPressed: () => music.shelf.favorite(song),
            icon: Icon(liked ? CupertinoIcons.heart_fill : CupertinoIcons.heart,
                color: liked ? Colors.pinkAccent : null))
      ]),
      if (state.error != null) Text(context.tr(state.error!)),
      Slider(
          activeColor: _ink(context),
          inactiveColor: _ink(context).withValues(alpha: .14),
          value: position.clamp(0, total).toDouble(),
          max: math.max(total.toDouble(), 1.0),
          onChanged: total > 0 && state.error == null
              ? (v) => setState(() => seeking = v)
              : null,
          onChangeEnd: (v) {
            music.seek(Duration(milliseconds: v.round()));
            setState(() => seeking = null);
          }),
      DefaultTextStyle.merge(
          style: const TextStyle(
              fontSize: 12, fontFeatures: [ui.FontFeature.tabularFigures()]),
          child:
              Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
            Text(_clock(position ~/ 1000)),
            if (state.buffering)
              const SizedBox.square(
                  dimension: 14,
                  child: CircularProgressIndicator(strokeWidth: 2)),
            Text(total > 0
                ? _clock(total ~/ 1000)
                : song.seconds > 0
                    ? _clock(song.seconds)
                    : '–:––')
          ])),
      const SizedBox(height: 12),
      Row(mainAxisAlignment: MainAxisAlignment.spaceEvenly, children: [
        IconButton(
            tooltip: context.tr('上一首'),
            iconSize: 28,
            onPressed: () => music.skip(-1),
            icon: const Icon(CupertinoIcons.backward_end_fill)),
        _toggle(context, music, large: true),
        IconButton(
            tooltip: context.tr('下一首'),
            iconSize: 28,
            onPressed: () => music.skip(1),
            icon: const Icon(CupertinoIcons.forward_end_fill))
      ]),
      const SizedBox(height: 12),
      Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
        IconButton(
            tooltip: context.tr(lyrics ? '显示封面' : '歌词'),
            onPressed: () => setState(() => lyrics = !lyrics),
            icon: Icon(lyrics ? Icons.album_outlined : Icons.lyrics_outlined)),
        IconButton(
            tooltip: context.tr('定时停止'),
            onPressed: () => musicTimer(context, music),
            icon: Icon(deadline == null ? Icons.timer_outlined : Icons.timer)),
        IconButton(
            tooltip: context.tr('播放队列'),
            onPressed: () => _queue(music),
            icon: const Icon(CupertinoIcons.music_note_list)),
      ])
    ]);
  }

  void _queue(MusicCubit music) {
    showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        builder: (sheet) => SafeArea(
            child: FractionallySizedBox(
                heightFactor: .7,
                child: BlocBuilder<MusicCubit, PlayerState>(
                    bloc: music,
                    builder: (context, state) {
                      final (modeIcon, modeLabel) = switch (state.mode) {
                        PlayMode.order => (CupertinoIcons.list_bullet, '顺序播放'),
                        PlayMode.one => (CupertinoIcons.repeat_1, '单曲循环'),
                        PlayMode.all => (CupertinoIcons.repeat, '列表循环'),
                        PlayMode.shuffle => (CupertinoIcons.shuffle, '随机播放')
                      };
                      return Column(children: [
                        TextButton.icon(
                            onPressed: () => music.mode(PlayMode.values[
                                (state.mode.index + 1) %
                                    PlayMode.values.length]),
                            icon: Icon(modeIcon),
                            label: Text(context.tr(modeLabel))),
                        Expanded(
                            child: ReorderableListView.builder(
                                buildDefaultDragHandles: false,
                                onReorder: music.reorder,
                                itemCount: state.queue.length,
                                itemBuilder: (_, i) {
                                  final song = state.queue[i];
                                  return ListTile(
                                      key: ValueKey(state.entryIds[i]),
                                      selected: i == state.index,
                                      title: Text(_title(context, song),
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis),
                                      subtitle: Text(_subtitle(context, song),
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis),
                                      onTap: () {
                                        Navigator.pop(sheet);
                                        music.play(state.queue, i);
                                      },
                                      trailing: Row(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            IconButton(
                                                tooltip: context.tr('移除'),
                                                icon: const Icon(Icons
                                                    .remove_circle_outline),
                                                onPressed: () {
                                                  if (state.queue.length == 1) {
                                                    Navigator.pop(sheet);
                                                  }
                                                  music.removeAt(i);
                                                }),
                                            ReorderableDragStartListener(
                                                index: i,
                                                child: SizedBox.square(
                                                    dimension: 48,
                                                    child: Icon(
                                                        Icons.drag_handle,
                                                        semanticLabel: context
                                                            .tr('拖动排序'))))
                                          ]));
                                }))
                      ]);
                    }))));
  }
}

void musicTimer(BuildContext context, MusicCubit music) {
  showModalBottomSheet<void>(
      context: context,
      builder: (sheet) => SafeArea(
              child: SingleChildScrollView(
                  child: Column(children: [
            ListTile(
              title: Text(context.tr('定时停止')),
              subtitle:
                  music.backgroundActive ? null : Text(context.tr('定时仅在前台有效')),
              trailing: music.deadline == null
                  ? null
                  : Text(
                      TimeOfDay.fromDateTime(music.deadline!).format(context)),
            ),
            for (final minutes in [
              15,
              30,
              45,
              60,
              if (music.deadline != null) 0
            ])
              ListTile(
                  title: Text(minutes == 0
                      ? context.tr('取消定时')
                      : '$minutes ${context.tr('分钟')}'),
                  onTap: () {
                    music.sleep(
                        minutes == 0 ? null : Duration(minutes: minutes));
                    Navigator.pop(sheet);
                  })
          ]))));
}
