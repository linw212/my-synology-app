import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'music_cubit.dart';

/// Mirrors the current player to Android. The decoder and queue stay in Flutter.
class MediaBridge {
  MediaBridge(this.music) {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) return;
    _owner?.dispose();
    _owner = this;
    _channel.setMethodCallHandler(_command);
    _subscription = music.stream.listen(_sync, onDone: dispose);
    _sync(music.state);
  }

  static const _channel = MethodChannel('me.linwan.synology/music');
  static MediaBridge? _owner;
  final MusicCubit music;
  StreamSubscription<PlayerState>? _subscription;
  bool _active = false;
  bool get active => _active;
  int _revision = 0;
  PlayerState? _last;

  Future<void> _command(MethodCall call) async {
    if (music.isClosed || music.state.song == null) return;
    switch (call.method) {
      case 'play':
        if (!music.state.playing) music.toggle();
      case 'pause':
        music.pause();
      case 'previous':
        music.skip(-1);
      case 'next':
        music.skip(1);
      case 'seek':
        if (call.arguments is int && music.state.duration > Duration.zero) {
          music.seek(Duration(
              milliseconds: (call.arguments as int)
                  .clamp(0, music.state.duration.inMilliseconds)));
        }
      case 'stop':
        music.stop();
      case 'unavailable':
        _last = null;
        _active = false;
        ++_revision;
        music.pause();
    }
  }

  void _sync(PlayerState state) {
    final song = state.song;
    if (song == null || state.error != null) {
      _stop();
      return;
    }
    final last = _last;
    if (last == null && !state.playing) {
      return;
    }
    // Android interpolates playback position between updates.
    if (last != null &&
        last.song == song &&
        last.playing == state.playing &&
        last.buffering == state.buffering &&
        last.loading == state.loading &&
        last.duration == state.duration &&
        state.position >= last.position &&
        state.position - last.position < const Duration(seconds: 2) &&
        state.playing) {
      return;
    }
    _last = state;
    unawaited(_send('update', {
      'title': song.title,
      'artist': song.artist,
      'album': song.album,
      'duration': state.duration.inMilliseconds,
      'position': state.position.inMilliseconds,
      'playing': state.playing,
      'buffering': state.buffering || state.loading,
    }));
  }

  Future<void> _send(String method, [Map<String, Object>? data]) async {
    final revision = ++_revision;
    var ready = false;
    try {
      ready = await _channel.invokeMethod<bool>(method, data) == true;
    } on PlatformException {
      // Android may deny foreground service startup.
    } on MissingPluginException {
      // Host without a media service.
    }
    if (revision != _revision) return;
    final lost = _active && !ready && data != null;
    _active = data != null && ready;
    if (lost) {
      _last = null;
      music.pause();
    }
  }

  void _stop() {
    if (_last == null) return;
    _last = null;
    _active = false;
    unawaited(_send('stop'));
  }

  void dispose() {
    if (!identical(_owner, this)) return;
    _owner = null;
    unawaited(_subscription?.cancel());
    _channel.setMethodCallHandler(null);
    _stop();
  }
}
