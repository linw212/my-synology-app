@TestOn('vm')
library;

import 'dart:async';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:my_synology_app/core/music/audio_station.dart';
import 'package:my_synology_app/core/music/music_cubit.dart';
import 'package:video_player/video_player.dart';

class _Station extends AudioStation {
  _Station() : super(Dio(), 'http://127.0.0.1', 'dummy');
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

void main() {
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
