import 'dart:convert';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:my_synology_app/core/api/synology_photos_api.dart';
import 'package:my_synology_app/core/gallery/bloc/gallery_bloc.dart';
import 'package:my_synology_app/core/gallery/repositories/gallery_repository.dart';
import 'package:my_synology_app/features/gallery/pages/gallery_page.dart';
import 'package:my_synology_app/features/gallery/widgets/gallery_bottom_bar.dart';

class _FakeGallery {
  _FakeGallery({this.emptyTimeline = false, this.withAlbums = true});

  final bool emptyTimeline;
  final bool withAlbums;
  final List<String> calls = [];

  Dio createDio() {
    return Dio()
      ..interceptors.add(InterceptorsWrapper(onRequest: (options, handler) {
        final targetUri = options.uri.queryParameters['url'] != null
            ? Uri.parse(options.uri.queryParameters['url']!)
            : options.uri;
        final params = options.method == 'POST' && options.data is Map
            ? (options.data as Map).cast<String, dynamic>()
            : targetUri.queryParameters;
        final api = params['api']?.toString() ?? '';
        final method = params['method']?.toString() ?? '';
        calls.add('$api.$method');

        if (api == 'SYNO.Foto.Browse.Item' && method == 'list') {
          if (params['folder_id'] != null) {
            handler.resolve(Response(requestOptions: options, data: {
              'success': true,
              'data': {
                'list': [
                  {
                    'id': 301,
                    'name': 'folder_pic.jpg',
                    'filename': 'folder_pic.jpg',
                    'type': 'photo',
                    'time': 1700000000,
                  }
                ]
              }
            }));
            return;
          }
          handler.resolve(Response(requestOptions: options, data: {
            'success': true,
            'data': {
              'list': emptyTimeline
                  ? []
                  : [
                      {
                        'id': 1,
                        'name': 'one.jpg',
                        'filename': 'one.jpg',
                        'type': 'photo',
                        'time': 1700000000,
                      },
                      {
                        'id': 2,
                        'name': 'two.jpg',
                        'filename': 'two.jpg',
                        'type': 'photo',
                        'time': 1680000000,
                      },
                    ]
            }
          }));
          return;
        }

        if (api == 'SYNO.Foto.Browse.Album' && method == 'list') {
          handler.resolve(Response(requestOptions: options, data: {
            'success': true,
            'data': {
              'list': withAlbums
                  ? [
                      {
                        'id': 11,
                        'name': '家庭相册',
                        'item_count': 2,
                        'create_time': 1700000000,
                        'end_time': 1700000000,
                      }
                    ]
                  : []
            }
          }));
          return;
        }

        if (api == 'SYNO.Foto.Browse.Folder' && method == 'get') {
          handler.resolve(Response(requestOptions: options, data: {
            'success': true,
            'data': {
              'folder': {'id': 1, 'name': '/'}
            }
          }));
          return;
        }

        if (api == 'SYNO.Foto.Browse.Folder' && method == 'list') {
          final rawId = params['id'];
          final parentId = rawId is String ? jsonDecode(rawId) : rawId;
          handler.resolve(Response(requestOptions: options, data: {
            'success': true,
            'data': {
              'list': parentId == 1
                  ? [
                      {'id': 2, 'name': '/Camera'}
                    ]
                  : [
                      {'id': 3, 'name': '/Camera/2026'}
                    ]
            }
          }));
          return;
        }

        if (api == 'SYNO.FotoTeam.Browse.Folder' && method == 'get') {
          handler.resolve(Response(requestOptions: options, data: {
            'success': true,
            'data': {
              'folder': {'id': 10, 'name': '/'}
            }
          }));
          return;
        }

        if (api == 'SYNO.FotoTeam.Browse.Folder' && method == 'list') {
          handler.resolve(Response(requestOptions: options, data: {
            'success': true,
            'data': {
              'list': [
                {'id': 12, 'name': '/SharedTrip'}
              ]
            }
          }));
          return;
        }

        if (api == 'SYNO.FotoTeam.Browse.Item' && method == 'list') {
          handler.resolve(Response(requestOptions: options, data: {
            'success': true,
            'data': {'list': []}
          }));
          return;
        }

        if (api == 'SYNO.Foto.Search.Search' && method == 'list_item') {
          handler.resolve(Response(requestOptions: options, data: {
            'success': true,
            'data': {
              'list': [
                {
                  'id': 99,
                  'name': 'trip.jpg',
                  'filename': 'trip.jpg',
                  'type': 'photo',
                  'time': 1700000000,
                }
              ]
            }
          }));
          return;
        }

        handler.resolve(Response(
            requestOptions: options, data: {'success': true, 'data': {}}));
      }));
  }
}

