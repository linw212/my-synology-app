import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:video_player/video_player.dart';

import '../../app/l10n.dart';
import '../../core/gallery/stream_source.dart';
import '../../core/cinema/playback_session.dart';
import '../../core/cinema/video_station.dart';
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
      this.url,
      this.openStream,
      required this.startMs,
      required this.onProgress,
      this.subtitle,
      this.listSubtitles,
      this.readSubtitle,
      this.beforePlay,
      this.nextTitle,
      this.autoNext = true,
      this.onNext,
      this.revalidate,
      this.createController,
      this.qualities = const [],
      this.openQuality,
      this.listCastDevices})
      : assert((url != null) != (openStream != null || openQuality != null));
  final String title;
  final String? url;
  final Future<VideoStream> Function()? openStream;
  final List<VideoQuality> qualities;
  final Future<VideoStream> Function(VideoQuality quality)? openQuality;
  final Future<List<VideoRow>> Function()? listCastDevices;
  final int startMs;
  final void Function(int positionMs, int durationMs) onProgress;
  final Future<Uint8List>? subtitle;
  final Future<Map<int, String>> Function()? listSubtitles;
  final Future<Uint8List> Function(int id)? readSubtitle;
  final VoidCallback? beforePlay;
  final String? nextTitle;
  final bool autoNext;
  final VoidCallback? onNext;
  final Future<bool> Function()? revalidate;
  final VideoPlayerController Function()? createController;

  @override
  State<CinemaPlayer> createState() => _CinemaPlayerState();
}

