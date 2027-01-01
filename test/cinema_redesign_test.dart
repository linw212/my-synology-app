import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:my_synology_app/app/l10n.dart';
import 'package:my_synology_app/app/themes/app_theme.dart';
import 'package:my_synology_app/core/api/synology_api.dart';
import 'package:my_synology_app/core/api/web_proxy_helper.dart';
import 'package:my_synology_app/core/cinema/config.dart';
import 'package:my_synology_app/core/cinema/cubit.dart';
import 'package:my_synology_app/core/cinema/scan.dart';
import 'package:my_synology_app/core/cinema/video_station.dart';
import 'package:my_synology_app/features/cinema/page.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _RedesignConfig extends CinemaConfig {
  _RedesignConfig()
      : super(SynologyApi(Dio()), 'https://nas.invalid', 'sid',
            '/MySynology/Cinema');

  @override
  Future<bool> canManage() async => false;

  @override
  Future<List<CinemaSource>> load() async => const [
        CinemaSource(
          library: 'movies',
          id: 'src-m',
          name: '精选电影',
          type: 'movie',
          path: '/movies',
        ),
        CinemaSource(
          library: 'shows',
          id: 'src-s',
          name: '精选剧集',
          type: 'series',
          path: '/shows',
        ),
      ];
}

class _RedesignStation implements VideoStation {
  @override
  Future<bool> supports(String name) async => true;

  @override
  Future<VideoRow> info() async =>
      {'support_transcode': false, 'privilege': {}};

  @override
  Future<List<VideoRow>> libraries() async => [
        {'id': 1, 'type': 'tvshow', 'title': '电视剧库', 'visible': true},
      ];

  @override
  Future<VideoPage> list(VideoKind kind,
          {required int library, int offset = 0, int limit = 40}) async =>
      (
        rows: <VideoRow>[
          {
            'id': 10,
            'library_id': 1,
            'title': '星际剧集',
            'original_available': '2024-05-01',
            'rating': 8.9,
          },
        ],
        next: 1,
        total: 1,
        more: false,
      );

  @override
  Future<VideoRow> detail(VideoKind kind, int id) async => {
        'id': id,
        'library_id': 1,
        'title': kind == VideoKind.episode ? '启程' : '星际剧集',
        'original_available': '2024-05-01',
        'rating': 8.9,
        'tagline': '测试剧集简介。' * 16,
        'additional': {
          'director': [
            {'name': '示例导演'}
          ],
          'actor': [
            {'name': 987654},
            {
              'name': ['不应显示']
            },
            {'name': '示例演员', 'role': '主角'}
          ],
          'genre': [
            null,
            {'name': true},
            {'name': '科幻'},
            ' 剧情 ',
            '科幻',
          ],
          if (kind == VideoKind.episode)
            'file': [
              {
                'id': 99,
                'filesize': 1073741824,
                'duration': '45:00',
                'resolutiony': 2160,
                'container_type': 'MKV',
                'video_codec': 'HEVC',
                'audio_codec': 'EAC3',
              }
            ],
        },
      };

  @override
  Future<List<VideoRow>> episodes(int show) async => [
        {
          'id': 101,
          'tvshow_id': show,
          'season': 1,
          'episode': 1,
          'title': '第一回',
          'tagline': {'invalid': true},
          'summary': '故事的开始',
          'additional': {
            'file': [
              {'duration': '42:10', 'resolutiony': 1080}
            ]
          }
        },
        {
          'id': 102,
          'tvshow_id': show,
          'season': 2,
          'episode': 1,
          'title': '第二季序幕',
          'tagline': '新的旅程',
          'additional': {
            'file': [
              {'id': 92, 'duration': '45:00', 'resolutiony': 2160}
            ]
          }
        },
      ];