void main() {
  Future<(GalleryBloc, GlobalKey<GalleryPageState>, _FakeGallery)> mount(
    WidgetTester tester, {
    bool emptyTimeline = false,
    bool withAlbums = true,
    double width = 360,
    double scale = 1,
    bool dark = false,
    VoidCallback? onExit,
  }) async {
    tester.view.physicalSize = Size(width, 760);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final fake =
        _FakeGallery(emptyTimeline: emptyTimeline, withAlbums: withAlbums);
    final bloc = GalleryBloc(
      repository: GalleryRepository(SynologyPhotosApi(fake.createDio())),
      server: 'http://127.0.0.1:1',
      sid: 'fake',
    );
    addTearDown(bloc.close);
    final pageKey = GlobalKey<GalleryPageState>();
    await tester.pumpWidget(MaterialApp(
      theme: dark ? ThemeData.dark() : ThemeData.light(),
      home: MediaQuery(
        data: MediaQueryData(
          size: Size(width, 760),
          textScaler: TextScaler.linear(scale),
        ),
        child: BlocProvider.value(
          value: bloc,
          child: GalleryPage(key: pageKey, onExit: onExit),
        ),
      ),
    ));
    await tester.pumpAndSettle();
    return (bloc, pageKey, fake);
  }

  testWidgets('左下角按钮切换年/月/日/文件夹，并可再点击退回图库合集', (tester) async {
    final (bloc, _, fake) = await mount(tester);
    final toggle = find.byKey(const ValueKey('gallery-view-toggle'));
    final bottomBar = find.byType(GalleryBottomBar);

    expect(find.byKey(const ValueKey('gallery-bar-main')), findsOneWidget);
    expect(find.byKey(const ValueKey('gallery-bar-picker')), findsNothing);
    expect(find.text('时间线'), findsNothing);

    await tester.tap(toggle);
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('gallery-bar-picker')), findsOneWidget);
    for (final label in ['年', '月', '日', '文件夹']) {
      expect(find.descendant(of: bottomBar, matching: find.text(label)),
          findsOneWidget);
    }

    await tester.tap(find.descendant(of: bottomBar, matching: find.text('月')));
    await tester.pumpAndSettle();
    expect(bloc.viewMode, 'month');

    await tester.tap(find.descendant(of: bottomBar, matching: find.text('年')));
    await tester.pumpAndSettle();
    expect(bloc.viewMode, 'year');

    await tester
        .tap(find.descendant(of: bottomBar, matching: find.text('文件夹')));
    await tester.pumpAndSettle();
    expect(bloc.viewMode, 'folder');
    expect(find.text('个人空间'), findsOneWidget);
    expect(find.text('Camera'), findsOneWidget);

    await tester.tap(find.text('共享空间'));
    await tester.pumpAndSettle();
    expect(find.text('SharedTrip'), findsOneWidget);
    expect(fake.calls, contains('SYNO.FotoTeam.Browse.Folder.list'));

    await tester.tap(find.descendant(of: bottomBar, matching: find.text('日')));
    await tester.pumpAndSettle();
    expect(bloc.viewMode, 'day');

    await tester.tap(toggle);
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('gallery-bar-main')), findsOneWidget);
    expect(find.byKey(const ValueKey('gallery-bar-picker')), findsNothing);
  });

  testWidgets('从合集打开视图切换，关闭保留合集，选模式切回图库', (tester) async {
    final (bloc, _, _) = await mount(tester);
    final bottomBar = find.byType(GalleryBottomBar);
    final toggle = find.byKey(const ValueKey('gallery-view-toggle'));

    await tester.tap(find.descendant(of: bottomBar, matching: find.text('合集')));
    await tester.pumpAndSettle();
    expect(find.text('家庭相册'), findsOneWidget);

    await tester.tap(toggle);
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('gallery-bar-picker')), findsOneWidget);

    await tester.tap(toggle);
    await tester.pumpAndSettle();
    expect(find.text('家庭相册'), findsOneWidget);

    await tester.tap(toggle);
    await tester.pumpAndSettle();
    await tester
        .tap(find.descendant(of: bottomBar, matching: find.text('文件夹')));
    await tester.pumpAndSettle();
    expect(bloc.viewMode, 'folder');
    expect(find.text('Camera'), findsOneWidget);
  });

  testWidgets('个人时间线为空时仍可通过底部切换进入文件夹浏览', (tester) async {
    await mount(tester, emptyTimeline: true);
    expect(find.text('暂无照片'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('gallery-view-toggle')));
    await tester.pumpAndSettle();
    await tester.tap(find.descendant(
        of: find.byType(GalleryBottomBar), matching: find.text('文件夹')));
    await tester.pumpAndSettle();
    expect(find.text('Camera'), findsOneWidget);
  });

  testWidgets('右下角搜索可在合集发起并切换视图后退出搜索', (tester) async {
    final (bloc, _, _) = await mount(tester);
    final bottomBar = find.byType(GalleryBottomBar);

    await tester.tap(find.descendant(of: bottomBar, matching: find.text('合集')));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('gallery-search-button')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'trip');
    await tester.tap(find.text('搜索'));
    await tester.pumpAndSettle();
    expect(bloc.state, isA<GallerySearchLoaded>());
    expect(find.textContaining('trip'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('gallery-view-toggle')));
    await tester.pumpAndSettle();
    await tester.tap(find.descendant(of: bottomBar, matching: find.text('月')));
    await tester.pumpAndSettle();
    expect(bloc.state, isA<GalleryPhotosLoaded>());
    expect(bloc.viewMode, 'month');
  });

  testWidgets('返回键按层级收起视图条、退出子目录与共享空间并支持退出回调', (tester) async {
    var exited = 0;
    final (_, pageKey, _) = await mount(tester, onExit: () => exited++);
    final bottomBar = find.byType(GalleryBottomBar);
    final toggle = find.byKey(const ValueKey('gallery-view-toggle'));

    // 先收起底部视图选择器
    await tester.tap(toggle);
    await tester.pumpAndSettle();
    expect(pageKey.currentState!.handleBack(), isTrue);
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('gallery-bar-main')), findsOneWidget);

    // 文件夹子目录逐级返回
    await tester.tap(toggle);
    await tester.pumpAndSettle();
    await tester
        .tap(find.descendant(of: bottomBar, matching: find.text('文件夹')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Camera'));
    await tester.pumpAndSettle();
    expect(find.text('2026'), findsOneWidget);
    // 先关闭视图条
    expect(pageKey.currentState!.handleBack(), isTrue);
    await tester.pumpAndSettle();
    // 再退回上一级目录
    expect(pageKey.currentState!.handleBack(), isTrue);
    await tester.pumpAndSettle();
    expect(find.text('Camera'), findsOneWidget);

    // 合集 -> 共享空间 -> 合集 -> 图库 -> onExit
    await tester.tap(find.descendant(of: bottomBar, matching: find.text('合集')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('共享空间'));
    await tester.pumpAndSettle();
    expect(find.text('SharedTrip'), findsOneWidget);
    expect(pageKey.currentState!.handleBack(), isTrue);
    await tester.pumpAndSettle();
    expect(find.text('家庭相册'), findsOneWidget);
    expect(pageKey.currentState!.handleBack(), isTrue);
    await tester.pumpAndSettle();
    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();
    expect(exited, 1);
  });

  for (final cfg in [
    (width: 320.0, dark: false, scale: 1.5),
    (width: 320.0, dark: true, scale: 1.5),
    (width: 360.0, dark: false, scale: 1.0),
    (width: 360.0, dark: true, scale: 1.5),
  ]) {
    testWidgets(
      '响应式无溢出 · ${cfg.width.toInt()} · ${cfg.dark ? "dark" : "light"} · scale ${cfg.scale}',
      (tester) async {
        await mount(
          tester,
          width: cfg.width,
          dark: cfg.dark,
          scale: cfg.scale,
        );
        expect(tester.takeException(), isNull);

        await tester.tap(find.byKey(const ValueKey('gallery-view-toggle')));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);

        await tester.tap(find.byKey(const ValueKey('gallery-view-toggle')));
        await tester.pumpAndSettle();
        await tester.tap(find.descendant(
            of: find.byType(GalleryBottomBar), matching: find.text('合集')));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      },
    );
  }
}
