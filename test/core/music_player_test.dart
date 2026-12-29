@TestOn('vm')
library;

import 'dart:async';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:my_synology_app/core/music/music_shelf.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:my_synology_app/core/music/audio_station.dart';
import 'package:my_synology_app/core/music/music_cubit.dart';
import 'package:video_player/video_player.dart';

class _Station extends AudioStation {
  _Station() : super(Dio(), 'http://127.0.0.1', 'dummy');
  @override
  Future<void> ensureReady({bool refresh = false}) async {}
  @override
  String stream(String id) => 'http://127.0.0.1/song?id=$id&_sid=dummy';
}

class _Player extends VideoPlayerController {
  _Player(this.gate) : super.networkUrl(Uri.parse('http://127.0.0.1/'));
  final Completer<void>? gate;
  bool released = false;
  @override
  Future<void> initialize() async {
    await gate?.future;
    if (!released) {
      value = const VideoPlayerValue(
          duration: Duration(seconds: 40), isInitialized: true);
    }
  }

  @override
  Future<void> play() async {
    value = value.copyWith(isPlaying: true, isCompleted: false);
  }

  @override
  Future<void> pause() async {
    value = value.copyWith(isPlaying: false);
  }

  @override
  Future<void> seekTo(Duration position) async {
    value = value.copyWith(position: position);
  }

  @override
  Future<void> dispose() async {
    released = true;
    await super.dispose();
  }
}

class _RejectedPlayer extends _Player {
  _RejectedPlayer() : super(null);
  @override
  Future<void> play() async {
    await super.play();
    throw StateError('rejected');
  }
}

