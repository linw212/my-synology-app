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

  testWidgets('曲库按艺术家和专辑筛选，空结果可清除', (tester) async {
    final music = MusicCubit(station);
    addTearDown(music.close);
    await tester.pumpWidget(MaterialApp(
        home: MultiBlocProvider(providers: [
      BlocProvider.value(value: music),
      BlocProvider.value(value: library)
    ], child: const MusicPage())));
    await tester.runAsync(() => library.load());
    await tester.pumpAndSettle();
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
