import 'dart:async';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:my_synology_app/core/api/synology_api.dart';
import 'package:my_synology_app/core/cinema/catalog.dart';
import 'package:my_synology_app/core/cinema/cubit.dart';
import 'package:my_synology_app/core/cinema/video_station.dart';
import 'package:my_synology_app/features/cinema/page.dart';

class Station implements VideoStation {
  final calls = <int>[];
  final queries = <String>[];
  final slow = Completer<VideoPage>();
  @override
  Future<VideoPage> search(VideoKind kind, String title,
      {int offset = 0, int limit = 40}) async {
    if (kind != VideoKind.movie) {
      return (rows: <VideoRow>[], next: 0, more: false, total: 0);
    }
    queries.add(title);
    if (title == '旧') return slow.future;
    return (
      rows: <VideoRow>[
        {'id': 5},
        {'id': 9, 'library_id': 99, 'title': '不可见'}
      ],
      next: 2,
      more: false,
      total: 2
    );
  }

  @override
  Future<List<VideoRow>> episodes(int show) async => [
        for (final n in [1, 2])
          {
            'id': n,
            'tvshow_id': show,
            'season': n,
            'episode': 1,
            'title': '章节$n'
          }
      ];

  Completer<List<VideoRow>>? pending;
  int? error;
  @override
  Future<bool> supports(String name) async => true;
  @override
  Future<List<VideoRow>> libraries() async {
    if (error != null) throw VideoStationError('Library.list', error);
    if (pending != null) return pending!.future;
    return [
      for (var i = 0; i < 7; i++)
        {
          'id': i % 4,
          'type': i < 4
              ? 'movie'
              : i == 6
                  ? 'home_video'
                  : 'tvshow',
          'title': '库$i',
          'visible': true
        }
    ];
  }

  @override
  Future<VideoPage> list(VideoKind kind,
      {required int library, int offset = 0, int limit = 40}) async {
    calls.add(library);
    return (
      rows: <VideoRow>[
        {
          'id': 5,
          'library_id': library,
          'title': '远山',
          'original_available': '2024'
        }
      ],
      total: 1,
      next: 1,
      more: false
    );
  }

  @override
  Future<VideoRow> detail(VideoKind kind, int id) async => {
        'id': id,
        if (kind == VideoKind.episode) ...{
          'tvshow_id': 5,
          'season': 2,
          'episode': 1
        },
        'library_id': 0,
        'title': '远山',
        'additional': {
          'file': [
            {
              'id': 88,
              'filesize': 500,
              'duration': '60',
              'container_type': 'MP4'
            }
          ]
        }
      };
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  test('影视元数据只接受有效文本，去重后限制条数并保留角色', () {
    final meta = stationMetadata({
      'rating': ' 8.25 ',
      'genre': [
        null,
        5,
        '   ',
        ' 科幻 ',
        {'name': '科幻'},
        '剧情',
        '动作',
        '历史',
        '音乐',
        '其他'
      ],
      'additional': {
        'director': [' 导演甲 ', false],
        'actor': [
          {'name': ' 演员乙 ', 'role': ' 主角 '},
          {'name': '演员丙', 'role': 1},
          for (var i = 0; i < 20; i++) '演员$i',
        ],
      },
    });
    expect(meta.rating, '8.3');
    expect(meta.genres, ['科幻', '剧情', '动作', '历史', '音乐']);
    expect(meta.credits, hasLength(12));
    expect(meta.credits.take(3), [
      (name: '导演甲', role: '导演'),
      (name: '演员乙', role: '主角'),
      (name: '演员丙', role: '演员'),
    ]);
    final empty = stationMetadata({
      'rating': 'NaN',
      'additional': {'genre': false}
    });
    expect(empty.rating, isNull);
    expect(empty.genres, isEmpty);
    expect(empty.credits, isEmpty);
  });

