import 'dart:async';
import 'package:flutter/cupertino.dart' show CupertinoIcons;
import 'package:flutter/material.dart';
import 'package:video_player/video_player.dart';
import '../../../app/l10n.dart';
import '../../../core/gallery/stream_source.dart';

class MediaVideo extends StatefulWidget {
  final String url;
  const MediaVideo({super.key, required this.url});

  @override
  State<MediaVideo> createState() => _MediaVideoState();
}

class _MediaVideoState extends State<MediaVideo> {
  VideoPlayerController? _player;
  StreamSource? _source;
  String? _error;
  int _generation = 0;
  bool _controls = true;
  Timer? _hide;

  @override
  void initState() {
    super.initState();
    _open();
  }

  @override
  void didUpdateWidget(MediaVideo oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.url != oldWidget.url) _open();
  }

  void _release() {
    _hide?.cancel();
    final old = _player;
    _player = null;
    unawaited(_source?.close());
    _source = null;
    unawaited(old?.dispose());
  }

  Future<void> _open() async {
    final generation = ++_generation;
    _release();
    _error = null;
    _controls = true;
    try {
      final source = await StreamSource.open(widget.url);
      if (!mounted || generation != _generation) {
        await source.close();
        return;
      }
      _source = source;
      final player = VideoPlayerController.networkUrl(source.uri,
          httpHeaders: source.headers);
      _player = player;
      await player.initialize().timeout(const Duration(seconds: 30));
    } catch (e) {
      if (!mounted || generation != _generation) return;
      _error = _source?.error ??
          (e is TimeoutException || _source == null
              ? '无法读取视频，请检查网络或访问权限'
              : '视频格式不受支持或文件损坏');
      _release();
    }
    if (mounted && generation == _generation) setState(() {});
  }

  @override
  void dispose() {
    ++_generation;
    _release();
    super.dispose();
  }

  String _clock(Duration value) {
    String two(int n) => n.toString().padLeft(2, '0');
    return '${value.inHours > 0 ? "${value.inHours}:" : ""}${two(value.inMinutes % 60)}:${two(value.inSeconds % 60)}';
  }

  Widget _failure(String label) => Center(
      child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            const Icon(CupertinoIcons.video_camera,
                color: Colors.white70, size: 40),
            const SizedBox(height: 16),
            Text(context.tr(label),
                textAlign: TextAlign.center,
                style: const TextStyle(color: Colors.white)),
            const SizedBox(height: 14),
            FilledButton.tonalIcon(
                onPressed: () {
                  _open();
                  setState(() {});
                },
                icon: const Icon(CupertinoIcons.arrow_clockwise),
                label: Text(context.tr('重试')))
          ])));

  void _show() {
    _hide?.cancel();
    setState(() => _controls = true);
    _hide = Timer(const Duration(seconds: 3), () {
      if (mounted && _player?.value.isPlaying == true) {
        setState(() => _controls = false);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    if (_error != null) return _failure(_error!);
    final player = _player;
    if (player == null || !player.value.isInitialized) {
      return Center(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
        const CircularProgressIndicator.adaptive(
            backgroundColor: Colors.white30),
        const SizedBox(height: 14),
        Text(context.tr('正在读取视频'),
            style: const TextStyle(color: Colors.white70))
      ]));
    }
    return ValueListenableBuilder<VideoPlayerValue>(
        valueListenable: player,
        child: Center(
            child: AspectRatio(
                aspectRatio: player.value.aspectRatio,
                child: VideoPlayer(player))),
        builder: (context, value, video) {
          if (value.hasError) {
            return _failure(_source?.error ?? '视频格式不受支持或文件损坏');
          }
          return GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () {
                if (_controls && value.isPlaying) {
                  setState(() => _controls = false);
                } else {
                  _show();
                }
              },
              child: Stack(
                  alignment: Alignment.center,
                  fit: StackFit.expand,
                  children: [
                    video!,
                    if (value.isBuffering && value.isPlaying)
                      const Center(
                          child: CircularProgressIndicator(color: Colors.white))
                    else if (_controls || !value.isPlaying)
                      Center(
                          child: IconButton.filled(
                              style: IconButton.styleFrom(
                                  backgroundColor: Colors.black54,
                                  foregroundColor: Colors.white),
                              iconSize: 38,
                              padding: const EdgeInsets.all(16),
                              tooltip: context.english
                                  ? (value.isPlaying ? 'Pause' : 'Play')
                                  : (value.isPlaying ? '暂停' : '播放'),
                              icon: Icon(value.isPlaying
                                  ? CupertinoIcons.pause_fill
                                  : CupertinoIcons.play_fill),
                              onPressed: () async {
                                _show();
                                if (value.isPlaying) {
                                  await player.pause();
                                } else {
                                  if (value.isCompleted) {
                                    await player.seekTo(Duration.zero);
                                  }
                                  if (_player == player) await player.play();
                                }
                              })),
                    if (_controls || !value.isPlaying)
                      Positioned(
                          left: 16,
                          right: 16,
                          bottom: 14,
                          child: DecoratedBox(
                              decoration: BoxDecoration(
                                  color: Colors.black54,
                                  borderRadius: BorderRadius.circular(22)),
                              child: Padding(
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 12),
                                  child: Row(children: [
                                    Text(_clock(value.position),
                                        style: const TextStyle(
                                            color: Colors.white, fontSize: 12)),
                                    Expanded(
                                        child: Slider(
                                            value: value.position.inMilliseconds
                                                .toDouble()
                                                .clamp(
                                                    0,
                                                    value
                                                        .duration.inMilliseconds
                                                        .toDouble()),
                                            max: value.duration.inMilliseconds
                                                .toDouble(),
                                            activeColor: Colors.white,
                                            inactiveColor: Colors.white30,
                                            onChanged: (n) {
                                              _show();
                                              player.seekTo(Duration(
                                                  milliseconds: n.round()));
                                            })),
                                    Text(_clock(value.duration),
                                        style: const TextStyle(
                                            color: Colors.white, fontSize: 12)),
                                  ]))))
                  ]));
        });
  }
}
