import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import '../gallery/stream_source.dart';
import 'playback_session.dart';
import 'video_station.dart';

/// One user-requested preview. Only the editor may persist the returned JPEG.
class CinemaFrames {
  static const _channel = MethodChannel('me.linwan.synology/cinemaFrames');
  static const _timeout = Duration(seconds: 20);
  static const _closeTimeout = Duration(seconds: 5);

  static bool get supported =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  static Future<Uint8List> extract({
    required Future<bool> Function() allowed,
    required Future<VideoStream> Function() open,
  }) async {
    if (!supported) throw UnsupportedError('Android only');
    final session = PlaybackSession();
    Future<void> check() async {
      if (!await allowed().timeout(_timeout)) throw StateError('Unavailable');
    }

    try {
      Uint8List? bytes;
      try {
        await check();
        final stream = await _acquire(open(), (s) => s.close());
        session.releaseRemote = () => stream.close().timeout(_closeTimeout);
        final source =
            await _acquire(StreamSource.open(stream.url), (s) => s.close());
        session.releaseLocal = () => source.close().timeout(_closeTimeout);
        await check();
        bytes = await _channel.invokeMethod<Uint8List>('extract', {
          'port': source.uri.port,
          'key': source.headers['X-Playback-Key'],
        }).timeout(_timeout);
      } finally {
        await session.close();
      }
      if (bytes == null || bytes.isEmpty || bytes.length > 512000) {
        throw StateError('Invalid frame');
      }
      await check();
      return bytes;
    } catch (_) {
      // Never propagate authenticated URLs or native decoder diagnostics.
      throw StateError('Frame unavailable');
    }
  }

  // Future.timeout alone would orphan a stream that opens after the timeout.
  static Future<T> _acquire<T>(
      Future<T> pending, Future<void> Function(T) close) {
    var expired = false;
    return pending.then((value) async {
      if (expired) await close(value).timeout(_closeTimeout);
      return value;
    }).timeout(_timeout, onTimeout: () {
      expired = true;
      throw StateError('Open timed out');
    });
  }
}
