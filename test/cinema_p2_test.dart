import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:my_synology_app/core/api/synology_api.dart';
import 'package:my_synology_app/core/cinema/catalog.dart';
import 'package:my_synology_app/core/cinema/cubit.dart';
import 'package:my_synology_app/core/cinema/video_station.dart';
import 'package:my_synology_app/features/cinema/page.dart';
import 'package:my_synology_app/features/cinema/player.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _P2Station implements VideoStation {
  _P2Station({
    this.transcode = false,
    this.renderer = false,
    this.castSupported = false,
  });

  final bool transcode;
  final bool renderer;
  final bool castSupported;

  @override
  Future<bool> supports(String name) async {
    if (name == 'ControllerDevice') return castSupported;
    return true;
  }

  @override
  Future<VideoRow> info() async => {
        'support_transcode': transcode,
        'privilege': {'renderer': renderer},
      };

  @override
  Future<List<VideoRow>> libraries() async => [
        {'id': 1, 'type': 'movie', 'title': '电影库', 'visible': true},
      ];

  @override
  Future<VideoPage> list(VideoKind kind,
          {required int library, int offset = 0, int limit = 40}) async =>
      (
        rows: <VideoRow>[
          {'id': 101, 'library_id': 1, 'title': '可见电影'},
        ],
        next: 1,
        total: 1,
        more: false,
      );

  @override
  Future<List<VideoRow>> collections() async => [
        {'id': -1, 'type': 'original', 'title': ''},
        {'id': 9, 'type': 'custom', 'title': '我的精选'},
      ];

  @override
  Future<VideoPage> collectionVideos(int collectionId,
          {int offset = 0, int limit = 40}) async =>
      (
        rows: <VideoRow>[
          {'id': 101, 'type': 'movie', 'library_id': 1, 'title': '可见电影'},
          {'id': 102, 'type': 'movie', 'library_id': 99, 'title': '越权电影'},
        ],
        next: 2,
        total: 2,
        more: false,
      );

  @override
  Future<VideoRow> detail(VideoKind kind, int id) async => {
        'id': id,
        'library_id': id == 101 ? 1 : 99,
        'title': id == 101 ? '可见电影' : '越权电影',
        'additional': {
          'file': [
            {'id': 7, 'duration': 100, 'position': 50},
          ],
        },
      };

  @override
  Future<List<VideoRow>> castDevices() async => [
        {'title': 'Bedroom TV', 'type': 'dlna'},
      ];

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  for (final (local, remote, sync, expected) in [
    (99, 50, true, 0),
    (100, 50, true, 0),
    (0, 50, true, 50),
    (30, 50, true, 50),
    (70, 50, true, 70),
    (30, 50, false, 30),
    (99, 50, false, 0),
    (30, 99, true, 30),
    (30, 100, true, 30),
  ]) {
    test('续播 本机 $local% NAS $remote% 同步 $sync 从 $expected% 开始', () {
      expect(
          mergeResumePosition(
              localMs: local * 1000,
              remoteMs: remote * 1000,
              durationMs: 100000,
              useRemote: sync),
          expected * 1000);
    });
  }

  late SharedPreferences prefs;
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    prefs = await SharedPreferences.getInstance();
  });

  CinemaCubit buildCubit(_P2Station station) {
    final dio = Dio()
      ..interceptors.add(InterceptorsWrapper(
        onRequest: (r, h) => h.resolve(Response(requestOptions: r, data: {
          'success': false,
          'error': {'code': 408},
        })),
      ));
    final c = CinemaCubit(
      SynologyApi(dio),
      'https://nas.invalid',
      'sid',
      'user',
      prefs,
      () {},
      station: station,
    );
    addTearDown(c.close);
    return c;
  }

  for (final fromHome in [true, false]) {
    testWidgets('本机已完播从头播放，首页入口 $fromHome', (t) async {
      final station = _P2Station();
      final c = buildCubit(station);
      await c.discoverVideo();
      c.setSyncRemoteProgress(true);
      final row = await station.detail(VideoKind.movie, 101);
      final media = videoItem(c.videoLibraries.single, VideoKind.movie, row,
          VideoStation.files(row).single);
      // Local playback duration can differ from Video Station's metadata.
      c.progress(media, 89100, 90000);
      await t.pumpWidget(MaterialApp(
          home: BlocProvider.value(value: c, child: const CinemaPage())));
      await t.pumpAndSettle();
      if (!fromHome) {
        await t.tap(find.text('电影库').last);
        await t.pumpAndSettle();
      }
      await t.ensureVisible(find.text('可见电影').last);
      await t.tap(find.text('可见电影').last);
      await t.pumpAndSettle();
      await t.tap(find.byIcon(Icons.play_circle_fill));
      await t.pump();
      await t.pump(const Duration(milliseconds: 500));
      expect(t.widget<CinemaPlayer>(find.byType(CinemaPlayer)).startMs, 0);
    });
  }

  testWidgets('媒体库展示 Video Station 片单并过滤越权条目', (t) async {
    final c = buildCubit(_P2Station());
    await c.discoverVideo();
    await t.pumpWidget(MaterialApp(
      home: BlocProvider.value(value: c, child: const CinemaPage()),
    ));
    await t.pumpAndSettle();
    await t.tap(find.text('媒体库').last);
    await t.pumpAndSettle();
    expect(find.text('Video Station 片单与收藏'), findsOneWidget);
    expect(find.text('收藏夹'), findsOneWidget);
    expect(find.text('我的精选'), findsOneWidget);

    await t.tap(find.text('我的精选'));
    await t.pumpAndSettle();
    expect(find.text('可见电影'), findsOneWidget);
    expect(find.text('越权电影'), findsNothing);
  });

  testWidgets('设置页展示真实能力状态且远端进度开关默认关闭', (t) async {
    final c = buildCubit(_P2Station(
      transcode: true,
      renderer: false,
      castSupported: true,
    ));
    await c.discoverVideo();
    expect(c.syncRemoteProgress, isFalse);
    expect(c.videoTranscodeSupported, isTrue);
    expect(c.videoRendererAllowed, isFalse);

    await t.pumpWidget(MaterialApp(
      home: BlocProvider.value(value: c, child: const CinemaPage()),
    ));
    await t.pumpAndSettle();
    await t.tap(find.text('设置').last);
    await t.pumpAndSettle();
    expect(find.text('读取 NAS 观看进度（实验性）'), findsOneWidget);
    expect(find.text('支持（HLS 多画质）'), findsOneWidget);
    expect(find.text('当前账号未授权 (renderer)'), findsOneWidget);
    expect(find.text('可用（2 个）'), findsOneWidget);

    await t.tap(find.text('读取 NAS 观看进度（实验性）'));
    await t.pumpAndSettle();
    expect(c.syncRemoteProgress, isTrue);
  });
}
