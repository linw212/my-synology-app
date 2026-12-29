import 'dart:async';
import 'dart:math';
import 'dart:typed_data';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:video_player/video_player.dart';
import '../api/nas_connection.dart';
import '../gallery/stream_source.dart';
import '../utils/session_error_helper.dart';
import 'audio_station.dart';
import 'music_shelf.dart';
import 'media_bridge.dart';
import 'package:shared_preferences/shared_preferences.dart';

class LibraryState {
  const LibraryState(
      {this.items = const [],
      this.offset = 0,
      this.more = false,
      this.loading = false,
      this.error});
  final List<Song> items;
  final int offset;
  final bool more, loading;
  final String? error;
}

class LibraryCubit extends Cubit<LibraryState> {
  LibraryCubit(this.station, this.expired) : super(const LibraryState());
  final AudioStation station;
  final void Function() expired;

  bool _lastWasMore = false;

  Future<void> retry() => load(more: _lastWasMore);

  Future<void> load({bool more = false}) async {
    if (isClosed || state.loading || (more && !state.more)) return;
    _lastWasMore = more;
    final last = state;
    emit(LibraryState(
        items: last.items,
        loading: true,
        offset: last.offset,
        more: last.more));
    try {
      final page = await station.songs(more ? last.offset : 0);
      if (isClosed) return;
      final byId = {
        for (final song in [...(more ? last.items : <Song>[]), ...page.items])
          song.id: song
      };
      emit(LibraryState(
          items: List.unmodifiable(byId.values),
          offset: page.offset,
          more: page.more && (!more || byId.length > last.items.length)));
    } catch (e) {
      if (isClosed) return;
      emit(LibraryState(
          items: last.items,
          offset: last.offset,
          more: last.more,
          error: SynologyErrorHelper.message(e)));
      if (SynologyErrorHelper.isSessionExpired(e)) expired();
    }
  }
}

enum PlayMode { order, all, one, shuffle }

class PlayerState {
  const PlayerState(
      {this.queue = const [],
      this.entryIds = const [],
      this.index = 0,
      this.mode = PlayMode.order,
      this.loading = false,
      this.playing = false,
      this.buffering = false,
      this.position = Duration.zero,
      this.duration = Duration.zero,
      this.error,
      this.art});
  final List<Song> queue;
  final List<int> entryIds;
  final int index;
  final PlayMode mode;
  final bool loading, playing, buffering;
  final Duration position, duration;
  final String? error;
  final Uint8List? art;
  Song? get song => queue.isEmpty ? null : queue[index];

  PlayerState update(
          {VideoPlayerValue? value,
          List<Song>? queue,
          List<int>? entryIds,
          int? index,
          PlayMode? mode,
          Uint8List? art,
          String? failure}) =>
      PlayerState(
          queue: queue ?? this.queue,
          entryIds: entryIds ?? this.entryIds,
          index: index ?? this.index,
          mode: mode ?? this.mode,
          art: art ?? this.art,
          loading: failure == null && value == null && loading,
          playing: failure == null && (value?.isPlaying ?? playing),
          buffering: failure == null && (value?.isBuffering ?? buffering),
          duration: value?.duration ?? duration,
          position: value?.position ?? position,
          error: failure ?? error);
}

/// Owns exactly one decoder. All asynchronous callbacks are scoped to a track.
class MusicCubit extends Cubit<PlayerState> {
  MusicCubit(this.station,
      {bool enableMedia = false,
      SharedPreferences? prefs,
      String? server,
      String? user,
      VideoPlayerController Function(StreamSource)? createPlayer})
      : _create = createPlayer ?? _native,
        super(const PlayerState()) {
    shelf = MusicShelf(_refresh, prefs: prefs, server: server, user: user);
    _bridge = enableMedia ? MediaBridge(this) : null;
  }
  late final MusicShelf shelf;
  late final MediaBridge? _bridge;
  bool get backgroundActive => _bridge?.active ?? false;
  int _serial = 0;
  Timer? _timer;
  DateTime? _deadline;
  DateTime? get deadline => _deadline;
  void _refresh() {
    if (!isClosed) emit(state.update());
  }

  void sleep(Duration? duration) {
    _timer?.cancel();
    _deadline = duration == null ? null : DateTime.now().add(duration);
    if (duration != null) {
      _timer = Timer(duration, () {
        _deadline = null;
        pause();
        _refresh();
      });
    }
    _refresh();
  }

  void _edit(List<Song> queue, List<int> ids, int index) {
    emit(state.update(
        queue: List.unmodifiable(queue),
        entryIds: List.unmodifiable(ids),
        index: index));
  }

  void enqueue(Song song, {bool next = false}) {
    if (state.queue.isEmpty) {
      unawaited(play([song], 0));
      return;
    }
    final at = next ? state.index + 1 : state.queue.length;
    _edit([...state.queue]..insert(at, song),
        [...state.entryIds]..insert(at, ++_serial), state.index);
  }

  void reorder(int from, int to) {
    final ids = [...state.entryIds];
    if (from < 0 || from >= ids.length || to < 0 || to > ids.length) return;
    final current = ids[state.index];
    final songs = [...state.queue];
    if (to > from) to--;
    ids.insert(to, ids.removeAt(from));
    songs.insert(to, songs.removeAt(from));
    _edit(songs, ids, ids.indexOf(current));
  }