class _CinemaPlayerState extends State<CinemaPlayer>
    with WidgetsBindingObserver {
  static const _pipChannel = MethodChannel('me.linwan.synology/cinemaPip');
  static _CinemaPlayerState? _pipOwner;
  VideoPlayerController? _player;
  PlaybackSession? _session;
  late final Future<ClosedCaptionFile?> _captions;
  Timer? _hide, _save, _advance, _pipConfirmTimer;
  bool _ready = false,
      _failed = false,
      _visible = true,
      _locked = false,
      _landscape = false;
  bool _background = false,
      _checking = false,
      _leaving = false,
      _finished = false;
  bool _pipSupported = false,
      _pipRequested = false,
      _inPip = false,
      _wasInPip = false,
      _pipDismissed = false;
  int _pipTicket = 0;
  bool _showCaptions = true, _captionError = false;
  List<VideoAudioTrack> _tracks = [];
  Map<int, String> _subtitles = const {};
  int? _selected;
  int _subtitleTicket = 0;
  int? _preview;
  late int _resume;
  int _generation = 0, _validation = 0;
  VideoQuality _quality = VideoQuality.raw;
  bool _qualityFallbackAttempted = false;

  String tr(String zh, String en) => context.english ? en : zh;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _resume = widget.startMs;
    _captions = _readCaptions();
    if (!kIsWeb) {
      _pipOwner = this;
      _pipChannel.setMethodCallHandler(_onPipEvent);
      unawaited(_checkPipSupport());
    }
    _open();
  }

  Future<void> _checkPipSupport() async {
    try {
      final ok = await _pipChannel.invokeMethod<bool>('supported') ?? false;
      if (mounted) setState(() => _pipSupported = ok);
    } catch (_) {}
  }

  Future<void> _onPipEvent(MethodCall call) async {
    if (call.method != 'exit' || !mounted || _pipDismissed) return;
    if (!_inPip && !_pipRequested) return;
    _progress(force: true);
    _pipConfirmTimer?.cancel();
    ++_pipTicket;
    _inPip = false;
    _pipRequested = false;
    _player?.pause();
    _wasInPip = true;
    if (_background) {
      setState(() {
        _visible = true;
        _locked = false;
        _checking = widget.revalidate != null;
      });
    }
  }

  void _abortPendingPip() {
    if (!mounted || !_pipRequested || _pipDismissed) return;
    ++_pipTicket;
    _pipRequested = false;
    _player?.pause();
    _progress(force: true);
    setState(() {
      _visible = true;
      _locked = false;
      _checking = widget.revalidate != null;
    });
  }

  Future<void> _enterPip() async {
    final player = _player;
    if (kIsWeb ||
        !_pipSupported ||
        !_ready ||
        player == null ||
        _checking ||
        _background ||
        _leaving ||
        _pipRequested ||
        _inPip ||
        _pipDismissed) {
      return;
    }
    final size = player.value.size;
    final raw =
        (size.width > 0 && size.height > 0) ? size.width / size.height : 16 / 9;
    final ratio = raw.clamp(1 / 2.39, 2.39).toDouble();
    final ticket = ++_pipTicket;
    _hide?.cancel();
    _advance?.cancel();
    setState(() {
      _pipRequested = true;
      _visible = false;
      _locked = false;
    });
    bool entered = false;
    try {
      entered = await _pipChannel.invokeMethod<bool>('enter', ratio) ?? false;
    } catch (_) {
      entered = false;
    }
    _pipConfirmTimer?.cancel();
    if (!mounted || ticket != _pipTicket || !_pipRequested) return;
    if (entered) {
      setState(() {
        _pipRequested = false;
        _inPip = true;
        _wasInPip = true;
        _visible = false;
        _advance?.cancel();
      });
    } else {
      setState(() {
        _pipRequested = false;
        _inPip = false;
        _visible = true;
      });
      if (_background) {
        _progress(force: true);
        _player?.pause();
        setState(() => _checking = widget.revalidate != null);
      }
    }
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
    final previous = _release();
    if (previous != null) await previous;
    if (!mounted || generation != _generation) return;
    final session = _session = PlaybackSession();
    _failed = _locked = _finished = false;
    _visible = true;
    _tracks = [];
    _subtitles = const {};
    _selected = null;
    _subtitleTicket++;
    _preview = null;
    try {
      final factory = widget.createController;
      final remote = widget.openQuality != null
          ? await widget.openQuality!(_quality)
          : (factory == null ? await widget.openStream?.call() : null);
      if (!mounted || generation != _generation) {
        await remote?.close();
        return;
      }
      session.releaseRemote = remote?.close;
      final VideoPlayerController player;
      if (factory == null) {
        final source = await StreamSource.open(
          remote?.url ?? widget.url!,
          hls: remote?.hls ?? false,
        );
        if (!mounted || generation != _generation) {
          await source.close();
          return;
        }
        session.releaseLocal = source.close;
        player = VideoPlayerController.networkUrl(source.uri,
            httpHeaders: source.headers);
      } else {
        player = factory();
      }
      session.releasePlayer = player.dispose;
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
      if (widget.listSubtitles != null) unawaited(_listRemote(player));
      _show();
      if (!_background && !_checking && !_leaving) {
        widget.beforePlay?.call();
        await player.play();
      }
    } catch (_) {
      if (!mounted || generation != _generation) return;
      _release();
      if (_quality != VideoQuality.raw && !_qualityFallbackAttempted) {
        _qualityFallbackAttempted = true;
        _quality = VideoQuality.raw;
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(tr('该片源不支持服务端转码，已切回原画',
              'Server transcoding unavailable; switched back to original')),
        ));
        unawaited(_open());
        return;
      }
      setState(() => _failed = true);
    }
  }

  Future<void> _listRemote(VideoPlayerController player) async {
    try {
      final tracks = await widget.listSubtitles!();
      if (mounted && player == _player) setState(() => _subtitles = tracks);
    } catch (_) {
      // Video playback is independent of subtitle availability.
    }
  }

  Future<void> _chooseSubtitle(int? id) async {
    final ticket = ++_subtitleTicket;
    final player = _player;
    if (player == null || _checking || _background) return;
    _show();
    setState(() {
      _selected = id;
      _showCaptions = false;
    });
    if (id == null) return;
    bool stale() => !mounted || player != _player || ticket != _subtitleTicket;
    try {
      final bytes = await widget.readSubtitle!(id);
      if (stale()) return;
      final file = await compute(cinemaCaptions, bytes);
      if (stale()) return;
      if (file == null) throw const FormatException();
      await player.setClosedCaptionFile(Future.value(file));
      if (!stale()) setState(() => _showCaptions = true);
    } catch (_) {
      if (!mounted || stale()) return;
      setState(() => _selected = null);
      ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(tr('字幕不可用', 'Subtitles unavailable'))));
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

  void _progress({bool force = false}) {
    final v = _player?.value;
    if ((!force && (_checking || (_background && !_inPip))) ||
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
      if (widget.autoNext &&
          widget.onNext != null &&
          !_background &&
          !_checking &&
          !_inPip) {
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
    if (state == AppLifecycleState.resumed) {
      _pipConfirmTimer?.cancel();
      if (_pipDismissed) {
        final route = ModalRoute.of(context);
        if (route != null && route.isActive) {
          Navigator.of(context).removeRoute(route);
        }
        return;
      }
      _background = false;
      if (_inPip || _pipRequested) {
        _progress(force: true);
        ++_pipTicket;
        _inPip = false;
        _pipRequested = false;
        _wasInPip = false;
        _player?.pause();
        setState(() {
          _visible = true;
          _locked = false;
          _checking = widget.revalidate != null;
        });
        if (_checking) _validate(++_validation);
        return;
      }
      _wasInPip = false;
      if (_checking) _validate(++_validation);
      return;
    }

    _background = true;
    if (state == AppLifecycleState.inactive) {
      if (_inPip) return;
      if (_pipRequested) {
        _pipConfirmTimer ??=
            Timer(const Duration(seconds: 2), _abortPendingPip);
        return;
      }
      _progress(force: true);
      ++_validation;
      _advance?.cancel();
      if (_ready) _player?.pause();
      setState(() {
        _visible = true;
        _locked = false;
        _checking = widget.revalidate != null;
      });
      return;
    }

    // hidden / paused
    if (_pipDismissed) return;
    if (_inPip || _wasInPip || _pipRequested) {
      _pipConfirmTimer?.cancel();
      ++_pipTicket;
      _progress(force: true);
      _player?.pause();
      _inPip = false;
      _pipRequested = false;
      _wasInPip = false;
      _pipDismissed = true;
      ++_generation;
      _release();
      if (mounted) setState(() => _visible = true);
      return;
    }
    _progress(force: true);
    ++_validation;
    _advance?.cancel();
    if (_ready) _player?.pause();
    setState(() {
      _visible = true;
      _locked = false;
      _checking = widget.revalidate != null;
    });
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

  Future<void>? _release() {
    _progress();
    _ready = false;
    _hide?.cancel();
    _save?.cancel();
    _advance?.cancel();
    _player?.removeListener(_changed);
    final session = _session;
    _session = null;
    _player = null;
    return session?.close();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _pipConfirmTimer?.cancel();
    // A replacement route can register before the previous one is disposed.
    if (identical(_pipOwner, this)) {
      _pipChannel.setMethodCallHandler(null);
      _pipOwner = null;
    }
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
        if (p.value.isPlaying) {
          await p.pause();
          if (p == _player) _progress();
          return;
        }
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
  Widget build(BuildContext context) => PopScope<void>(
        onPopInvokedWithResult: (didPop, _) {
          // Navigator.push completes before the outgoing route is disposed.
          if (didPop) {
            _progress();
            _save?.cancel();
            _advance?.cancel();
            _leaving = true;
          }
        },
        child: _scaffold(context),
      );

  Widget _scaffold(BuildContext context) {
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
    if (_inPip || _pipRequested) {
      return Stack(fit: StackFit.expand, children: [video]);
    }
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

  String _qualityLabel(VideoQuality q) => switch (q) {
        VideoQuality.raw => tr('原画', 'Original'),
        VideoQuality.high => tr('高画质', 'High'),
        VideoQuality.medium => tr('标清', 'Medium'),
        VideoQuality.low => tr('省流', 'Low'),
      };

  void _selectQuality(VideoQuality quality) {
    if (quality == _quality) return;
    _progress(force: true);
    _quality = quality;
    _qualityFallbackAttempted = false;
    unawaited(_open());
  }

  Future<void> _showCastSheet() async {
    final loader = widget.listCastDevices;
    if (loader == null) return;
    _show();
    Future<List<VideoRow>> request = loader();
    await showModalBottomSheet<void>(
      context: context,
      useSafeArea: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheetState) => SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(tr('投屏设备', 'Cast devices'),
                          style: Theme.of(ctx).textTheme.titleLarge),
                    ),
                    const CloseButton(),
                  ],
                ),
                Text(
                  tr('远端播放控制需要支持渲染的真实设备验收。',
                      'Remote playback control requires verification on a physical renderer.'),
                  style: Theme.of(ctx).textTheme.bodySmall,
                ),
                const SizedBox(height: 12),
                FutureBuilder<List<VideoRow>>(
                  future: request,
                  builder: (ctx, snapshot) {
                    if (snapshot.connectionState != ConnectionState.done) {
                      return const Center(
                        child: Padding(
                          padding: EdgeInsets.all(20),
                          child: CircularProgressIndicator(),
                        ),
                      );
                    }
                    if (snapshot.hasError) {
                      return ListTile(
                        contentPadding: EdgeInsets.zero,
                        title:
                            Text(tr('无法读取投屏设备', 'Unable to list cast devices')),
                        trailing: TextButton(
                          onPressed: () =>
                              setSheetState(() => request = loader()),
                          child: Text(tr('重试', 'Retry')),
                        ),
                      );
                    }
                    final devices = snapshot.data ?? const [];
                    if (devices.isEmpty) {
                      return Padding(
                        padding: const EdgeInsets.symmetric(vertical: 16),
                        child: Text(tr('未发现可用的局域网投屏设备',
                            'No cast devices found on your NAS network')),
                      );
                    }
                    return Flexible(
                      child: ListView.builder(
                        shrinkWrap: true,
                        itemCount: devices.length,
                        itemBuilder: (_, i) {
                          final d = devices[i];
                          final name = d['title']?.toString() ??
                              d['name']?.toString() ??
                              '—';
                          final type = d['type']?.toString() ?? '';
                          return ListTile(
                            contentPadding: EdgeInsets.zero,
                            leading: const Icon(Icons.tv_outlined),
                            title: Text(name),
                            subtitle: type.isEmpty ? null : Text(type),
                          );
                        },
                      ),
                    );
                  },
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _transport(VideoPlayerValue v, int total, int position) =>
      ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 720),
          child: GlassPanel(
              night: true,
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                Row(children: [
                  Text(_time(_preview ?? position),
                      style: const TextStyle(color: Colors.white)),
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
                  Text(_time(total),
                      style: const TextStyle(color: Colors.white))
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
                              child: Text(_speed(v.playbackSpeed),
                                  style:
                                      const TextStyle(color: Colors.white)))),
                      if (_subtitles.isNotEmpty)
                        PopupMenuButton<int>(
                            icon: Icon(_selected == null
                                ? Icons.closed_caption_outlined
                                : Icons.closed_caption),
                            tooltip: tr('字幕', 'Subtitles'),
                            onSelected: (i) => _chooseSubtitle(i == 0
                                ? null
                                : _subtitles.keys.elementAt(i - 1)),
                            itemBuilder: (_) => [
                                  CheckedPopupMenuItem(
                                      value: 0,
                                      checked: _selected == null,
                                      child: Text(tr('关闭字幕', 'Off'))),
                                  for (final (i, entry)
                                      in _subtitles.entries.indexed)
                                    CheckedPopupMenuItem(
                                        value: i + 1,
                                        checked: _selected == entry.key,
                                        child: Text(entry.value))
                                ]),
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
                      if (widget.qualities.length > 1 &&
                          widget.openQuality != null)
                        PopupMenuButton<VideoQuality>(
                            tooltip: tr('画质', 'Quality'),
                            initialValue: _quality,
                            onSelected: _selectQuality,
                            itemBuilder: (_) => [
                                  for (final q in widget.qualities)
                                    CheckedPopupMenuItem(
                                        value: q,
                                        checked: q == _quality,
                                        child: Text(_qualityLabel(q)))
                                ],
                            child: Padding(
                                padding: const EdgeInsets.all(12),
                                child: Text(_qualityLabel(_quality),
                                    style:
                                        const TextStyle(color: Colors.white)))),
                      if (widget.listCastDevices != null)
                        IconButton(
                            tooltip: tr('投屏', 'Cast'),
                            onPressed: _showCastSheet,
                            icon: const Icon(Icons.cast_outlined)),
                      if (_pipSupported && !kIsWeb)
                        IconButton(
                            tooltip: tr('画中画', 'Picture-in-Picture'),
                            onPressed: _enterPip,
                            icon: const Icon(
                                Icons.picture_in_picture_alt_outlined)),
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