void main() {
  test('本机歌单冷启动等待服务发现，停止后不打开迟到的流', () async {
    final started = Completer<void>();
    final ready = Completer<void>();
    final dio = Dio()
      ..interceptors.add(InterceptorsWrapper(onRequest: (req, handler) async {
        started.complete();
        await ready.future;
        handler.resolve(Response(requestOptions: req, data: {
          'success': true,
          'data': {
            'SYNO.AudioStation.Song': {'path': 'entry.cgi', 'maxVersion': 3},
            'SYNO.AudioStation.Stream': {'path': 'entry.cgi', 'maxVersion': 1},
          }
        }));
      }));
    addTearDown(dio.close);
    var created = 0;
    final cubit = MusicCubit(AudioStation(dio, 'http://127.0.0.1', 'dummy'),
        createPlayer: (_) {
      created++;
      return _Player(null);
    });
    addTearDown(cubit.close);
    const local = [Song('1', 'One')];
    final first = cubit.play(local, 0);
    await Future.any([started.future, first]);
    expect(started.isCompleted, isTrue);
    cubit.stop();
    ready.complete();
    await first;
    expect(created, 0);
    await cubit.play(local, 0);
    expect(cubit.state.playing, isTrue);
  });

  test('平台拒绝播放时不写入最近播放', () async {
    final cubit =
        MusicCubit(_Station(), createPlayer: (_) => _RejectedPlayer());
    addTearDown(cubit.close);
    await cubit.play(const [Song('1', 'Rejected')], 0);
    expect(cubit.state.error, isNotNull);
    expect(cubit.shelf.recent, isEmpty);
  });
  const songs = [Song('a', 'One'), Song('b', 'Two')];
  final players = <_Player>[];
  late MusicCubit music;
  Completer<void>? gate;
  setUp(() {
    players.clear();
    gate = null;
    music = MusicCubit(_Station(), createPlayer: (source) {
      expect(source.uri.host, '127.0.0.1');
      expect(source.uri.hasQuery, isFalse);
      expect(source.headers.toString(), isNot(contains('dummy')));
      final player = _Player(gate);
      players.add(player);
      return player;
    });
    addTearDown(music.close);
  });
  Future<PlayerState> playing(int index) => music.stream
      .firstWhere((s) => s.index == index && s.playing)
      .timeout(const Duration(seconds: 3));
  void complete() {
    final player = players.last;
    player.value = player.value.copyWith(isPlaying: false, isCompleted: true);
  }

  test('重复队列项移动和删除不重启当前解码器，删空停止', () async {
    await music.play(songs, 0);
    music.enqueue(songs.first, next: true);
    music.enqueue(songs.last);
    expect(music.state.queue.map((s) => s.id), ['a', 'a', 'b', 'b']);
    music.reorder(0, 3);
    expect(music.state.index, 2);
    music.reorder(3, 0);
    expect(music.state.index, 3);
    music.removeAt(1);
    expect(music.state.index, 2);
    expect(players.length, 1);
    expect(music.state.playing, isTrue);
    final next = playing(0);
    music.removeAt(2);
    await next;
    expect(music.state.song?.id, 'b');
    music.removeAt(1);
    music.removeAt(0);
    expect(music.state.song, isNull);
  });

  test('历史仅在播放成功后写入，定时暂停并清除期限', () async {
    gate = Completer<void>();
    final pending = music.play(songs, 0);
    expect(music.shelf.recent, isEmpty);
    gate!.complete();
    await pending;
    expect(music.shelf.recent.single.id, 'a');
    music.sleep(const Duration(milliseconds: 10));
    expect(music.deadline, isNotNull);
    await Future<void>.delayed(const Duration(milliseconds: 40));
    expect(music.state.playing, isFalse);
    expect(music.deadline, isNull);
  });

  test('本机资料重载、去重、按服务器及账号隔离', () async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    MusicShelf load(String host, String user) =>
        MusicShelf(() {}, prefs: prefs, server: host, user: user);
    final a = load('one', 'user');
    a.favorite(songs.first);
    a.add('夏日', songs.first);
    a.add('夏日', songs.first);
    a.setLyrics(songs.first, '[00:04]line');
    final b = load('one', 'user');
    expect(b.liked(songs.first), isTrue);
    expect(b.playlists['夏日']!.length, 1);
    expect(b.lyrics(songs.first), '[00:04]line');
    expect(load('two', 'user').favorites, isEmpty);
    expect(load('one', 'other').playlists, isEmpty);
    b.remove('夏日', songs.first);
    b.delete('夏日');
    expect(load('one', 'user').playlists, isEmpty);
  });

  test('暂停、定位、继续，自动顺序播放到末尾停止', () async {
    await music.play(songs, 0);
    expect(music.state.playing, isTrue);
    music.pause();
    expect(music.state.playing, isFalse);
    music.seek(const Duration(seconds: 23));
    expect(music.state.position.inSeconds, 23);
    music.toggle();
    expect(music.state.playing, isTrue);
    final next = playing(1);
    complete();
    await next;
    expect(players.first.released, isTrue);
    complete();
    await Future<void>.delayed(Duration.zero);
    expect(music.state.playing, isFalse);
    expect(players.length, 2);
    music.stop();
    expect(music.state.song, isNull);
  });

  test('单曲、列表循环、随机不立即重复，手动上一首', () async {
    await music.play(songs, 1);
    for (final (mode, index) in [
      (PlayMode.one, 1),
      (PlayMode.all, 0),
      (PlayMode.shuffle, 1)
    ]) {
      music.mode(mode);
      final next = playing(index);
      complete();
      await next;
    }
    music.mode(PlayMode.order);
    final prev = playing(0);
    music.skip(-1);
    await prev;
    expect(music.state.song, songs.first);
  });

  test('快速换曲时迟到的初始化不得覆盖新曲，解码失败不暴露地址，允许重试', () async {
    final slow = gate = Completer<void>();
    final first = music.play(songs, 0);
    while (players.isEmpty) {
      await Future<void>.delayed(const Duration(milliseconds: 1));
    }
    gate = null;
    await music.play(songs, 1);
    slow.complete();
    await first;
    expect(players.first.released, isTrue);
    expect(music.state.song, songs.last);
    players.last.value = players.last.value
        .copyWith(errorDescription: 'https://nas.invalid/?_sid=dummy');
    expect(music.state.error, contains('无法播放'));
    expect(music.state.error, isNot(contains('dummy')));
    final retry = playing(1);
    music.toggle();
    await retry;
    expect(music.state.error, isNull);
  });

  test('准备期间进入后台不会自动播放', () async {
    final loading = music.play(songs, 0);
    music.pause();
    await loading;
    expect(music.state.loading, isFalse);
    expect(music.state.playing, isFalse);
  });
}