  void removeAt(int at) {
    if (at < 0 || at >= state.queue.length) return;
    final songs = [...state.queue]..removeAt(at);
    final ids = [...state.entryIds]..removeAt(at);
    if (songs.isEmpty) {
      stop();
    } else if (at == state.index) {
      unawaited(_start(songs, at % songs.length, ids));
    } else {
      _edit(songs, ids, state.index - (at < state.index ? 1 : 0));
    }
  }

  final AudioStation station;
  final VideoPlayerController Function(StreamSource) _create;
  static VideoPlayerController _native(StreamSource source) =>
      VideoPlayerController.networkUrl(source.uri,
          httpHeaders: source.headers,
          videoPlayerOptions:
              VideoPlayerOptions(allowBackgroundPlayback: true));
  VideoPlayerController? _player;
  StreamSource? _source;
  int _revision = 0;
  bool _paused = false;
  bool _current(int number) => !isClosed && number == _revision;

  Future<void> _release() async {
    final player = _player;
    final source = _source;
    _player = null;
    _source = null;
    try {
      await source?.close();
    } catch (_) {}
    try {
      await player?.dispose();
    } catch (_) {}
  }

  void _fail(int revision, Object error) {
    if (!_current(revision)) return;
    final hint = _source?.error;
    ++_revision;
    emit(state.update(
        failure: hint ??
            (error is TimeoutException || error is NasNotice
                ? SynologyErrorHelper.message(error)
                : '无法播放，请检查 Audio Station 权限、连接或音频格式')));
    unawaited(_release());
  }

  Future<void> play(List<Song> songs, int index) => _start(
      songs,
      index,
      identical(songs, state.queue)
          ? state.entryIds
          : List.generate(songs.length, (_) => ++_serial));

  Future<void> _start(List<Song> songs, int index, List<int> ids) async {
    if (isClosed || index < 0 || index >= songs.length) return;
    final rev = ++_revision;
    _paused = false;
    final song = songs[index];
    emit(PlayerState(
        entryIds: List.unmodifiable(ids),
        queue: identical(songs, state.queue) ? songs : List.unmodifiable(songs),
        index: index,
        mode: state.mode,
        loading: true));
    await _release();
    if (!_current(rev)) return;
    try {
      await station.ensureReady();
      if (!_current(rev)) return;
      final url = station.stream(song.id);
      unawaited(station.cover(song.id).then((art) {
        if (_current(rev) && art != null) emit(state.update(art: art));
      }));
      final source = await StreamSource.open(url);
      if (!_current(rev)) {
        await source.close();
        return;
      }
      _source = source;
      final player = _player = _create(source);
      await player.initialize().timeout(const Duration(seconds: 30));
      if (!_current(rev)) return;
      bool ended = false;
      void changed() {
        if (!_current(rev)) return;
        final value = player.value;
        if (value.hasError) {
          _fail(rev, StateError('decoder'));
          return;
        }
        emit(state.update(value: value));
        if (!value.isCompleted) {
          ended = false;
          return;
        }
        if (ended || _paused) return;
        ended = true;
        scheduleMicrotask(() {
          if (_current(rev) && !_paused) skip(1, automatic: true);
        });
      }

      player.addListener(changed);
      changed();
      if (!_paused && _current(rev)) await _resume(player);
    } catch (e) {
      _fail(rev, e);
    }
  }

  void mode(PlayMode mode) => emit(state.update(mode: mode));

  void skip(int step, {bool automatic = false}) {
    final count = state.queue.length;
    if (count == 0) return;
    int next = state.index + step;
    if (automatic && state.mode == PlayMode.one) {
      next = state.index;
    } else if (state.mode == PlayMode.shuffle && count > 1) {
      next = state.index + 1 + Random().nextInt(count - 1);
    } else if (automatic && state.mode == PlayMode.order && next >= count) {
      return;
    }
    unawaited(play(state.queue, next % count));
  }

  Future<void> _command(
      Future<void> Function(VideoPlayerController) run) async {
    final rev = _revision;
    final player = _player;
    if (player == null || !player.value.isInitialized) return;
    try {
      await run(player);
    } catch (e) {
      _fail(rev, e);
    }
  }

  int? _recordedRevision;
  Future<void> _resume(VideoPlayerController player) async {
    final rev = _revision;
    // video_player signals isPlaying before the platform accepts play().
    await player.play();
    if (_current(rev) && player.value.isPlaying && _recordedRevision != rev) {
      _recordedRevision = rev;
      shelf.remember(state.song!);
    }
  }

  void pause() {
    _paused = true;
    unawaited(_command((player) => player.pause()));
  }

  void toggle() {
    if (state.loading) return;
    if (state.error != null || _player?.value.isCompleted == true) {
      unawaited(play(state.queue, state.index));
    } else if (state.playing) {
      pause();
    } else {
      _paused = false;
      unawaited(_command(_resume));
    }
  }

  void seek(Duration position) =>
      unawaited(_command((player) => player.seekTo(position)));
  void stop() {
    _timer?.cancel();
    _deadline = null;
    ++_revision;
    emit(const PlayerState());
    unawaited(_release());
  }

  @override
  Future<void> close() async {
    ++_revision;
    _timer?.cancel();
    _bridge?.dispose();
    station.close();
    await _release();
    await super.close();
  }
}
