import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:my_synology_app/core/api/nas_connection.dart';
import 'package:my_synology_app/core/api/synology_api.dart';
import 'package:my_synology_app/core/music/audio_station.dart';
import 'package:my_synology_app/core/music/music_cubit.dart';
import 'package:my_synology_app/features/music/pages/music_page.dart';

void main() {
  final requests = <RequestOptions>[];
  late AudioStation station;
  late LibraryCubit library;
  late Map<String, dynamic> info;
  late Object result;
  int expired = 0;
  Map ok(Object data) => {'success': true, 'data': data};
  setUp(() {
    expired = 0;
    requests.clear();
    info = {
      'SYNO.AudioStation.Song': {
        'path': 'AudioStation/song.cgi',
        'maxVersion': 8
      },
      'SYNO.AudioStation.Stream': {
        'path': 'AudioStation/stream.cgi',
        'maxVersion': '1'
      },
    };
    result = ok({
      'songs': [
        {
          'id': 'song_1',
          'name': 'file',
          'additional': {
            'song_tag': {'artist': 'Alice', 'title': '晨光', 'album': 'Sea'},
            'song_audio': {'duration': '71.6'}
          }
        },
        {'id': 2, 'title': '晚霞'},
        {'id': null},
      ],
      'total': '4'
    });
    final dio = Dio()
      ..interceptors.add(InterceptorsWrapper(onRequest: (req, handler) {
        requests.add(req);
        handler.resolve(Response(
            requestOptions: req,
            data: req.method == 'GET' ? ok(info) : result));
      }));
    station = SynologyApi(dio)
        .audioStation('https://nas.invalid:5001', 'dummy-session');
    library = LibraryCubit(station, () => expired++);
    addTearDown(() async {
      await library.close();
      station.close();
      dio.close();
    });
  });

  test('按服务协商路径和版本，凭据留在曲库请求体，解析标签和分页', () async {
    await library.load();
    expect(requests.first.uri.path, '/webapi/query.cgi');
    expect(requests.first.uri.queryParameters.containsKey('_sid'), isFalse);
    expect(requests.last.uri.path, '/webapi/AudioStation/song.cgi');
    expect(requests.last.uri.hasQuery, isFalse);
    expect(requests.last.followRedirects, isFalse);
    expect(requests.last.data, containsPair('version', '3'));
    expect(requests.last.data, containsPair('_sid', 'dummy-session'));
    expect(library.state.offset, 3);
    expect(library.state.more, isTrue);
    final song = library.state.items.first;
    expect([song.title, song.artist, song.album, song.seconds],
        ['晨光', 'Alice', 'Sea', 72]);
    expect(song.matches(' ALI '), isTrue);
    expect(await station.cover(song.id), isNull);
    final url = Uri.parse(station.stream('music_1&part=2'));
    expect(url.path, '/webapi/AudioStation/stream.cgi');
    expect(url.queryParameters['version'], '1');
    expect(url.queryParameters['id'], 'music_1&part=2');
    result = ok({
      'items': [
        {'id': 2},
        {'id': 3}
      ],
      'total': 5
    });
    await library.load(more: true);
    expect(requests.last.data, containsPair('offset', '3'));
    expect(library.state.items.map((s) => s.id), ['song_1', '2', '3']);
    expect(library.state.more, isFalse);
  });

  test('冷启动封面和曲库共享一次能力发现', () async {
    info['SYNO.AudioStation.Cover'] = {'path': 'entry.cgi', 'maxVersion': 3};
    await Future.wait<dynamic>([station.cover('a'), library.load()]);
    expect(requests.where((r) => r.path.endsWith('query.cgi')), hasLength(1));
    expect(requests.where((r) => r.path.endsWith('entry.cgi')), hasLength(1));
  });

  test('同一账号同时加载相同封面只请求一次，失败允许重试', () async {
    info['SYNO.AudioStation.Cover'] = {'path': 'entry.cgi', 'maxVersion': 3};
    await library.load();
    final before = requests.length;
    await Future.wait([station.cover('a'), station.cover('a')]);
    expect(requests.length, before + 1);
    await station.cover('a');
    expect(requests.length, before + 2);
  });

  test('支持 entry.cgi JSON 参数，缺少串流能力仍可浏览', () async {
    info = {
      'SYNO.AudioStation.Song': {
        'path': 'entry.cgi',
        'minVersion': 2,
        'maxVersion': 2,
        'requestFormat': 'JSON'
      }
    };
    await library.load();
    expect(requests.last.data, containsPair('library', '"all"'));
    expect(requests.last.data, containsPair('version', '2'));
    expect(library.state.items.length, 2);
    expect(() => station.stream('music_1'), throwsA(isA<NasNotice>()));
  });

  test('拒绝外部路径、套件缺失和版本不兼容，不发送带凭据的请求', () async {
    for (final spec in [
      null,
      {'path': 'https://other.invalid/entry.cgi', 'maxVersion': 1},
      {'path': 'entry.cgi', 'minVersion': 4, 'maxVersion': 5}
    ]) {
      info = {'SYNO.AudioStation.Song': spec};
      await library.load();
      expect(library.state.error, AudioStation.unavailable);
    }
    expect(requests.every((r) => r.method == 'GET'), isTrue);
  });

  test('空库、畸形数据、权限和会话失效互相区分，不显示服务端错误正文', () async {
    result = ok({'songs': []});
    await library.load();
    expect(library.state.error, isNull);
    result = ok({
      'songs': [
        {'id': null}
      ]
    });
    await library.load();
    expect(library.state.error, contains('有效响应'));
    for (final code in [105, 119]) {
      result = {
        'success': false,
        'error': {
          'code': code,
          'message': 'https://nas.invalid/?_sid=dummy-session'
        }
      };
      await library.load();
      expect(library.state.error, contains(code == 105 ? '权限' : '登录'));
      expect(library.state.error, isNot(contains('dummy-session')));
      expect(expired, code == 105 ? 0 : 1);
    }
  });

  test('分页失败保留列表，重试按原偏移量，重复页结束加载', () async {
    await library.load();
    final first = result;
    result = 'invalid';
    await library.load(more: true);
    expect(library.state.items.length, 2);
    result = ok({
      'songs': [
        {'id': 2}
      ],
      'total': 600
    });
    await library.retry();
    expect(requests.last.data, containsPair('offset', '3'));
    expect(library.state.more, isFalse);
    result = first;
    await library.load();
    result = 'invalid';
    await library.load();
    await library.retry();
    expect(requests.last.data, containsPair('offset', '0'));
  });

  Future<void> openLibrary(WidgetTester tester, {bool home = false}) async {
    final music = MusicCubit(station);
    addTearDown(music.close);
    await tester.pumpWidget(MaterialApp(
        home: MultiBlocProvider(providers: [
      BlocProvider.value(value: music),
      BlocProvider.value(value: library)
    ], child: const MusicPage())));
    await tester.runAsync(() => library.load());
    await tester.pumpAndSettle();
    if (!home) {
      await tester.tap(find.byTooltip('音乐库'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('全部歌曲'));
      await tester.pumpAndSettle();
    }
  }

  testWidgets('队列浮层期间外部停止，关闭浮层后返回曲库', (tester) async {
    info.remove('SYNO.AudioStation.Stream');
    await openLibrary(tester);
    final context = tester.element(find.byType(MusicPage));
    final music = context.read<MusicCubit>();
    await music.play(library.state.items, 0);
    nowPlaying(context);
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('播放队列'));
    await tester.pumpAndSettle();
    music.stop();
    await tester.pumpAndSettle();
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.byType(MusicPage), findsOneWidget);
  });

  testWidgets('曲库标题按当前分类和搜索结果计数', (tester) async {
    result = ok({
      'songs': [
        {'id': 1, 'title': '晨光', 'album': 'Sea', 'artist': 'Alice'},
        {'id': 2, 'title': '晚霞', 'album': 'Sea', 'artist': 'Alice'},
        {'id': 3, 'title': '日出', 'album': 'Sky', 'artist': 'Alice'},
      ]
    });
    await openLibrary(tester);
    expect(find.text('已载入的歌曲 · 3'), findsOneWidget);
    await tester.tap(find.text('专辑'));
    await tester.pumpAndSettle();
    expect(find.text('已载入的专辑 · 2'), findsOneWidget);
    await tester.tap(find.text('艺人'));
    await tester.pumpAndSettle();
    expect(find.text('已载入的艺人 · 1'), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'Sea');
    await tester.pumpAndSettle();
    expect(find.text('匹配的艺人 · 1'), findsOneWidget);
  });

  testWidgets('按已载入专辑和艺人浏览，同名专辑分开，缺失标签有回退', (tester) async {
    result = ok({
      'songs': [
        {'id': 1, 'title': '晨光', 'album': 'Sea', 'artist': 'Alice'},
        {'id': 2, 'title': '晚霞', 'album': 'Sea', 'artist': 'Bob'},
        {'id': 3, 'title': '无题'},
      ]
    });
    await openLibrary(tester);
    expect(find.text('专辑'), findsOneWidget);
    expect(find.text('艺人'), findsOneWidget);
    expect(find.text('继续听'), findsNothing);
    expect(find.text('Sea'), findsNWidgets(2));
    expect(find.text('未知专辑'), findsOneWidget);
    await tester.tap(find.text('Sea').first);
    await tester.pumpAndSettle();
    expect(find.text('晨光'), findsOneWidget);
    expect(find.text('晚霞'), findsNothing);
    await tester.pageBack();
    await tester.pumpAndSettle();
    await tester.tap(find.text('艺人'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.widgetWithText(ListTile, 'Bob'));
    await tester.tap(find.widgetWithText(ListTile, 'Bob'));
    await tester.pumpAndSettle();
    expect(find.text('晚霞'), findsOneWidget);
    expect(find.text('晨光'), findsNothing);
  });

  testWidgets('音乐底栏切换栏目并保留曲库筛选', (tester) async {
    await openLibrary(tester);
    await tester.enterText(find.byType(TextField), 'alice');
    tester.testTextInput.hide();
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('设置'));
    await tester.pumpAndSettle();
    expect(find.text('定时停止'), findsOneWidget);
    await tester.tap(find.byTooltip('音乐首页'));
    await tester.pumpAndSettle();
    expect(find.text('漫游'), findsOneWidget);
    await tester.tap(find.byTooltip('音乐库'));
    await tester.pumpAndSettle();
    expect(find.text('alice'), findsOneWidget);
    expect(find.text('晚霞'), findsNothing);
  });

  testWidgets('长按曲目可操作队列、收藏和本机歌单', (tester) async {
    await openLibrary(tester);
    expect(find.text('晨光'), findsOneWidget);
    Future<void> tap(String label) async {
      final target = find.text(label).last;
      await tester.ensureVisible(target);
      await tester.tap(target);
      await tester.pumpAndSettle();
    }

    Future<void> menu() async {
      await tester.ensureVisible(find.text('晨光'));
      await tester.longPress(find.text('晨光'));
      await tester.pumpAndSettle();
    }

    await menu();
    expect(find.text('下一首播放'), findsOneWidget);
    expect(find.text('加入队尾'), findsOneWidget);
    await tap('收藏');
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    await tap('收藏');
    expect(find.text('晨光'), findsOneWidget);
    expect(find.text('晚霞'), findsNothing);
    await menu();
    await tap('加入本机歌单');
    await tap('新建歌单');
    await tester.enterText(find.byType(TextField).last, 'Drive');
    await tester.pumpAndSettle();
    await tap('创建');
    await tester.pageBack();
    await tester.pumpAndSettle();
    await tap('歌单');
    await tap('Drive');
    expect(find.text('晨光'), findsOneWidget);
    await menu();
    await tap('从歌单移除');
    expect(find.text('晨光'), findsNothing);
    await tester.tap(find.byTooltip('删除歌单'));
    await tester.pumpAndSettle();
    await tap('删除');
    expect(find.text('Drive'), findsNothing);
  });

  testWidgets('小屏大字体能从继续听移除最近记录', (tester) async {
    tester.view.physicalSize = const Size(320, 600);
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
      tester.platformDispatcher.clearTextScaleFactorTestValue();
    });
    await openLibrary(tester, home: true);
    final music = tester.element(find.byType(MusicPage)).read<MusicCubit>();
    music.shelf.remember(library.state.items.first);
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byTooltip('查看最近播放'));
    await tester.tap(find.byTooltip('查看最近播放'));
    await tester.pumpAndSettle();
    await tester.longPress(find.text('晨光'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('从最近播放移除'));
    await tester.tap(find.text('从最近播放移除'));
    await tester.pumpAndSettle();
    expect(find.text('暂无歌曲'), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.byTooltip('查看最近播放'), findsNothing);
  });

  testWidgets('曲库按艺术家和专辑筛选，空结果可清除', (tester) async {
    await openLibrary(tester);
    expect(find.text('晚霞'), findsOneWidget);
    for (final term in ['alice', 'sea']) {
      await tester.enterText(find.byType(TextField), term);
      await tester.pump();
      expect(find.text('晨光'), findsOneWidget);
      expect(find.text('晚霞'), findsNothing);
    }
    await tester.enterText(find.byType(TextField), 'xyz');
    await tester.pump();
    expect(find.text('已载入的歌曲中没有匹配项'), findsOneWidget);
    await tester.tap(find.byTooltip('清空'));
    await tester.pumpAndSettle();
    expect(find.text('晚霞'), findsOneWidget);
  });
}
