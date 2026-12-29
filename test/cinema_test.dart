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
  bool visible = true, recursive = true, manager = false, missing = false;
  int checks = 0;
  @override
  Future<bool> canManage() async {
    checks++;
    return manager;
  }

  @override
  Future<List<CinemaSource>> load() async => visible
      ? [
          CinemaSource(
              missing: missing,
              recursive: recursive,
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
  CinemaCubit make(String user,
      {String root = '/videos', void Function()? expired}) {
    final dio = Dio()
      ..interceptors.add(InterceptorsWrapper(
          onRequest: (r, h) => h.resolve(Response(
              requestOptions: r,
              data: expired != null
                  ? {
                      'success': false,
                      'error': {'code': 119}
                    }
                  : {
                      'success': true,
                      'data': {
                        'total': 2,
                        'offset': 0,
                        'shares': [
                          {'name': 'Shared', 'path': '/Shared'}
                        ],
                        'files': [
                          for (final i in [2, 1])
                            {
                              'path': '$root/山海.S01E0$i.mp4',
                              'name': '山海.S01E0$i.mp4',
                              'isdir': false
                            }
                        ]
                      }
                    }))));
    final c = CinemaCubit(SynologyApi(dio), 'https://nas.invalid', 'test', user,
        prefs, expired ?? () {},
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
  testWidgets('从详情返回保留搜索词，清空后恢复全部结果', (t) async {
    final c = make('reader');
    await t.runAsync(c.refresh);
    await t.pumpWidget(MaterialApp(
        home: BlocProvider.value(value: c, child: const CinemaPage())));
    await t.tap(find.byIcon(Icons.search));
    await t.pumpAndSettle();
    await t.enterText(find.byType(TextField), 'S01E01');
    await t.pumpAndSettle();
    await t.tap(find.text('山海'));
    await t.pumpAndSettle();
    expect(find.text('影片详情'), findsOneWidget);
    await t.tap(find.byType(BackButton));
    await t.pumpAndSettle();
    expect(find.text('S01E01'), findsOneWidget);
    await t.enterText(find.byType(TextField), '没有结果');
    await t.pumpAndSettle();
    expect(find.text('暂无匹配影片'), findsOneWidget);
    await t.tap(find.byIcon(Icons.clear));
    await t.pumpAndSettle();
    expect(find.text('山海'), findsOneWidget);
  });
  testWidgets('没有共享库时给只读成员明确指引', (t) async {
    config.visible = false;
    final c = make('member');
    await t.runAsync(c.refresh);
    await t.pumpWidget(MaterialApp(
        home: BlocProvider.value(value: c, child: const CinemaPage())));
    expect(find.textContaining('/MySynology/Cinema'), findsOneWidget);
    await t.tap(find.text('选择配置目录'));
    await t.pumpAndSettle();
    expect(find.text('共享文件夹'), findsOneWidget);
    expect(find.text('Shared'), findsOneWidget);
    await t.tap(find.byType(CloseButton));
    await t.pumpAndSettle();
    expect(c.base, '/MySynology/Cinema');
  });
  testWidgets('影视底栏筛选本机记录，详情返回仍在当前栏', (t) async {
    final c = make('viewer');
    await t.runAsync(c.refresh);
    c.mark(c.items.first, 'star');
    c.progress(c.items.first, 10000, 60000);
    await t.pumpWidget(MaterialApp(
        home: BlocProvider.value(value: c, child: const CinemaPage())));
    Future<void> select(String label) async {
      await t.tap(find.text(label).last);
      await t.pumpAndSettle();
    }

    await select('设置');
    await select('自动播放下一集');
    expect(c.autoNext, isFalse);
    await select('媒体库');
    expect(find.text('家庭影院'), findsOneWidget);
    await select('待看');
    expect(find.text('暂无匹配影片'), findsOneWidget);
    await select('媒体库');
    await select('收藏');
    await select('山海');
    expect(find.text('媒体库'), findsNothing);
    await t.tap(find.byType(BackButton));
    await t.pumpAndSettle();
    expect(find.text('我的收藏'), findsOneWidget);
    await select('媒体库');
    await select('观看历史');
    expect(find.text('观看历史'), findsOneWidget);
    await select('媒体库');
    await select('继续观看');
    expect(find.text('山海'), findsWidgets);
    await select('影视');
    expect(find.text('家庭影院'), findsWidgets);
  });
  testWidgets('详情刷新后媒体库不可见时恢复底栏', (t) async {
    final c = make('viewer');
    await t.runAsync(c.refresh);
    await t.pumpWidget(MaterialApp(
        home: BlocProvider.value(value: c, child: const CinemaPage())));
    await t.tap(find.text('山海').first);
    await t.pumpAndSettle();
    expect(find.text('影片详情'), findsOneWidget);
    config.visible = false;
    await t.runAsync(c.refresh);
    await t.pumpAndSettle();
    expect(find.text('影片详情'), findsNothing);
    expect(find.text('媒体库'), findsOneWidget);
    expect(t.widget<BackButton>(find.byType(BackButton)).onPressed, isNull);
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
  test('禁止非递归来源播放子目录视频', () async {
    final c = make('a', root: '/videos/sub');
    const item = CinemaItem(
        library: 'lib',
        source: 'src',
        path: '/videos/sub/山海.S01E01.mp4',
        title: '山海');
    expect(await c.authorized(item), isTrue);
    config.recursive = false;
    expect(await c.authorized(item), isFalse);
  });
  test('选择目录时通知会话过期', () async {
    var count = 0;
    final c = make('a', expired: () => count++);
    for (final path in [null, '/videos']) {
      await expectLater(c.folders(path), throwsA(anything));
    }
    expect(count, 2);
  });
  testWidgets('管理员只可移除缺失来源，取消编辑不重扫', (t) async {
    config.manager = config.missing = true;
    final c = make('manager');
    await t.runAsync(c.refresh);
    expect(c.sources, isEmpty);
    expect(c.items, isEmpty);
    await t.pumpWidget(MaterialApp(
        home: BlocProvider.value(value: c, child: const CinemaPage())));
    await t.pumpAndSettle();
    await t.tap(find.byIcon(Icons.tune_rounded));
    await t.pumpAndSettle();
    await t.tap(find.textContaining('目录不存在'));
    await t.pumpAndSettle();
    expect(find.text('移除来源'), findsOneWidget);
    expect(find.text('保存并扫描'), findsNothing);
    await t.tapAt(const Offset(5, 5));
    await t.pumpAndSettle();
    await t.tap(find.text('添加媒体库'));
    await t.pumpAndSettle();
    await t.enterText(find.byType(TextFormField).first, '新库');
    await t.tapAt(const Offset(5, 5));
    await t.pumpAndSettle();
    expect(find.byType(TextFormField), findsNothing);
    expect(config.checks, 1);
  });
}
