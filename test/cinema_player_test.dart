import 'dart:async';
import 'dart:typed_data';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:my_synology_app/features/cinema/player.dart';
import 'package:my_synology_app/core/cinema/video_station.dart';
import 'package:video_player/video_player.dart';

class _Video extends VideoPlayerController {
  _Video() : super.asset('movie');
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
  Future<void> pause() async => value = value.copyWith(isPlaying: false);
  @override
  Future<void> seekTo(Duration position) async =>
      value = value.copyWith(position: position);
  @override
  Future<void> setPlaybackSpeed(double speed) async =>
      value = value.copyWith(playbackSpeed: speed);
  @override
  bool isAudioTrackSupportAvailable() => false;
}

class _AudioVideo extends _Video {
  String selected = 'a';
  @override
  bool isAudioTrackSupportAvailable() => true;
  @override
  Future<List<VideoAudioTrack>> getAudioTracks() async => [
        for (final id in ['a', 'b'])
          VideoAudioTrack(
              id: id, label: 'audio-$id', isSelected: id == selected)
      ];
  @override
  Future<void> selectAudioTrack(String trackId) async {
    selected = trackId;
  }
}

class _LateStream extends Fake implements VideoStream {
  int closes = 0;
  @override
  Future<void> close() async {
    closes++;
  }
}

