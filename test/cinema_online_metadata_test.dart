import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:my_synology_app/core/api/synology_api.dart';
import 'package:my_synology_app/core/cinema/config.dart';
import 'package:my_synology_app/core/cinema/cubit.dart';
import 'package:my_synology_app/core/cinema/online_metadata.dart';
import 'package:my_synology_app/core/cinema/scan.dart';
import 'package:my_synology_app/features/cinema/page.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Metadata extends OnlineMetadataClient {
  final requests = <Completer<List<OnlineMatch>>>[];

  @override
  Future<List<OnlineMatch>> search({
    required OnlineProvider provider,
    required OnlineMediaKind kind,
    required String query,
    int? year,
    String? tmdbKey,
    bool english = false,
  }) async {
    if (provider == OnlineProvider.tmdb) {
      return const [
        OnlineMatch(provider: OnlineProvider.tmdb, id: '1', title: 'Old')
      ];
    }
    final pending = Completer<List<OnlineMatch>>();
    requests.add(pending);
    return pending.future;
  }
}

void main() {
  testWidgets('在线匹配丢弃过期候选，失败和空结果不可应用，取消预览不保存', (t) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final client = _Metadata();
    const file = CinemaItem(
        path: '/movie.mp4',
        title: 'Original',
        library: 'library',
        source: 'source');
    final c = CinemaCubit(
        SynologyApi(Dio()), 'nas', 'sid', 'user', prefs, () {},
        onlineMetadata: client)
      ..items.add(file)
      ..sources = [
        const CinemaSource(
            library: 'library',
            id: 'source',
            type: 'movie',
            name: 'demo',
            path: '/video')
      ];
    addTearDown(c.close);
    await t.pumpWidget(MaterialApp(
        home: BlocProvider.value(value: c, child: const CinemaPage())));
    await t.pumpAndSettle();
    await t.tap(find.byIcon(Icons.search));
    await t.pumpAndSettle();
    await t.enterText(find.byType(TextField), 'Orig');
    await t.pumpAndSettle();
    Future<void> press(String label, {bool pending = false}) async {
      final target = find.text(label).last;
      await t.ensureVisible(target);
      await t.tap(target);
      if (pending) {
        await t.pump();
      } else {
        await t.pumpAndSettle();
      }
    }

    await press('Original');
    await press('编辑本机资料');
    await press('在线匹配');
    await t.enterText(find.byType(TextField).last, 'test-key');
    await press('搜索候选');
    expect(find.text('Old'), findsOneWidget);
    await t.enterText(find.widgetWithText(TextField, '搜索片名'), 'Another');
    await t.pump();
    expect(find.text('应用到预览'), findsNothing);
    await press('搜索候选');
    expect(find.text('Old'), findsOneWidget);
    await press('Bangumi');
    expect(find.text('Old'), findsNothing);
    await press('搜索候选', pending: true);
    expect(find.text('应用到预览'), findsNothing);
    client.requests.last.completeError(StateError('offline'));
    await t.pumpAndSettle();
    expect(find.textContaining('在线查询失败'), findsOneWidget);
    expect(find.text('应用到预览'), findsNothing);
    await press('搜索候选', pending: true);
    client.requests.last.complete([]);
    await t.pumpAndSettle();
    expect(find.text('未找到匹配结果'), findsOneWidget);
    expect(find.text('应用到预览'), findsNothing);
    await press('搜索候选', pending: true);
    final stale = client.requests.last;
    await press('TMDB');
    await press('搜索候选');
    stale.complete(const [
      OnlineMatch(provider: OnlineProvider.bangumi, id: '2', title: 'Late')
    ]);
    await t.pumpAndSettle();
    expect(find.text('Late'), findsNothing);
    expect(find.text('Old'), findsOneWidget);
    await press('Bangumi');
    await press('搜索候选', pending: true);
    client.requests.last.complete(const [
      OnlineMatch(provider: OnlineProvider.bangumi, id: '3', title: 'New')
    ]);
    await t.pumpAndSettle();
    await press('应用到预览');
    expect(find.text('New'), findsWidgets);
    await press('取消');
    expect(c.fileProfile(file).title, 'Original');
    expect(prefs.getKeys(), isEmpty);
  });

  test('cleanOnlineQuery 移除路径、标签、集数和画质信息', () {
    expect(
      cleanOnlineQuery(
          '/volume1/video/[字幕组] 某部作品 S01E02 2160p.HEVC.BluRay.x265.DTS.mkv'),
      '某部作品',
    );
    expect(
      cleanOnlineQuery('【新番】Example.Show.EP12.1080p.WEB-DL.AAC.mp4'),
      'Example Show',
    );
    expect(cleanOnlineQuery('a' * 140).length, lessThanOrEqualTo(100));
    expect(cleanOnlineQuery('/volume1/[tag]'), isEmpty);
  });

  test('Bangumi 搜索区分动漫/剧集并过滤不安全封面地址', () async {
    RequestOptions? captured;
    final dio = Dio()
      ..interceptors.add(InterceptorsWrapper(onRequest: (options, handler) {
        captured = options;
        handler
            .resolve(Response(requestOptions: options, statusCode: 200, data: {
          'data': [
            {
              'id': 123,
              'name': 'Original Anime',
              'name_cn': '中文动画',
              'date': '2024-04-01',
              'summary': '简介文本',
              'images': {'common': 'https://lain.bgm.tv/pic/cover/c/abc.jpg'},
            },
            {
              'id': 456,
              'name': 'Bad Host Item',
              'name_cn': '',
              'date': 'invalid',
              'summary': '',
              'images': {'common': 'https://evil.invalid/a.jpg'},
            },
          ],
        }));
      }));
    final client = OnlineMetadataClient(dio: dio);
    final anime = await client.search(
      provider: OnlineProvider.bangumi,
      kind: OnlineMediaKind.anime,
      query: 'Original.Anime.S01E01.1080p.mkv',
    );
    expect(captured!.uri.host, 'api.bgm.tv');
    expect((captured!.data as Map)['keyword'], 'Original Anime');
    expect(((captured!.data as Map)['filter'] as Map)['type'], [2]);
    expect(anime, hasLength(2));
    expect(anime[0].title, '中文动画');
    expect(anime[0].originalTitle, 'Original Anime');
    expect(anime[0].year, 2024);
    expect(anime[0].posterUrl, 'https://lain.bgm.tv/pic/cover/c/abc.jpg');
    expect(anime[1].title, 'Bad Host Item');
    expect(anime[1].year, isNull);
    expect(anime[1].posterUrl, isNull);

    await client.search(
      provider: OnlineProvider.bangumi,
      kind: OnlineMediaKind.movie,
      query: 'Live Action',
    );
    expect(((captured!.data as Map)['filter'] as Map)['type'], [6]);
  });

  test('TMDB 区分短 Key 与 Bearer 令牌，错误不泄露密钥', () async {
    RequestOptions? captured;
    bool failNow = false;
    final dio = Dio()
      ..interceptors.add(InterceptorsWrapper(onRequest: (options, handler) {
        captured = options;
        if (failNow) {
          handler.reject(DioException(
            requestOptions: options,
            message: 'secret-token-leak',
          ));
          return;
        }
        handler
            .resolve(Response(requestOptions: options, statusCode: 200, data: {
          'results': [
            {
              'id': 7,
              'name': 'Demo Series',
              'original_name': 'Demo Original',
              'first_air_date': '2023-09-12',
              'overview': 'Series overview',
              'poster_path': '/poster_01.jpg',
            },
            {
              'id': 8,
              'name': 'Bad Poster',
              'poster_path': 'https://evil.invalid/x.jpg',
            },
          ],
        }));
      }));
    final client = OnlineMetadataClient(dio: dio);

    await expectLater(
      client.search(
        provider: OnlineProvider.tmdb,
        kind: OnlineMediaKind.movie,
        query: 'Demo',
        tmdbKey: '   ',
      ),
      throwsStateError,
    );

    final tv = await client.search(
      provider: OnlineProvider.tmdb,
      kind: OnlineMediaKind.tv,
      query: 'Demo Series',
      year: 2023,
      tmdbKey: 'short-api-key',
    );
    expect(captured!.uri.path, '/3/search/tv');
    expect(captured!.queryParameters['api_key'], 'short-api-key');
    expect(captured!.queryParameters['first_air_date_year'], '2023');
    expect(captured!.headers['Authorization'], isNull);
    expect(tv[0].posterUrl, 'https://image.tmdb.org/t/p/w342/poster_01.jpg');
    expect(tv[1].posterUrl, isNull);

    const bearerToken = 'header.payload.signature';
    await client.search(
      provider: OnlineProvider.tmdb,
      kind: OnlineMediaKind.movie,
      query: 'Demo Movie',
      year: 2022,
      tmdbKey: bearerToken,
      english: true,
    );
    expect(captured!.uri.path, '/3/search/movie');
    expect(captured!.queryParameters['api_key'], isNull);
    expect(captured!.queryParameters['year'], '2022');
    expect(captured!.queryParameters['language'], 'en-US');
    expect(captured!.headers['Authorization'], 'Bearer $bearerToken');

    failNow = true;
    await expectLater(
      client.search(
        provider: OnlineProvider.tmdb,
        kind: OnlineMediaKind.movie,
        query: 'Demo',
        tmdbKey: 'super-secret-key',
      ),
      throwsA(isA<StateError>().having(
        (e) => e.toString(),
        'message',
        allOf(isNot(contains('super-secret-key')),
            isNot(contains('secret-token-leak'))),
      )),
    );
  });

  test('downloadPoster 仅接受白名单 HTTPS 域名与合法图片头', () async {
    final png = Uint8List.fromList([
      137,
      80,
      78,
      71,
      13,
      10,
      26,
      10,
      0,
      0,
      0,
      13,
      73,
      72,
      68,
      82,
    ]);
    final dio = Dio()
      ..interceptors.add(InterceptorsWrapper(onRequest: (options, handler) {
        if (options.uri.path.contains('bad-bytes')) {
          handler.resolve(Response(
            requestOptions: options,
            statusCode: 200,
            data: ResponseBody.fromString(jsonEncode({'ok': false}), 200),
          ));
          return;
        }
        handler.resolve(Response(
          requestOptions: options,
          statusCode: 200,
          data: ResponseBody.fromBytes(png, 200),
        ));
      }));
    final client = OnlineMetadataClient(dio: dio);

    await expectLater(
      client.downloadPoster('http://image.tmdb.org/t/p/w342/a.jpg'),
      throwsArgumentError,
    );
    await expectLater(
      client.downloadPoster('https://evil.invalid/a.jpg'),
      throwsArgumentError,
    );
    await expectLater(
      client.downloadPoster('https://image.tmdb.org/bad-bytes.png'),
      throwsStateError,
    );
    final result =
        await client.downloadPoster('https://image.tmdb.org/t/p/w342/ok.png');
    expect(result, png);
  });
}
