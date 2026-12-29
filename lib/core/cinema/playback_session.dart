/// A single playback attempt owns the decoder, local relay and NAS stream.
class PlaybackSession {
  Future<void> Function()? releasePlayer, releaseLocal, releaseRemote;
  Future<void>? _closing;

  Future<void> close() => _closing ??= _release();

  Future<void> _release() async {
    for (final release in [releasePlayer, releaseLocal, releaseRemote]) {
      try {
        await release?.call();
      } catch (_) {
        // Cleanup must continue. Transport errors can contain session URLs.
      }
    }
  }
}