void main() {
  testWidgets('首次短播按系统返回，路由返回时已经保存最新进度', (t) async {
    final video = _Video();
    int saved = 0, observed = -1;
    await t.pumpWidget(MaterialApp(
        home: Builder(
            builder: (context) => TextButton(
                onPressed: () async {
                  await Navigator.of(context).push(MaterialPageRoute<void>(
                      builder: (_) => CinemaPlayer(
                          title: 'short',
                          url: '',
                          startMs: 0,
                          createController: () => video,
                          onProgress: (ms, _) => saved = ms)));
                  observed = saved;
                },
                child: const Text('open')))));
    await t.tap(find.text('open'));
    await t.pumpAndSettle();
    video.value = video.value.copyWith(position: const Duration(seconds: 4));
    await t.binding.handlePopRoute();
    await t.pumpAndSettle();
    expect(observed, 4000);
  });

  testWidgets('快速退出后迟到的开流响应只释放一次', (t) async {
    final request = Completer<VideoStream>();
    final remote = _LateStream();
    await t.pumpWidget(MaterialApp(
        home: CinemaPlayer(
            title: 'sample',
            openStream: () => request.future,
            startMs: 0,
            onProgress: (_, __) {})));
    await t.pumpWidget(const SizedBox.shrink());
    request.complete(remote);
    await t.pumpAndSettle();
    expect(remote.closes, 1);
  });

  testWidgets('连续十次切集不重复触发，模拟播放二十分钟持续保存进度', (t) async {
    var switches = 0;
    var saves = 0;
    for (var i = 0; i < 10; i++) {
      final video = _Video();
      await t.pumpWidget(MaterialApp(
          home: Builder(
              builder: (context) => TextButton(
                  onPressed: () => Navigator.of(context).push(
                      MaterialPageRoute<void>(
                          builder: (_) => CinemaPlayer(
                              title: 'episode $i',
                              url: '',
                              startMs: 0,
                              createController: () => video,
                              onProgress: (_, __) => saves++,
                              nextTitle: 'next',
                              onNext: () => switches++))),
                  child: const Text('open')))));
      await t.tap(find.text('open'));
      await t.pumpAndSettle();
      final before = saves;
      for (var seconds = 10; seconds <= 120; seconds += 10) {
        video.value =
            video.value.copyWith(position: Duration(seconds: seconds));
        await t.pump(const Duration(seconds: 10));
      }
      expect(saves - before, greaterThanOrEqualTo(12));
      video.value = video.value.copyWith(
          isCompleted: true, isPlaying: false, position: video.value.duration);
      await t.pump();
      await t.pump(const Duration(seconds: 6));
      await t.pumpAndSettle();
      expect(switches, i + 1);
    }
  });

  testWidgets('只用播放器返回的轨道 ID 切换音轨', (t) async {
    final video = _AudioVideo();
    await t.pumpWidget(MaterialApp(
        home: CinemaPlayer(
            title: 'Movie',
            url: '',
            startMs: 0,
            onProgress: (_, __) {},
            createController: () => video)));
    await t.pumpAndSettle();
    await t.tap(find.byIcon(Icons.audiotrack));
    await t.pumpAndSettle();
    await t.tap(find.widgetWithText(CheckedPopupMenuItem<String>, 'audio-b'));
    await t.pumpAndSettle();
    expect(video.selected, 'b');
    await t.pumpWidget(const SizedBox());
  });
  test('UTF8 SRT and WebVTT, malformed subtitles do not abort video', () {
    for (final text in [
      '\ufeff1\r\n00:00:01,250 --> 00:00:02,500\r\n你好',
      'WEBVTT\n\n00:01.250 --> 00:02.500\n你好',
    ]) {
      final cue = cinemaCaptions(utf8.encode(text))!.captions.single;
      expect(cue.text, '你好');
      expect(cue.start.inMilliseconds, 1250);
    }
    expect(cinemaCaptions([255]), isNull);
    expect(cinemaCaptions(utf8.encode('not a caption')), isNull);
  });

  testWidgets('远端字幕按需下载，关闭后忽略迟到响应', (t) async {
    final video = _Video();
    final pending = Completer<Uint8List>();
    var reads = 0;
    await t.pumpWidget(MaterialApp(
        home: CinemaPlayer(
            title: 'Movie',
            url: '',
            startMs: 0,
            onProgress: (_, __) {},
            createController: () => video,
            listSubtitles: () async => {7: '中文'},
            readSubtitle: (id) {
              reads++;
              return pending.future;
            })));
    await t.pumpAndSettle();
    expect(reads, 0);
    await t.tap(find.byIcon(Icons.closed_caption_outlined));
    await t.pumpAndSettle();
    await t.tap(find.widgetWithText(CheckedPopupMenuItem<int>, '中文'));
    await t.pumpAndSettle();
    expect(reads, 1);
    await t.tap(find.byIcon(Icons.closed_caption));
    await t.pumpAndSettle();
    await t.tap(find.widgetWithText(CheckedPopupMenuItem<int>, '关闭字幕'));
    await t.pumpAndSettle();
    pending.complete(Uint8List(0));
    await t.pumpAndSettle();
    expect(find.byIcon(Icons.closed_caption_outlined), findsOneWidget);
    expect(video.value.isPlaying, true);
    await t.pumpWidget(const SizedBox());
  });
  testWidgets('resume, lock, seek, speed, lifecycle and progress',
      (tester) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final video = _Video();
    final saved = <(int, int)>[];
    await tester.pumpWidget(MaterialApp(
        home: CinemaPlayer(
            title: 'Movie',
            url: '',
            startMs: 30000,
            createController: () => video,
            onProgress: (p, d) => saved.add((p, d)))));
    await tester.pump();
    for (final text in ['00:30', '03:00', '1×']) {
      final label = tester.widget<Text>(find.text(text));
      expect(
          label.style?.color ??
              DefaultTextStyle.of(tester.element(find.text(text))).style.color,
          Colors.white);
    }
    await tester.tap(find.byIcon(Icons.pause_rounded));
    await tester.pump();
    expect(saved.last, (30000, 180000));
    await tester.tap(find.byIcon(Icons.play_arrow_rounded));
    await tester.pump();
    expect(video.value.position.inSeconds, 30);
    expect(video.value.isPlaying, isTrue);
    await tester.tap(find.byIcon(Icons.lock_open_rounded));
    await tester.pump();
    expect(find.byType(Slider), findsNothing);
    await tester.tap(find.byIcon(Icons.lock_rounded));
    await tester.pump();
    await tester.tap(find.byIcon(Icons.forward_10_rounded));
    await tester.pump();
    expect(video.value.position.inSeconds, 40);
    await tester.tap(find.text('1×'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('1.5×'));
    await tester.pumpAndSettle();
    expect(video.value.playbackSpeed, 1.5);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    await tester.pump();
    expect(video.value.isPlaying, isFalse);
    expect(saved.last, (40000, 180000));
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpWidget(const SizedBox());
  });

  for (final auto in [true, false]) {
    testWidgets('end advances only if enabled ($auto)', (tester) async {
      final video = _Video();
      int advances = 0;
      await tester.pumpWidget(MaterialApp(
          home: Builder(
              builder: (context) => TextButton(
                  onPressed: () =>
                      Navigator.of(context).push(MaterialPageRoute<void>(
                          builder: (_) => CinemaPlayer(
                              title: 'Movie',
                              url: '',
                              startMs: 0,
                              createController: () => video,
                              onProgress: (_, __) {},
                              autoNext: auto,
                              nextTitle: 'Second',
                              onNext: () {
                                expectSync(
                                    Navigator.of(context).canPop(), isFalse);
                                advances++;
                              }))),
                  child: const Text('Play')))));
      await tester.tap(find.text('Play'));
      await tester.pumpAndSettle();
      video.value = video.value.copyWith(
          isCompleted: true, isPlaying: false, position: video.value.duration);
      await tester.pump();
      await tester.pump(const Duration(seconds: 6));
      await tester.pumpAndSettle();
      expect(advances, auto ? 1 : 0);
      if (!auto) {
        await tester.tap(find.byTooltip('Second'));
        await tester.pumpAndSettle();
        expect(advances, 1);
      }
    });
  }

  testWidgets('suspend reporting and remove playback after revoked access',
      (tester) async {
    final video = _Video();
    int saves = 0;
    int checks = 0;
    await tester.pumpWidget(MaterialApp(
        home: Builder(
            builder: (context) => TextButton(
                onPressed: () =>
                    Navigator.of(context).push(MaterialPageRoute<void>(
                        builder: (_) => CinemaPlayer(
                            title: 'Movie',
                            url: '',
                            startMs: 0,
                            createController: () => video,
                            onProgress: (_, __) => saves++,
                            revalidate: () async {
                              checks++;
                              return false;
                            }))),
                child: const Text('Play')))));
    await tester.tap(find.text('Play'));
    await tester.pumpAndSettle();
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    await tester.pump();
    expect(find.byType(VideoPlayer), findsNothing);
    final before = saves;
    await tester.pump(const Duration(seconds: 12));
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpAndSettle();
    expect(checks, 1);
    expect(find.byType(CinemaPlayer), findsNothing);
    expect(saves, before);
  });
  testWidgets('重试前重新验证权限', (t) async {
    int attempts = 0, checks = 0;
    await t.pumpWidget(MaterialApp(
        home: Builder(
            builder: (context) => TextButton(
                onPressed: () => Navigator.push(
                    context,
                    MaterialPageRoute<void>(
                        builder: (_) => CinemaPlayer(
                            title: 'Test',
                            url: '',
                            startMs: 0,
                            onProgress: (_, __) {},
                            createController: () {
                              attempts++;
                              throw StateError('error');
                            },
                            revalidate: () async {
                              checks++;
                              return false;
                            }))),
                child: const Text('Play')))));
    await t.tap(find.text('Play'));
    await t.pumpAndSettle();
    await t.tap(find.text('重试'));
    await t.pumpAndSettle();
    expect(checks, 1);
    expect(attempts, 1);
  });

  testWidgets('画质切换保存进度并重新开流，转码失败自动回退原画', (t) async {
    final opened = <VideoQuality>[];
    final saved = <int>[];
    var failHlsOnce = true;
    await t.pumpWidget(MaterialApp(
      home: CinemaPlayer(
        title: 'Quality Movie',
        startMs: 15000,
        qualities: VideoQuality.values,
        openQuality: (q) async {
          opened.add(q);
          if (q != VideoQuality.raw && failHlsOnce) {
            failHlsOnce = false;
            throw const VideoStationError('Streaming.open', 421);
          }
          return VideoStream.direct('https://nas.invalid/test');
        },
        createController: () => _Video(),
        onProgress: (ms, _) => saved.add(ms),
      ),
    ));
    await t.pumpAndSettle();
    expect(find.text('原画'), findsOneWidget);
    expect(find.byTooltip('投屏'), findsNothing);
    // Open quality menu and select Medium; openQuality fails once so it falls back to raw
    await t.tap(find.text('原画'));
    await t.pumpAndSettle();
    await t.tap(find.widgetWithText(CheckedPopupMenuItem<VideoQuality>, '标清'));
    await t.pumpAndSettle();
    expect(opened, [VideoQuality.raw, VideoQuality.medium, VideoQuality.raw]);
    expect(saved, isNotEmpty);
    expect(find.text('该片源不支持服务端转码，已切回原画'), findsOneWidget);
    expect(find.text('原画'), findsOneWidget);
    await t.pumpWidget(const SizedBox());
  });

  testWidgets('仅提供投屏回调时显示投屏按钮并展示设备列表或空态', (t) async {
    var devices = <VideoRow>[];
    await t.pumpWidget(MaterialApp(
      home: CinemaPlayer(
        title: 'Cast Movie',
        url: '',
        startMs: 0,
        createController: () => _Video(),
        onProgress: (_, __) {},
        listCastDevices: () async => devices,
      ),
    ));
    await t.pumpAndSettle();
    await t.tap(find.byTooltip('投屏'));
    await t.pumpAndSettle();
    expect(find.text('未发现可用的局域网投屏设备'), findsOneWidget);
    await t.tap(find.byType(CloseButton));
    await t.pumpAndSettle();

    devices = [
      {'title': 'Living Room TV', 'type': 'dlna'},
    ];
    await t.tap(find.byTooltip('投屏'));
    await t.pumpAndSettle();
    expect(find.text('Living Room TV'), findsOneWidget);
    expect(find.text('dlna'), findsOneWidget);
    await t.pumpWidget(const SizedBox());
  });
}
