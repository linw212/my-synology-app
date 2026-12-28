import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:my_synology_app/features/cinema/player.dart';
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

void main() {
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

  testWidgets('end advances once after closing current route', (tester) async {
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
    expect(advances, 1);
  });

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
}
