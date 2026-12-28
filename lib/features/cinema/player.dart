import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:video_player/video_player.dart';

import '../../app/l10n.dart';
import '../../core/gallery/stream_source.dart';
import '../../shared/widgets/glass.dart';

ClosedCaptionFile? cinemaCaptions(List<int> bytes) {
  if (bytes.length > 2 * 1024 * 1024) return null;
  try {
    final text = utf8.decode(bytes).trim();
    final file = text.startsWith('WEBVTT')
        ? WebVTTCaptionFile(text)
        : SubRipCaptionFile(text);
    return file.captions.isEmpty ? null : file;
  } catch (_) {
    return null;
  }
}

class CinemaPlayer extends StatefulWidget {
  const CinemaPlayer(
      {super.key,
      required this.title,
      required this.url,
      required this.startMs,
      required this.onProgress,
      this.subtitle,
      this.nextTitle,
      this.onNext,
      this.revalidate,
      this.createController});
  final String title, url;
  final int startMs;
  final void Function(int positionMs, int durationMs) onProgress;
  final Future<Uint8List>? subtitle;
  final String? nextTitle;
  final VoidCallback? onNext;
  final Future<bool> Function()? revalidate;
  final VideoPlayerController Function()? createController;

  @override
  State<CinemaPlayer> createState() => _CinemaPlayerState();
}