  @override
  Future<List<VideoRow>> collections() async => const [];

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  late SharedPreferences prefs;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    prefs = await SharedPreferences.getInstance();
  });

  CinemaCubit buildCubit({VideoStation? station}) {
    final dio = Dio()
      ..interceptors.add(InterceptorsWrapper(onRequest: (r, h) {
        final uri = WebProxyHelper.isProxyUri(r.uri)
            ? Uri.parse(r.uri.queryParameters['url']!)
            : r.uri;
        final method =
            uri.queryParameters['method'] ?? r.queryParameters['method'];
        if (method == 'download') {
          final nfo = '''
<movie>
  <title>太空旅客测试</title>
  <year>2016</year>
  <rating>7.0</rating>
  <genre>科幻</genre>
  <genre>爱情</genre>
  <director>莫腾测试</director>
  <actor><name>演员甲</name><role>Aurora</role></actor>
  <plot>${'这是一段很长的剧情简介用于验证折叠与展开功能。' * 10}</plot>
</movie>
''';
          h.resolve(Response(
            requestOptions: r,
            data: ResponseBody.fromBytes(utf8.encode(nfo), 200),
          ));
          return;
        }
        final folder = uri.queryParameters['folder_path'] ??
            r.queryParameters['folder_path'] ??
            (r.data is Map ? r.data['folder_path'] : null);
        final files = folder == '/movies'
            ? [
                {
                  'path': '/movies/passenger.mkv',
                  'name': 'passenger.mkv',
                  'isdir': false,
                  'additional': {
                    'size': 58046500000,
                    'time': {'mtime': 1703030400}
                  },
                },
                {
                  'path': '/movies/passenger.nfo',
                  'name': 'passenger.nfo',
                  'isdir': false,
                  'additional': {
                    'size': 512,
                    'time': {'mtime': 1703030400}
                  },
                },
                {
                  'path': '/movies/passenger.srt',
                  'name': 'passenger.srt',
                  'isdir': false,
                  'additional': {'size': 1024},
                },
              ]
            : [
                {
                  'path': '/shows/demo.S01E01.mp4',
                  'name': 'demo.S01E01.mp4',
                  'isdir': false,
                  'additional': {'size': 2147483648},
                },
              ];
        h.resolve(Response(
          requestOptions: r,
          data: {
            'success': true,
            'data': {'total': files.length, 'offset': 0, 'files': files}
          },
        ));
      }));
    final c = CinemaCubit(
      SynologyApi(dio),
      'https://nas.invalid',
      'sid',
      'viewer',
      prefs,
      () {},
      config: _RedesignConfig(),
      station: station,
    );
    addTearDown(c.close);
    return c;
  }

  for (final (width, scale, dark) in [
    (320.0, 1.5, true),
    (360.0, 1.0, false),
    (800.0, 1.0, false),
  ]) {
    testWidgets('本地电影详情 · $width · ${dark ? "dark" : "light"} · scale $scale',
        (t) async {
      t.view.physicalSize = Size(width, 820);
      t.platformDispatcher.textScaleFactorTestValue = scale;
      addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.resetPhysicalSize);
      addTearDown(t.view.resetDevicePixelRatio);
      final c = buildCubit();
      await t.runAsync(c.refresh);
      await t.pumpWidget(MaterialApp(
        locale: const Locale('zh'),
        supportedLocales: const [Locale('zh'), Locale('en')],
        theme: dark ? SynoTheme.darkTheme : SynoTheme.lightTheme,
        localizationsDelegates: const [
          NasLanguage(),
          ...GlobalMaterialLocalizations.delegates,
        ],
        home: BlocProvider.value(value: c, child: const CinemaPage()),
      ));
      await t.pumpAndSettle();
      await t.tap(find.text('太空旅客测试').first);
      await t.pumpAndSettle();
      final listView = find.byType(ListView).first;
      Future<void> reveal(Finder target) async {
        await t.scrollUntilVisible(target, 200,
            scrollable: find.byType(Scrollable).first);
        await t.pumpAndSettle();
      }

      expect(find.text('7.0 分'), findsOneWidget);
      expect(MediaQuery.textScalerOf(t.element(find.text('7.0 分'))).scale(10),
          10 * scale);
      await reveal(find.text('更多'));
      await t.tap(find.text('更多'));
      await t.pumpAndSettle();
      expect(find.text('收起'), findsOneWidget);
      await reveal(find.text('演职人员'));
      expect(find.text('莫腾测试'), findsOneWidget);
      expect(find.text('演员甲'), findsOneWidget);
      await reveal(find.text('文件信息'));
      expect(find.textContaining('54.06 GB'), findsOneWidget);
      await reveal(find.text('视频信息'));
      expect(find.text('视频信息'), findsOneWidget);
      expect(listView, findsOneWidget);
      expect(t.takeException(), isNull);
    });
  }

  testWidgets('无演职人员时隐藏该分区，Video Station 剧集支持季切换与详情页信息卡', (t) async {
    t.platformDispatcher.textScaleFactorTestValue = 1.5;
    addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
    t.view.physicalSize = const Size(360, 820);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.resetPhysicalSize);
    addTearDown(t.view.resetDevicePixelRatio);
    final c = buildCubit(station: _RedesignStation())
      ..items.add(const CinemaItem(
        path: '/movies/plain.mp4',
        title: '无资料电影',
        modified: 9007199254740991,
        library: 'movies',
        source: 'src-m',
        size: 1048576,
      ))
      ..sources = const [
        CinemaSource(
          library: 'movies',
          id: 'src-m',
          name: '精选电影',
          type: 'movie',
          path: '/movies',
        ),
      ];
    await c.discoverVideo();
    await t.pumpWidget(MaterialApp(
      locale: const Locale('zh'),
      supportedLocales: const [Locale('zh'), Locale('en')],
      theme: SynoTheme.lightTheme,
      localizationsDelegates: const [
        NasLanguage(),
        ...GlobalMaterialLocalizations.delegates,
      ],
      home: BlocProvider.value(value: c, child: const CinemaPage()),
    ));
    await t.pumpAndSettle();
    await t.drag(find.byType(ListView).first, const Offset(0, -320));
    await t.pumpAndSettle();
    await t.tap(find.text('无资料电影').first);
    await t.pumpAndSettle();
    expect(find.text('演职人员'), findsNothing);
    await t.scrollUntilVisible(find.text('文件信息'), 200,
        scrollable: find.byType(Scrollable).first);
    expect(find.text('文件信息'), findsOneWidget);
    await t.tap(find.byType(BackButton));
    await t.pumpAndSettle();
    await t.drag(find.byType(ListView).first, const Offset(0, 320));
    await t.pumpAndSettle();
    await t.tap(find.text('电视剧库').first);
    await t.pumpAndSettle();
    await t.tap(find.text('星际剧集'));
    await t.pumpAndSettle();
    expect(find.textContaining('科幻 · 剧情 / 电视剧库'), findsOneWidget);
    expect(find.textContaining('null'), findsNothing);
    expect(find.textContaining('true'), findsNothing);
    await t.scrollUntilVisible(find.text('第 2 季'), 200,
        scrollable: find.byType(Scrollable).first);
    expect(find.text('故事的开始'), findsOneWidget);
    expect(find.text('1080p'), findsNothing);
    await t.tap(find.text('第 2 季'));
    await t.pumpAndSettle();
    expect(find.textContaining('第二季序幕'), findsOneWidget);
    expect(find.textContaining('第一回'), findsNothing);
    await t.scrollUntilVisible(find.text('演职人员'), 200,
        scrollable: find.byType(Scrollable).first);
    expect(find.text('示例导演'), findsOneWidget);
    expect(find.text('示例演员'), findsOneWidget);
    expect(find.text('987654'), findsNothing);
    expect(find.textContaining('不应显示'), findsNothing);
  });
}
