import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:my_synology_app/core/music/audio_station.dart';
import 'package:my_synology_app/core/music/media_bridge.dart';
import 'package:my_synology_app/core/music/music_cubit.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

class _Music extends Cubit<PlayerState> implements MusicCubit {
  _Music() : super(const PlayerState());
  final commands = <Object>[];
  @override
  void toggle() => commands.add('toggle');
  @override
  void pause() => commands.add('pause');
  @override
  void seek(Duration position) => commands.add(position);
  @override
  void skip(int step, {bool automatic = false}) => commands.add(step);
  @override
  void stop() => emit(const PlayerState());
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  final messenger =
      TestWidgetsFlutterBinding.ensureInitialized().defaultBinaryMessenger;
  const channel = MethodChannel('me.linwan.synology/music');
  Future<void> send(String method, [int? position]) async {
    await messenger.handlePlatformMessage(channel.name,
        channel.codec.encodeMethodCall(MethodCall(method, position)), (_) {});
  }

  const songs = [Song('secret', 'Song', artist: 'Artist')];
  const playing =
      PlayerState(queue: songs, playing: true, duration: Duration(seconds: 60));
  late _Music music;
  late MediaBridge bridge;
  final calls = <MethodCall>[];
  setUp(() {
    calls.clear();
    messenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call);
      return true;
    });
    music = _Music();
    bridge = MediaBridge(music);
    addTearDown(() async {
      bridge.dispose();
      await music.close();
      messenger.setMockMethodCallHandler(channel, null);
    });
  });
  if (kIsWeb) {
    test('Web 保持前台播放，不注册 Android 媒体服务', () async {
      music.emit(playing);
      await Future<void>.delayed(Duration.zero);
      expect(bridge.active, isFalse);
      expect(calls, isEmpty);
    });
    return;
  }

  test('系统命令复用队列并避免重复播放切成暂停', () async {
    music.emit(playing);
    await Future<void>.delayed(Duration.zero);
    await send('play');
    await send('pause');
    await send('previous');
    await send('next');
    await send('seek', 4200);
    music.emit(const PlayerState(queue: songs));
    await send('play');
    expect(music.commands,
        ['pause', -1, 1, const Duration(milliseconds: 4200), 'toggle']);
  });
  test('服务确认后才允许后台播放，停止清空系统媒体信息', () async {
    expect(bridge.active, isFalse);
    music.emit(playing);
    await Future<void>.delayed(Duration.zero);
    expect(bridge.active, isTrue);
    expect(calls.last.arguments['title'], 'Song');
    expect(calls.last.arguments.toString(), isNot(contains('secret')));
    await send('stop');
    await Future<void>.delayed(Duration.zero);
    expect(bridge.active, isFalse);
    expect(calls.last.method, 'stop');
  });
  test('系统服务更新失败时暂停并停止同步', () async {
    music.emit(playing);
    await Future<void>.delayed(Duration.zero);
    expect(bridge.active, isTrue);
    messenger.setMockMethodCallHandler(channel, (_) async => false);
    music.emit(const PlayerState(
        queue: songs, playing: true, position: Duration(seconds: 4)));
    await Future<void>.delayed(Duration.zero);
    expect(music.commands, ['pause']);
    expect(bridge.active, isFalse);
  });
  test('服务启动失败时仍需在后台暂停', () async {
    messenger.setMockMethodCallHandler(
        channel, (_) async => throw PlatformException(code: 'denied'));
    music.emit(playing);
    await Future<void>.delayed(Duration.zero);
    expect(bridge.active, isFalse);
  });
  test('服务中断后暂停并避免因暂停事件重新启动服务', () async {
    music.emit(playing);
    await Future<void>.delayed(Duration.zero);
    await send('unavailable');
    expect(music.commands, ['pause']);
    music.emit(const PlayerState(queue: songs));
    await Future<void>.delayed(Duration.zero);
    expect(bridge.active, isFalse);
    expect(calls, hasLength(1));
  });
  test('退出时清空系统播放状态，迟到的服务确认无效', () async {
    final startup = Completer<bool>();
    messenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call);
      return call.method == 'update' ? startup.future : false;
    });
    music.emit(playing);
    await Future<void>.delayed(Duration.zero);
    expect(bridge.active, isFalse);
    bridge.dispose();
    startup.complete(true);
    await Future<void>.delayed(Duration.zero);
    expect(bridge.active, isFalse);
    expect(calls.last.method, 'stop');
  });
}