class _CinemaPlayerState extends State<CinemaPlayer>
    with WidgetsBindingObserver {
  VideoPlayerController? _player;
  StreamSource? _source;
  late final Future<ClosedCaptionFile?> _captions;
  Timer? _hide, _save, _advance;
  bool _ready = false,
      _failed = false,
      _visible = true,
      _locked = false,
      _landscape = false;
  bool _background = false,
      _checking = false,
      _leaving = false,
      _finished = false;
  bool _showCaptions = true, _captionError = false;
  List<VideoAudioTrack> _tracks = [];
  int? _preview;
  late int _resume;
  int _generation = 0, _validation = 0;

  String tr(String zh, String en) => context.english ? en : zh;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _resume = widget.startMs;
    _captions = _readCaptions();
    _open();
  }

  Future<ClosedCaptionFile?> _readCaptions() async {
    final file = widget.subtitle;
    if (file == null) return null;
    try {
      return await compute(cinemaCaptions, await file);
    } catch (_) {
      return null;
    }
  }

  Future<void> _open() async {
    final generation = ++_generation;
    _release();
    _failed = _locked = _finished = false;
    _visible = true;
    _tracks = [];
    _preview = null;
    try {
      final factory = widget.createController;
      final VideoPlayerController player;
      if (factory == null) {
        final source = await StreamSource.open(widget.url);
        if (!mounted || generation != _generation) {
          await source.close();
          return;
        }
        _source = source;
        player = VideoPlayerController.networkUrl(source.uri,
            httpHeaders: source.headers);
      } else {
        player = factory();
      }
      _player = player;
      await player.initialize().timeout(const Duration(seconds: 30));
      if (_player != player) return;
      if (_resume > 0 && _resume < player.value.duration.inMilliseconds) {
        await player.seekTo(Duration(milliseconds: _resume));
      }
      if (_player != player) return;
      _ready = true;
      player.addListener(_changed);
      _save = Timer.periodic(const Duration(seconds: 10), (_) => _progress());
      _loadOptions(player);
      _show();
      if (!_background && !_checking && !_leaving) await player.play();
    } catch (_) {
      if (!mounted || generation != _generation) return;
      _release();
      setState(() => _failed = true);
    }
  }

  Future<void> _loadOptions(VideoPlayerController player) async {
    if (widget.subtitle != null) {
      _captions.then((file) async {
        if (player != _player) return;
        if (file == null) {
          setState(() => _captionError = true);
        } else {
          await player.setClosedCaptionFile(Future.value(file));
        }
      });
    }
    try {
      if (!player.isAudioTrackSupportAvailable()) return;
      final tracks = await player.getAudioTracks();
      if (player == _player) setState(() => _tracks = tracks);
    } catch (_) {
      // Some platform implementations cannot enumerate audio tracks.
    }
  }

  void _progress() {
    final v = _player?.value;
    if (_checking ||
        _background ||
        !_ready ||
        v == null ||
        !v.isInitialized ||
        v.hasError ||
        v.duration <= Duration.zero) {
      return;
    }
    _resume =
        v.isCompleted ? v.duration.inMilliseconds : v.position.inMilliseconds;
    widget.onProgress(_resume, v.duration.inMilliseconds);
  }

  void _changed() {
    final v = _player!.value;
    if (v.hasError) {
      _advance?.cancel();
      _save?.cancel();
      return;
    }
    if (v.isCompleted && !_finished) {
      _finished = true;
      _progress();
      if (widget.onNext != null && !_background && !_checking) {
        _advance = Timer(const Duration(seconds: 5), _next);
      }
    }
    if (!v.isCompleted && v.position < v.duration) {
      _advance?.cancel();
      _finished = false;
    }
  }

  void _next() {
    if (_leaving ||
        _background ||
        _checking ||
        ModalRoute.of(context)?.isCurrent != true) {
      return;
    }
    _leaving = true;
    _player?.pause();
    _progress();
    Navigator.of(context).pop();
    widget.onNext?.call();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) _progress();
    _background = state != AppLifecycleState.resumed;
    if (_background) {
      ++_validation;
      _advance?.cancel();
      if (_ready) _player?.pause();
      setState(() {
        _visible = true;
        _locked = false;
        _checking = widget.revalidate != null;
      });
    } else if (_checking) {
      _validate(++_validation);
    }
  }

  Future<void> _validate(int ticket) async {
    bool allowed = false;
    try {
      allowed = await widget.revalidate!();
    } catch (_) {}
    if (!mounted || ticket != _validation) return;
    if (allowed) {
      setState(() => _checking = false);
    } else {
      ++_generation;
      _release();
      final route = ModalRoute.of(context);
      if (route != null && route.isActive) {
        Navigator.of(context).removeRoute(route);
      }
    }
  }

  void _release() {
    _progress();
    _ready = false;
    _hide?.cancel();
    _save?.cancel();
    _advance?.cancel();
    _player?.removeListener(_changed);
    unawaited(_player?.dispose());
    _player = null;
    unawaited(_source?.close());
    _source = null;
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _release();
    if (_landscape) SystemChrome.setPreferredOrientations([]);
    super.dispose();
  }

  void _show() {
    _hide?.cancel();
    setState(() => _visible = true);
    _hide = Timer(const Duration(seconds: 4), () {
      if (_player?.value.isPlaying == true && _preview == null) {
        setState(() => _visible = false);
      }
    });
  }

  Future<void> _control(
      Future<void> Function(VideoPlayerController) action) async {
    final p = _player;
    if (!_ready || p == null || _checking || _background) return;
    _show();
    try {
      await action(p);
    } catch (_) {
      if (mounted && p == _player) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            content:
                Text(tr('当前设备无法完成此操作', 'Control unavailable on this device'))));
      }
    }
  }

  void _seek(int ms) {
    _preview = null;
    _control((p) => p.seekTo(
        Duration(milliseconds: ms.clamp(0, p.value.duration.inMilliseconds))));
  }

  void _toggle() => _control((p) async {
        if (p.value.isPlaying) return p.pause();
        if (p.value.isCompleted) await p.seekTo(Duration.zero);
        if (p == _player && !_background && !_checking) await p.play();
      });

  void _rotate() {
    setState(() => _landscape = !_landscape);
    SystemChrome.setPreferredOrientations(_landscape
        ? [DeviceOrientation.landscapeLeft, DeviceOrientation.landscapeRight]
        : []);
    _show();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
        backgroundColor: Colors.black,
        body: IconTheme(
            data: const IconThemeData(color: Colors.white),
            child: DefaultTextStyle(
                style: const TextStyle(color: Colors.white),
                child: _checking
                    ? _status(false)
                    : !_ready
                        ? _status(_failed)
                        : ValueListenableBuilder<VideoPlayerValue>(
                            valueListenable: _player!,
                            child: Center(
                                child: AspectRatio(
                                    aspectRatio: _player!.value.aspectRatio,
                                    child: VideoPlayer(_player!))),
                            builder: (context, v, video) => v.hasError
                                ? _status(true)
                                : _screen(v, video!)))));
  }

  Widget _status(bool failed) => SafeArea(
          child: Stack(children: [
        Center(
            child: failed
                ? Column(mainAxisSize: MainAxisSize.min, children: [
                    Text(
                        tr('无法播放，请检查网络、权限或视频格式',
                            'Check your connection, permissions or video format'),
                        textAlign: TextAlign.center),
                    FilledButton(
                        onPressed: () async {
                          if (widget.revalidate != null) {
                            setState(() => _checking = true);
                            final ticket = ++_validation;
                            await _validate(ticket);
                            if (!mounted ||
                                _checking ||
                                ticket != _validation ||
                                _background) {
                              return;
                            }
                          }
                          _open();
                          if (mounted) setState(() {});
                        },
                        child: Text(tr('重试', 'Retry')))
                  ])
                : const CircularProgressIndicator(color: Colors.white)),
        const BackButton(color: Colors.white)
      ]));

  Widget _screen(VideoPlayerValue v, Widget video) {
    final position = v.position.inMilliseconds;
    final total = v.duration.inMilliseconds;
    final shown = _visible || !v.isPlaying;
    return Stack(fit: StackFit.expand, children: [
      video,
      if (shown && !_locked)
        const DecoratedBox(
            decoration: BoxDecoration(
                gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [
              Colors.black87,
              Colors.transparent,
              Colors.black54
            ]))),
      if (_showCaptions && v.caption.text.isNotEmpty)
        SafeArea(
            child: Padding(
                padding: EdgeInsets.only(bottom: shown && !_locked ? 116 : 12),
                child: Align(
                    alignment: Alignment.bottomCenter,
                    child: ClosedCaption(text: v.caption.text)))),
      if (v.isBuffering && v.isPlaying)
        const Center(child: CircularProgressIndicator(color: Colors.white)),
      GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () =>
            shown && v.isPlaying ? setState(() => _visible = false) : _show(),
        onDoubleTapDown: _locked
            ? null
            : (d) {
                final fraction =
                    d.localPosition.dx / MediaQuery.sizeOf(context).width;
                if (fraction < .33) {
                  _seek(position - 10000);
                } else if (fraction > .67) {
                  _seek(position + 10000);
                } else {
                  _toggle();
                }
              },
        onDoubleTap: _locked ? null : () {},
        onHorizontalDragStart: _locked
            ? null
            : (_) {
                _preview = position;
                _show();
              },
        onHorizontalDragUpdate: _locked
            ? null
            : (d) {
                final delta = d.delta.dx /
                    MediaQuery.sizeOf(context).width *
                    total.clamp(0, 180000);
                setState(() => _preview =
                    ((_preview ?? position) + delta).round().clamp(0, total));
              },
        onHorizontalDragCancel: () => setState(() => _preview = null),
        onHorizontalDragEnd:
            _locked ? null : (_) => _seek(_preview ?? position),
      ),
      if (shown)
        SafeArea(
            minimum: const EdgeInsets.all(8),
            child: _locked
                ? Align(alignment: Alignment.centerLeft, child: _lockButton())
                : Column(children: [
                    Row(children: [
                      const BackButton(color: Colors.white),
                      Expanded(
                          child: Text(widget.title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                  fontSize: 17, fontWeight: FontWeight.w600))),
                      _lockButton()
                    ]),
                    Expanded(
                        child: Center(
                            child: _advance?.isActive == true
                                ? Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                        Flexible(
                                            child: FilledButton.icon(
                                                onPressed: _next,
                                                icon: const Icon(
                                                    Icons.skip_next_rounded),
                                                label: Text(
                                                    widget.nextTitle ??
                                                        tr('下一集', 'Next'),
                                                    overflow: TextOverflow
                                                        .ellipsis))),
                                        IconButton(
                                            onPressed: () => setState(
                                                () => _advance?.cancel()),
                                            icon: const Icon(Icons.close),
                                            tooltip:
                                                tr('取消连播', 'Cancel autoplay'))
                                      ])
                                : Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                        IconButton(
                                            onPressed: () =>
                                                _seek(position - 10000),
                                            icon: const Icon(
                                                Icons.replay_10_rounded),
                                            iconSize: 32),
                                        IconButton.filled(
                                            onPressed: _toggle,
                                            style: IconButton.styleFrom(
                                                backgroundColor: Colors.white,
                                                foregroundColor: Colors.black),
                                            icon: Icon(v.isPlaying
                                                ? Icons.pause_rounded
                                                : Icons.play_arrow_rounded),
                                            iconSize: 40),
                                        IconButton(
                                            onPressed: () =>
                                                _seek(position + 10000),
                                            icon: const Icon(
                                                Icons.forward_10_rounded),
                                            iconSize: 32)
                                      ]))),
                    _transport(v, total, position)
                  ]))
    ]);
  }

  Widget _lockButton() => IconButton(
      tooltip: _locked ? tr('解锁', 'Unlock') : tr('锁定', 'Lock'),
      onPressed: () {
        _locked = !_locked;
        _show();
      },
      icon: Icon(_locked ? Icons.lock_rounded : Icons.lock_open_rounded));

  String _time(int ms) {
    final d = Duration(milliseconds: ms);
    String two(int n) => n.toString().padLeft(2, '0');
    return '${d.inHours > 0 ? "${d.inHours}:" : ""}${two(d.inMinutes % 60)}:${two(d.inSeconds % 60)}';
  }

  String _speed(double speed) =>
      '${speed.toString().replaceFirst(RegExp(r"\.0$"), "")}×';

  Widget _transport(VideoPlayerValue v, int total, int position) =>
      ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 720),
          child: GlassPanel(
              night: true,
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                Row(children: [
                  Text(_time(_preview ?? position)),
                  Expanded(
                      child: Slider(
                          activeColor: Colors.white,
                          inactiveColor: Colors.white30,
                          max: total.toDouble(),
                          value:
                              (_preview ?? position).clamp(0, total).toDouble(),
                          onChanged: (n) =>
                              setState(() => _preview = n.round()),
                          onChangeEnd: (n) => _seek(n.round()))),
                  Text(_time(total))
                ]),
                SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(children: [
                      PopupMenuButton<double>(
                          tooltip: tr('播放速度', 'Playback speed'),
                          initialValue: v.playbackSpeed,
                          onSelected: (speed) =>
                              _control((p) => p.setPlaybackSpeed(speed)),
                          itemBuilder: (_) => [
                                for (final s in const <double>[
                                  .5,
                                  .75,
                                  1,
                                  1.25,
                                  1.5,
                                  1.75,
                                  2
                                ])
                                  PopupMenuItem(
                                      value: s, child: Text(_speed(s)))
                              ],
                          child: Padding(
                              padding: const EdgeInsets.all(12),
                              child: Text(_speed(v.playbackSpeed)))),
                      if (widget.subtitle != null)
                        IconButton(
                            tooltip: _captionError
                                ? tr('字幕不可用', 'Subtitles unavailable')
                                : tr('字幕', 'Subtitles'),
                            onPressed: _captionError
                                ? null
                                : () => setState(
                                    () => _showCaptions = !_showCaptions),
                            icon: Icon(_captionError
                                ? Icons.subtitles_off_outlined
                                : _showCaptions
                                    ? Icons.closed_caption
                                    : Icons.closed_caption_outlined)),
                      if (_tracks.length > 1)
                        PopupMenuButton<String>(
                            icon: const Icon(Icons.audiotrack),
                            tooltip: tr('音轨', 'Audio track'),
                            itemBuilder: (_) => [
                                  for (final t in _tracks)
                                    CheckedPopupMenuItem(
                                        value: t.id,
                                        checked: t.isSelected,
                                        child:
                                            Text(t.label ?? t.language ?? t.id))
                                ],
                            onSelected: (id) => _control((p) async {
                                  await p.selectAudioTrack(id);
                                  if (p == _player) await _loadOptions(p);
                                })),
                      if (widget.onNext != null)
                        IconButton(
                            tooltip: widget.nextTitle ?? tr('下一集', 'Next'),
                            onPressed: _next,
                            icon: const Icon(Icons.skip_next_rounded)),
                      if (!kIsWeb &&
                          [TargetPlatform.android, TargetPlatform.iOS]
                              .contains(defaultTargetPlatform))
                        IconButton(
                            tooltip: tr('切换横屏', 'Toggle landscape'),
                            onPressed: _rotate,
                            icon: Icon(_landscape
                                ? Icons.fullscreen_exit
                                : Icons.screen_rotation_outlined))
                    ]))
              ])));
}