  late Station station;
  late CinemaCubit c;
  int expired = 0;
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    station = Station();
    final dio = Dio()
      ..interceptors.add(InterceptorsWrapper(
          onRequest: (r, h) => h.resolve(Response(requestOptions: r, data: {
                'success': false,
                'error': {'code': 408}
              }))));
    c = CinemaCubit(SynologyApi(dio), 'https://nas.invalid', 'sid', 'a',
        await SharedPreferences.getInstance(), () => expired++,
        station: station);
    addTearDown(c.close);
  });
  test('库键含类型，取消后丢弃迟到响应，过期通知认证层', () async {
    await c.discoverVideo();
    expect(c.videoLibraries.map((e) => e.key).toSet(), hasLength(7));
    station.pending = Completer();
    final work = c.discoverVideo();
    await Future<void>.delayed(Duration.zero);
    c.cancel(hide: true);
    station.pending!.complete([
      {'id': 1, 'type': 'movie', 'title': 'old', 'visible': true}
    ]);
    await work;
    expect(c.videoLibraries, isEmpty);
    station.error = 119;
    await c.discoverVideo();
    expect(expired, 1);
  });
  test('只恢复可见库匹配版本，已完成和撤权后隐藏', () async {
    await c.discoverVideo();
    final lib = c.videoLibraries.first;
    final row = await station.detail(VideoKind.movie, 5);
    final item =
        videoItem(lib, VideoKind.movie, row, VideoStation.files(row).single);
    c.progress(item, 12000, 60000);
    c.progress(
        videoItem(lib, VideoKind.movie, row, {'id': 88, 'filesize': 501}),
        30000,
        60000);
    await c.discoverVideo();
    expect(c.videoResume.single.media.title, '远山');
    expect(c.fraction(c.videoResume.single.media), .2);
    c.progress(item, 59999, 60000);
    expect(c.videoResume, isEmpty);
    c.progress(item, 1000, 60000);
    station.error = 105;
    await c.discoverVideo();
    expect(c.videoResume, isEmpty);
  });
  test('撤权后不能继续播放，其他账号和其他版本不继承进度', () async {
    await c.discoverVideo();
    final lib = c.videoLibraries.first;
    expect(await c.videoAllowed(lib, VideoKind.movie, 5, 88), true);
    expect(await c.videoAllowed(lib, VideoKind.movie, 5, 89), false);
    station.error = 105;
    expect(await c.videoAllowed(lib, VideoKind.movie, 5, 88), false);
    await c.discoverVideo();
    expect(c.videoAccess, VideoAccess.denied);
    expect(c.videoLibraries, isEmpty);
    final item = videoItem(lib, VideoKind.movie, {'id': 5, 'title': '远山'},
        {'id': 88, 'filesize': 500});
    c.progress(item, 12000, 60000);
    expect(c.position(item), 12000);
    expect(
        c.position(videoItem(lib, VideoKind.movie, {'id': 5, 'title': '远山'},
            {'id': 88, 'filesize': 501})),
        0);
    final other = CinemaCubit(c.api, c.server, 'other', 'b', c.prefs, () {},
        station: station);
    addTearDown(other.close);
    expect(other.position(item), 0);
  });
  test('年份接受四位字符串，不把空值或无效日期当作年份', () {
    expect(videoYear('2024'), 2024);
    expect(videoYear('2020-05-01'), 2020);
    expect(videoYear('0000'), isNull);
    expect(videoYear('2024-13-32'), isNull);
  });
  testWidgets('远端搜索防抖、补全库归属、过滤越权与忽略旧响应', (t) async {
    await c.discoverVideo();
    await t.pumpWidget(MaterialApp(
        home: BlocProvider.value(value: c, child: const CinemaPage())));
    await t.pumpAndSettle();
    await t.tap(find.byIcon(Icons.search).first);
    await t.pumpAndSettle();
    Future<void> type(String text) async {
      await t.enterText(find.byType(TextField), text);
      await t.pump();
      await t.pump(const Duration(milliseconds: 299));
    }

    await type('旧');
    expect(station.queries, isEmpty);
    await t.pump(const Duration(milliseconds: 1));
    expect(station.queries, ['旧']);
    await type('新');
    await t.pump(const Duration(milliseconds: 5));
    await t.pumpAndSettle();
    expect(find.text('远山'), findsOneWidget);
    expect(find.text('不可见'), findsNothing);
    station.slow.complete((
      rows: <VideoRow>[
        {'id': 7, 'library_id': 0, 'title': '已过期'}
      ],
      next: 1,
      total: 1,
      more: false
    ));
    await t.pumpAndSettle();
    expect(find.text('已过期'), findsNothing);
    await t.tap(find.text('远山'));
    await t.pumpAndSettle();
    expect(find.textContaining('MP4'), findsOneWidget);
    await t.binding.handlePopRoute();
    await t.pumpAndSettle();
    expect(t.widget<TextField>(find.byType(TextField)).controller!.text, '新');
    await t.tap(find.byTooltip('清空搜索'));
    await t.pumpAndSettle();
    expect(find.text('远山'), findsNothing);
  });
  testWidgets('首页继续观看打开上次观看的第二季', (t) async {
    await c.discoverVideo();
    final lib = c.videoLibraries.firstWhere((l) => l.kind == VideoKind.show);
    final row = await station.detail(VideoKind.episode, 2);
    c.progress(
        videoItem(lib, VideoKind.episode, row, VideoStation.files(row).single),
        12000,
        60000);
    await c.discoverVideo();
    await t.pumpWidget(MaterialApp(
        home: BlocProvider.value(value: c, child: const CinemaPage())));
    await t.pumpAndSettle();
    await t.tap(find.textContaining('20%').first);
    await t.pumpAndSettle();
    expect(find.textContaining('继续观看 · S2 · E1'), findsOneWidget);
    expect(find.textContaining('章节1'), findsNothing);
    await t.tap(find.text('第 1 季'));
    await t.pumpAndSettle();
    expect(find.textContaining('继续观看 · S2'), findsNothing);
    expect(find.text('第 1 集'), findsOneWidget);
    await t.tap(find.text('第 2 季'));
    await t.pumpAndSettle();
    expect(find.textContaining('继续观看 · S2 · E1'), findsOneWidget);
  });
  testWidgets('按季筛选，关闭单集详情仍保留选季', (t) async {
    await c.discoverVideo();
    await t.pumpWidget(MaterialApp(
        home: BlocProvider.value(value: c, child: const CinemaPage())));
    await t.pumpAndSettle();
    await t.tap(find.text('库4').first);
    await t.pumpAndSettle();
    await t.tap(find.text('远山'));
    await t.pumpAndSettle();
    await t.tap(find.text('第 2 季'));
    await t.pumpAndSettle();
    expect(find.textContaining('章节1'), findsNothing);
    await t.tap(find.textContaining('章节2'));
    await t.pumpAndSettle();
    await t.binding.handlePopRoute();
    await t.pumpAndSettle();
    expect(find.textContaining('章节2'), findsOneWidget);
  });
  testWidgets('共享配置缺失仍能预览电影与电视剧，家庭视频不预取', (t) async {
    await t.runAsync(c.refresh);
    await c.discoverVideo();
    expect(c.manager, false);
    expect(c.sources, isEmpty);
    await t.pumpWidget(MaterialApp(
        home: BlocProvider.value(value: c, child: const CinemaPage())));
    await t.pumpAndSettle();
    expect(find.text('暂无可访问的媒体库'), findsNothing);
    expect(station.calls, [0, 0]);
    expect(find.text('远山'), findsWidgets);
    await t.tap(find.text('库0').first);
    await t.pumpAndSettle();
    expect(find.text('远山'), findsOneWidget);
    expect(find.textContaining('2024'), findsWidgets);
    expect(station.calls, [0, 0, 0]);
    await t.tap(find.text('远山'));
    await t.pumpAndSettle();
    expect(find.textContaining('MP4'), findsOneWidget);
    expect(find.byIcon(Icons.play_circle_fill), findsOneWidget);
  });

  testWidgets('恢复后保留同库详情与选季', (t) async {
    await c.discoverVideo();
    await t.pumpWidget(MaterialApp(
        home: BlocProvider.value(value: c, child: const CinemaPage())));
    await t.pumpAndSettle();
    await t.tap(find.text('库4').first);
    await t.pumpAndSettle();
    await t.tap(find.text('远山'));
    await t.pumpAndSettle();
    await t.tap(find.text('第 2 季'));
    await t.pumpAndSettle();
    expect(find.textContaining('章节2'), findsOneWidget);
    t.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    await t.pump();
    t.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await t.pumpAndSettle();
    expect(find.textContaining('章节2'), findsOneWidget);
  });
  test('同键重新发现也不能接受旧代请求', () async {
    await c.discoverVideo();
    final old = c.videoLibraries.first;
    final gate = Completer<int>();
    final pending = c.videoRequest(old, (_) => gate.future);
    await c.discoverVideo();
    expect(c.videoLibraries.first.key, old.key);
    gate.complete(1);
    await expectLater(pending, throwsA(isA<VideoStationError>()));
  });
  test('隐藏后清除最近播放', () async {
    await c.discoverVideo();
    final lib = c.videoLibraries.first;
    final row = await station.detail(VideoKind.movie, 5);
    c.progress(
        videoItem(lib, VideoKind.movie, row, VideoStation.files(row).single),
        10000,
        60000);
    await c.restoreVideo();
    expect(c.videoResume, hasLength(1));
    c.cancel(hide: true);
    expect(c.videoResume, isEmpty);
  });

  test('已完成的记录不占用续播恢复名额', () async {
    await c.discoverVideo();
    for (int id = 1; id <= 13; id++) {
      final row = await station.detail(VideoKind.movie, id);
      final media = videoItem(c.videoLibraries.first, VideoKind.movie, row,
          VideoStation.files(row).single);
      c.progress(media, id == 1 ? 100 : 1000, 1000);
      await Future<void>.delayed(const Duration(milliseconds: 2));
    }
    await c.restoreVideo();
    expect(c.videoResume.single.row['id'], 1);
  });

  test('异常时长和非有限进度按未知处理', () {
    expect(parseVideoDurationMs('999999999999999999999:00:00'), 0);
    expect(parseVideoDurationMs('1e308'), 0);
    expect(remotePositionMs({'position': double.infinity}), 0);
    expect(remotePositionMs({'position': '9007199254740991'}), 0);
  });

  test('远端时长与只读进度校准和合并规则', () {
    expect(parseVideoDurationMs('1:02:03'), 3723000);
    expect(parseVideoDurationMs('05:30'), 330000);
    expect(parseVideoDurationMs('120'), 120000);
    expect(parseVideoDurationMs('1:99:00'), 0);
    expect(parseVideoDurationMs(''), 0);

    expect(
      remotePositionMs(
          {'position': 60, 'duration': '02:00', 'watched_ratio': 0.5}),
      60000,
    );
    expect(
      remotePositionMs(
          {'position': 120, 'duration': '02:00', 'watched_ratio': 0.5}),
      0,
    );
    expect(
      remotePositionMs(
          {'position': 60, 'duration': '02:00', 'watched_ratio': 0.99}),
      0,
    );
    expect(
      mergeResumePosition(
          localMs: 10000,
          remoteMs: 60000,
          durationMs: 120000,
          useRemote: false),
      10000,
    );
    expect(
      mergeResumePosition(
          localMs: 10000, remoteMs: 60000, durationMs: 120000, useRemote: true),
      60000,
    );
    expect(
      mergeResumePosition(
          localMs: 80000, remoteMs: 60000, durationMs: 120000, useRemote: true),
      80000,
    );
    expect(
      mergeResumePosition(
          localMs: 10000,
          remoteMs: 119000,
          durationMs: 120000,
          useRemote: true),
      10000,
    );
  });
}
