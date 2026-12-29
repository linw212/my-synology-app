import 'dart:convert';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:my_synology_app/core/api/synology_api.dart';
import 'package:my_synology_app/core/cinema/video_station.dart';

void main() {
  late VideoStation vs;
  late List<Map> calls;
  late Map<String, dynamic> specs;
  late Object Function(Map) reply;
  setUp(() {
    calls = [];
    specs = {
      for (final (name, path, v) in [
        ('Movie', 'movie', 4),
        ('Streaming', 'vtestreaming', 3),
        ('Library', 'library', 2),
        ('TVShowEpisode', 'tvshow_episode', 4),
        ('Poster', 'poster', 3),
        ('Collection', 'collection', 3),
        ('WatchStatus', 'watchstatus', 1),
      ])
        'SYNO.VideoStation.$name': {
          'path': 'VideoStation/$path.cgi',
          'minVersion': 1,
          'maxVersion': v
        },
      'SYNO.VideoStation2.Controller.Device': {
        'path': 'entry.cgi',
        'minVersion': 1,
        'maxVersion': 1,
      },
    };
    final dio = Dio()
      ..interceptors.add(InterceptorsWrapper(onRequest: (r, h) {
        final p = r.data as Map? ?? r.uri.queryParameters;
        calls.add(p);
        final data = p['api'] == 'SYNO.API.Info' ? specs : reply(p);
        final body = data is int
            ? {
                'success': false,
                'error': {'code': data}
              }
            : {'success': true, 'data': data};
        h.resolve(Response(
            requestOptions: r,
            data: r.responseType == ResponseType.stream
                ? ResponseBody.fromString(jsonEncode(body), 200)
                : body));
      }));
    vs = SynologyApi(dio).videoStation('https://nas.invalid', 'mock-session');
  });
  test('搜索字符串 ID 转换为详情数组，复用发现结果', () async {
    reply = (p) => p['method'] == 'search'
        ? {
            'movies': [
              {'id': '42'}
            ],
            'offset': 1,
            'total': 1
          }
        : {
            'movies': [
              {'id': 42}
            ]
          };
    final page = await vs.search(VideoKind.movie, '山海');
    expect(page.rows.single['id'], 42);
    expect(page.more, false);
    await vs.detail(VideoKind.movie, page.rows.single['id']);
    expect(calls.last['id'], '[42]');
    expect(calls.last['additional'], '["file"]');
    expect(calls.length, 3);
  });
  test('隐藏库不展示，单剧整批返回不重复翻页', () async {
    reply = (p) => {
          'libraries': [
            {'visible': false, 'id': 1},
            {'visible': true, 'id': 2, 'type': 'movie'},
            {'visible': true, 'id': 2, 'type': 'tvshow'}
          ],
          'total': 2
        };
    expect((await vs.libraries()).map((e) => e['type']), ['movie', 'tvshow']);
    reply = (p) => {
          'episodes': [
            {'id': 3, 'tvshow_id': 7, 'season': 2, 'episode': 1},
            {'id': 4, 'tvshow_id': 7, 'season': 1, 'episode': 2}
          ],
          'total': 2
        };
    expect((await vs.episodes(7)).first['id'], 4);
    expect(calls.last['tvshow_id'], '7');
  });
  test('拒绝异常路径和不支持的版本，不向其发送会话', () async {
    specs['SYNO.VideoStation.Movie']['path'] = 'https://other.invalid';
    specs['SYNO.VideoStation.Streaming']['minVersion'] = 99;
    expect(await vs.supports('Movie'), false);
    await expectLater(vs.open(9), throwsA(isA<VideoStationError>()));
    expect(calls.length, 1);
  });
  test('服务端会话错误与图片伪成功均不能当作内容', () async {
    reply = (_) => 119;
    for (final request in [
      () => vs.libraries(),
      () => vs.poster(VideoKind.movie, 2)
    ]) {
      await expectLater(request(),
          throwsA(isA<VideoStationError>().having((e) => e.code, 'code', 119)));
    }
  });
  test('原画必须使用返回的流标识，异常退出也关闭一次', () async {
    reply = (p) =>
        p['method'] == 'open' ? {'stream_id': 'opaque', 'format': 'raw'} : {};
    final stream = await vs.open(55);
    try {
      expect(calls.last['id'], '55');
      expect(Uri.parse(stream.url).queryParameters['id'], 'opaque');
      expect(stream.toString(), isNot(contains('mock-session')));
    } finally {
      await stream.close();
      await stream.close();
    }
    expect(calls.last['method'], 'close');
    expect(calls.last['id'], 'opaque');
    expect(calls.length, 3);
  });
  test('不接受意外转码格式并释放会话', () async {
    reply = (p) =>
        p['method'] == 'open' ? {'stream_id': 'opaque', 'format': 'hls'} : {};
    await expectLater(vs.open(9), throwsA(isA<VideoStationError>()));
    expect(calls.last['method'], 'close');
  });
  test('偏移无进展时终止分页，拒绝详情错配', () async {
    reply = (_) => {'movies': [], 'total': 5, 'offset': 0};
    await expectLater(vs.list(VideoKind.movie, library: 1),
        throwsA(isA<VideoStationError>()));
    reply = (_) => {
          'movies': [
            {'id': 99}
          ]
        };
    await expectLater(
        vs.detail(VideoKind.movie, 1), throwsA(isA<VideoStationError>()));
  });

  test('分集按实际返回数翻页并拒绝重复页', () async {
    reply = (p) => {
          'episodes': [
            {'id': p['offset'] == '1' ? 2 : 1, 'tvshow_id': 7}
          ],
          'total': 2
        };
    expect(await vs.episodes(7), hasLength(2));
    reply = (p) => {
          'episodes': [
            {'id': 1, 'tvshow_id': 7}
          ],
          'total': 2
        };
    await expectLater(vs.episodes(7), throwsA(isA<VideoStationError>()));
  });
  test('异常库类型不影响正常库', () async {
    reply = (_) => {
          'libraries': [
            {'id': 1, 'visible': true, 'type': 1},
            {'id': 2, 'visible': true, 'type': 'movie'}
          ]
        };
    expect((await vs.libraries()).single['id'], 2);
  });

  test('HLS 转码开流与关流使用 hls 参数，并校验返回格式', () async {
    reply = (p) =>
        p['method'] == 'open' ? {'stream_id': 'hls-id', 'format': 'hls'} : {};
    final stream = await vs.open(55, quality: VideoQuality.medium);
    try {
      expect(stream.hls, isTrue);
      expect(calls[1]['format'], 'hls');
      expect(calls[1]['accept_format'], 'hls');
      expect(calls[1]['quality'], 'medium');
      expect(Uri.parse(stream.url).queryParameters['format'], 'hls');
    } finally {
      await stream.close();
    }
    expect(calls.last['method'], 'close');
    expect(calls.last['format'], 'hls');
    expect(calls.last['id'], 'hls-id');
  });

  test('支持负 ID 内置片单、片单内容分页、只读 WatchStatus 与投屏设备发现', () async {
    reply = (p) {
      if (p['api'] == 'SYNO.VideoStation.Collection' && p['method'] == 'list') {
        return {
          'collections': [
            {'id': -1, 'type': 'original', 'title': ''},
            {'id': -2, 'type': 'original', 'title': ''},
          ],
          'offset': 0,
          'total': 2,
        };
      }
      if (p['api'] == 'SYNO.VideoStation.Collection' &&
          p['method'] == 'video_list') {
        expect(p['id'], '-1');
        return {
          'videos': [
            {'id': 12, 'type': 'movie', 'library_id': 2, 'title': '片单电影'},
          ],
          'offset': 0,
          'total': 1,
        };
      }
      if (p['api'] == 'SYNO.VideoStation.WatchStatus') {
        expect(p['method'], 'getinfo');
        expect(p['type'], 'movie');
        return {'position': 42};
      }
      if (p['api'] == 'SYNO.VideoStation2.Controller.Device') {
        expect(p['method'], 'list');
        expect(p['limit'], '50');
        return {
          'device': [
            {'id': 'tv1', 'title': 'Living Room TV', 'type': 'dlna'},
          ],
        };
      }
      return {};
    };
    final cols = await vs.collections();
    expect(cols.map((c) => c['id']), [-1, -2]);
    final vids = await vs.collectionVideos(-1);
    expect(vids.rows.single['title'], '片单电影');
    expect(await vs.watchStatus(VideoKind.movie, 12), {'position': 42});
    final devices = await vs.castDevices();
    expect(devices.single['title'], 'Living Room TV');
  });
}
