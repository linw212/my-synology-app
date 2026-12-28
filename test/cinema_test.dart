import 'dart:convert';
import 'package:my_synology_app/core/cinema/scan_cache.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:my_synology_app/core/api/synology_api.dart';
import 'package:my_synology_app/core/cinema/config.dart';
import 'package:my_synology_app/core/cinema/cubit.dart';
import 'package:my_synology_app/core/cinema/scan.dart';
import 'package:my_synology_app/features/cinema/page.dart';
import 'package:shared_preferences/shared_preferences.dart';

class FakeConfig extends CinemaConfig {
  FakeConfig()
      : super(SynologyApi(Dio()), 'https://nas.invalid', 'test',
            '/MySynology/Cinema');
  bool visible = true;
  @override
  Future<bool> canManage() async => false;
  @override
  Future<List<CinemaSource>> load() async => visible
      ? [
          const CinemaSource(
              library: 'lib',
              id: 'src',
              name: '家庭影院',
              type: 'series',
              path: '/videos')
        ]
      : [];
}

void main() {
  late SharedPreferences prefs;
  late FakeConfig config;
  CinemaCubit make(String user) {
    final dio = Dio()
      ..interceptors.add(InterceptorsWrapper(
          onRequest: (r, h) => h.resolve(Response(requestOptions: r, data: {
                'success': true,
                'data': {
                  'total': 2,
                  'offset': 0,
                  'files': [
                    for (final i in [2, 1])
                      {
                        'path': '/videos/山海.S01E0$i.mp4',
                        'name': '山海.S01E0$i.mp4',
                        'isdir': false
                      }
                  ]
                }
              }))));
    final c = CinemaCubit(
        SynologyApi(dio), 'https://nas.invalid', 'test', user, prefs, () {},
        config: config);
    addTearDown(c.close);
    return c;
  }

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    prefs = await SharedPreferences.getInstance();
    config = FakeConfig();
  });
  test('共享同一配置，收藏与续播按账号隔离，撤权后不返回旧片单', () async {
    final a = make('a');
    await a.refresh();
    expect(a.items, hasLength(2));
    final item = a.items.first;
    a.mark(item, 'star');
    a.progress(item, 12000, 60000);
    final b = make('b');
    await b.refresh();
    expect(b.marked(item, 'star'), false);
    expect(b.position(item), 0);
    final again = make('a');
    await again.refresh();
    expect(again.position(item), 12000);
    expect(again.marked(item, 'star'), true);
    config.visible = false;
    expect(await again.authorized(item), false);
    await again.refresh();
    expect(again.items, isEmpty);
  });
  test('后台撤销配置后清除本机索引', () async {
    final c = make('private');
    await c.refresh();
    final cache =
        ScanCache(jsonEncode(['https://nas.invalid', 'private', 'lib', 'src']));
    expect(await cache.load('/videos'), isNotEmpty);
    c.cancel(hide: true);
    config.visible = false;
    await c.refresh();
    expect(await cache.load('/videos'), isEmpty);
  });
  test('剧集按季集排序，不跨库自动播放', () {
    CinemaItem ep(String lib, int season, int n) => CinemaItem(
        library: lib,
        source: 's',
        path: '/$lib/$season-$n',
        title: '山海',
        season: season,
        episode: n);
    final items = [ep('a', 2, 1), ep('a', 1, 3), ep('b', 1, 2), ep('a', 1, 1)];
    expect(episodes(items, items.last).map((e) => e.path),
        ['/a/1-1', '/a/1-3', '/a/2-1']);
  });
  testWidgets('只读用户可以浏览剧集，管理页不出现新建按钮', (t) async {
    final c = make('reader');
    await t.runAsync(c.refresh);
    await t.pumpWidget(MaterialApp(
        home: BlocProvider.value(value: c, child: const CinemaPage())));
    await t.pumpAndSettle();
    expect(find.text('家庭影院'), findsWidgets);
    await t.tap(find.byIcon(Icons.tune_rounded));
    await t.pumpAndSettle();
    expect(find.text('添加媒体库'), findsNothing);
    expect(find.text('影视库管理'), findsOneWidget);
  });
}
