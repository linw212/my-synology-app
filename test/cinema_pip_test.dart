import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:my_synology_app/features/cinema/player.dart';
import 'package:video_player/video_player.dart';

class _Video extends VideoPlayerController {
  _Video() : super.asset('movie');
  int releases = 0, pauses = 0;

  @override
  Future<void> initialize() async {
    value = const VideoPlayerValue(
        duration: Duration(minutes: 3),
        size: Size(1280, 720),
        isInitialized: true);
  }

  @override
  Future<void> play() async => value = value.copyWith(isPlaying: true);
  @override
  Future<void> pause() async {
    pauses++;
    value = value.copyWith(isPlaying: false);
  }

  @override
  bool isAudioTrackSupportAvailable() => false;
  @override
  Future<void> dispose() async {
    releases++;
    await super.dispose();
  }
}

void main() {
  final binding = TestWidgetsFlutterBinding.ensureInitialized();
  final messenger = binding.defaultBinaryMessenger;
  const channel = MethodChannel('me.linwan.synology/cinemaPip');
  final calls = <MethodCall>[];
  late _Video video;
  late int checks, saves, advances;
  bool supported = true;
  Future<bool> Function() enter = () async => true;
  Future<bool> Function() validate = () async => true;
  final button = find.byTooltip('画中画');

  setUp(() {
    calls.clear();
    video = _Video();
    checks = saves = advances = 0;
    supported = true;
    enter = () async => true;
    validate = () async => true;
    messenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call);
      if (call.method == 'supported') return supported;
      if (call.method == 'enter') return enter();
      throw MissingPluginException();
    });
  });

  tearDown(() {
    messenger.setMockMethodCallHandler(channel, null);
    binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
  });

  Future<void> open(WidgetTester t) async {
    await t.pumpWidget(MaterialApp(
        home: Builder(
            builder: (context) => TextButton(
                onPressed: () =>
                    Navigator.of(context).push(MaterialPageRoute<void>(
                        builder: (_) => CinemaPlayer(
                            title: 'private title',
                            url: '',
                            startMs: 0,
                            createController: () => video,
                            onProgress: (_, __) => saves++,
                            onNext: () => advances++,
                            revalidate: () {
                              checks++;
                              return validate();
                            }))),
                child: const Text('open')))));
    await t.tap(find.text('open'));
    await t.pumpAndSettle();
  }

  Future<void> exitPip() => messenger.handlePlatformMessage(channel.name,
      channel.codec.encodeMethodCall(const MethodCall('exit')), (_) {});

  testWidgets('不支持画中画时隐藏按钮，普通切后台仍暂停', (t) async {
    supported = false;
    await open(t);
    expect(button, findsNothing);
    binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    await t.pump();
    expect(video.value.isPlaying, isFalse);
    expect(calls.map((c) => c.method), kIsWeb ? isEmpty : ['supported']);
    await t.pumpWidget(const SizedBox());
  });
  if (kIsWeb) return;

  for (final count in [2, 4]) {
    testWidgets('连续打开 $count 集，旧播放器销毁后只有最后一集处理画中画退出', (t) async {
      final videos = List.generate(count, (_) => _Video());
      final players = [
        for (final controller in videos)
          CinemaPlayer(
              key: ObjectKey(controller),
              title: 'episode',
              url: '',
              startMs: 0,
              createController: () => controller,
              onProgress: (_, __) {}),
      ];
      Future<void> show(List<Widget> children) async {
        await t.pumpWidget(MaterialApp(home: Stack(children: children)));
        await t.pump();
      }

      for (var i = 1; i <= count; i++) {
        await show(players.take(i).toList());
      }
      await show([players.last]);
      expect(videos.take(count - 1).every((v) => v.releases == 1), isTrue);
      await t.tap(button);
      await t.pumpAndSettle();
      final last = videos.last;
      final before = last.pauses;
      await exitPip();
      await t.pump();
      expect(last.pauses, before + 1);
      expect(last.value.isPlaying, isFalse);
      await t.pumpWidget(const SizedBox());
      expect(last.releases, 1);
      final after = last.pauses;
      await exitPip();
      await t.pump();
      expect(last.pauses, after);
    });
  }

  testWidgets('仅手动请求，系统只收到宽高比，小窗不显示标题与控制栏且不连播', (t) async {
    await open(t);
    expect(calls.map((c) => c.method), ['supported']);
    await t.tap(button);
    await t.pumpAndSettle();
    expect(calls.last.method, 'enter');
    expect(calls.last.arguments, 16 / 9);
    binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    t.view.physicalSize = const Size(240, 135);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pump();
    expect(find.text('private title'), findsNothing);
    expect(find.byType(Slider), findsNothing);
    expect(find.byType(VideoPlayer), findsOneWidget);
    expect(video.value.isPlaying, isTrue);
    final before = saves;
    await t.pump(const Duration(seconds: 10));
    expect(saves, greaterThan(before));
    video.value = video.value.copyWith(
        isCompleted: true, isPlaying: false, position: video.value.duration);
    await t.pump(const Duration(seconds: 6));
    expect(advances, 0);
    await t.pumpWidget(const SizedBox());
  });

  testWidgets('展开后先停播并隐藏视频，撤权后退出播放器', (t) async {
    final allowed = Completer<bool>();
    validate = () => allowed.future;
    await open(t);
    await t.tap(button);
    await t.pumpAndSettle();
    binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    await exitPip();
    await t.pump();
    expect(video.value.isPlaying, isFalse);
    expect(find.byType(VideoPlayer), findsNothing);
    binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await t.pump();
    expect(checks, 1);
    expect(find.byType(VideoPlayer), findsNothing);
    allowed.complete(false);
    await t.pumpAndSettle();
    expect(find.byType(CinemaPlayer), findsNothing);
    expect(video.releases, 1);
  });

  testWidgets('先恢复前台后收到退出事件，权限只验证一次且不自动续播', (t) async {
    await open(t);
    await t.tap(button);
    await t.pumpAndSettle();
    binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await exitPip();
    await t.pumpAndSettle();
    expect(checks, 1);
    expect(video.value.isPlaying, isFalse);
    expect(find.byIcon(Icons.play_arrow_rounded), findsOneWidget);
    await t.pumpWidget(const SizedBox());
  });

  for (final earlyExit in [true, false]) {
    testWidgets('关窗或锁屏即释放，会话仅关闭一次，退出事件在前 $earlyExit', (t) async {
      await open(t);
      await t.tap(button);
      await t.pumpAndSettle();
      binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      if (earlyExit) await exitPip();
      binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      if (!earlyExit) await exitPip();
      await t.pump();
      expect(video.value.isPlaying, isFalse);
      expect(video.releases, 1);
      expect(saves, greaterThan(0));
      binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await t.pumpAndSettle();
      expect(find.byType(CinemaPlayer), findsNothing);
      expect(video.releases, 1);
    });
  }

  testWidgets('系统拒绝时恢复控制栏，下一次失焦会暂停', (t) async {
    enter = () async => throw PlatformException(code: 'denied');
    await open(t);
    await t.tap(button);
    await t.pumpAndSettle();
    expect(find.byType(Slider), findsOneWidget);
    binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    await t.pump();
    expect(video.value.isPlaying, isFalse);
    await t.pumpWidget(const SizedBox());
  });

  testWidgets('失焦后未收到系统确认会暂停，迟到的确认不能恢复播放', (t) async {
    final pending = Completer<bool>();
    enter = () => pending.future;
    await open(t);
    await t.tap(button);
    await t.pump();
    binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    await t.pump(const Duration(seconds: 5));
    pending.complete(true);
    await t.pump();
    expect(video.value.isPlaying, isFalse);
    expect(find.byType(VideoPlayer), findsNothing);
    await t.pumpWidget(const SizedBox());
  });
}
