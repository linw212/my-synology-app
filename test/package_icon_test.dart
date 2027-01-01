import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:my_synology_app/core/packages/package_catalog.dart';
import 'package:my_synology_app/core/packages/package_cubit.dart';
import 'package:my_synology_app/core/packages/package_repository.dart';
import 'package:my_synology_app/features/management_navigation.dart';
import 'package:my_synology_app/features/packages/pages/packages_page.dart';

const png =
    'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNk+A8AAQUBAScY42YAAAAASUVORK5CYII=';
const path = '/webman/3rdparty/AudioStation/images/icon_72.png';

class _Repo extends PackageRepository {
  _Repo(Dio dio) : super(dio, 'https://nas.invalid/dsm', 'unused');

  @override
  Future<PackageList> list(
          {bool discover = false, Map<String, String>? catalog}) async =>
      PackageList([
        NasPackage.parse(
            {'id': 'AudioStation', 'status': 'running', 'icon': path})!,
        NasPackage.parse({
          'id': 'ContainerManager',
          'icon': 'https://bad.invalid/icon.png'
        })!,
      ], false);

  @override
  Future<CatalogSnapshot?> readCatalog() async => CatalogSnapshot(entries: [
        const CatalogEntry(id: 'AudioStation', name: 'AudioStation'),
      ]);
}

Dio transport(List<RequestOptions> requests) => Dio()
  ..interceptors.add(InterceptorsWrapper(onRequest: (options, handler) {
    requests.add(options);
    handler.resolve(Response(
        requestOptions: options,
        statusCode: 200,
        data: ResponseBody.fromBytes(base64Decode(png), 200)));
  }));

void main() {
  for (final dark in [false, true]) {
    testWidgets('套件清单、详情和常用入口共享同源图标并保留分类回退 dark=$dark', (tester) async {
      final requests = <RequestOptions>[];
      final cubit = PackageCubit(_Repo(transport(requests)), () {});
      addTearDown(cubit.close);
      await cubit.load();
      cubit.toggleStar('AudioStation');
      final links = ManagementLinks(
          docker: () => throw StateError('unexpected'),
          packages: () => cubit,
          music: () {},
          selectTab: (_) {});
      await tester.pumpWidget(MaterialApp(
          theme: dark ? ThemeData.dark() : ThemeData.light(),
          home: RepositoryProvider.value(
              value: links,
              child: BlocProvider.value(
                  value: cubit, child: const PackagesPage()))));
      // Browser stream and FutureBuilder callbacks can be queued outside
      // the test frame clock. Yield to the event loop before each assertion.
      Future<void> settleIcons() async {
        await tester.pumpAndSettle();
        for (var i = 0; i < 3; i++) {
          await tester.runAsync(() => Future<void>.delayed(Duration.zero));
          await tester.pumpAndSettle();
        }
      }

      await settleIcons();
      expect(requests, hasLength(1));
      expect(find.byType(Image), findsOneWidget);
      expect(find.byIcon(Icons.view_in_ar_rounded), findsOneWidget);
      await tester.tap(find.text('AudioStation'));
      await settleIcons();
      expect(find.byType(Image), findsNWidgets(2));
      await tester.tap(find.byType(CloseButton));
      await tester.pumpAndSettle();
      await tester.tap(find.text('全部套件'));
      await settleIcons();
      expect(
          find.descendant(
              of: find.byKey(const Key('package-banner')),
              matching: find.byType(Image)),
          findsOneWidget);
      final request = requests.single;
      expect(request.uri.toString(), 'https://nas.invalid/dsm$path');
      expect(request.followRedirects, isFalse);
      expect(request.data, isNull);
    });
  }

  testWidgets('已安装图标路径不可信时回退到目录同源图标', (tester) async {
    const fallbackPath = '/webman/3rdparty/ContainerManager/images/icon_72.png';
    final requests = <RequestOptions>[];
    final cubit = PackageCubit(
      _FallbackRepo(transport(requests), fallbackPath),
      () {},
    );
    addTearDown(cubit.close);
    await cubit.load();
    await cubit.loadCatalog();
    final links = ManagementLinks(
        docker: () => throw StateError('unexpected'),
        packages: () => cubit,
        music: () {},
        selectTab: (_) {});
    await tester.pumpWidget(MaterialApp(
        home: RepositoryProvider.value(
            value: links,
            child: BlocProvider.value(
                value: cubit, child: const PackagesPage()))));
    await tester.pumpAndSettle();
    for (var i = 0; i < 3; i++) {
      await tester.runAsync(() => Future<void>.delayed(Duration.zero));
      await tester.pumpAndSettle();
    }
    expect(requests, hasLength(1));
    expect(
        requests.single.uri.toString(), 'https://nas.invalid/dsm$fallbackPath');
    expect(find.byType(Image), findsOneWidget);
  });

  Future<void> checkIcons(WidgetTester tester,
      {bool failStatic = false, bool failThumb = false}) async {
    final requests = <RequestOptions>[];
    final dio = Dio()
      ..interceptors.add(InterceptorsWrapper(onRequest: (r, h) {
        if (r.uri.path.endsWith('/query.cgi')) {
          h.resolve(Response(requestOptions: r, statusCode: 200, data: {
            'success': true,
            'data': {
              'SYNO.Core.Package': {
                'path': 'entry.cgi',
                'maxVersion': 2,
                'requestFormat': 'JSON'
              },
              'SYNO.Core.Package.Server': {
                'path': 'entry.cgi',
                'maxVersion': 2,
                'requestFormat': 'JSON'
              },
              'SYNO.Core.Package.Thumb': {
                'path': 'entry.cgi',
                'maxVersion': 1,
                'requestFormat': 'JSON'
              },
              'SYNO.Core.Package.Thumb.Server': {
                'path': 'entry.cgi',
                'maxVersion': 1,
                'requestFormat': 'JSON'
              },
            }
          }));
          return;
        }
        requests.add(r);
        final api = r.data?['api'];
        if (r.method == 'GET' ||
            (failThumb && api == 'SYNO.Core.Package.Thumb')) {
          h.resolve(Response(requestOptions: r, statusCode: 500));
          return;
        }
        if (api == 'SYNO.Core.Package') {
          h.resolve(Response(requestOptions: r, statusCode: 200, data: {
            'success': true,
            'data': {
              'total': 1,
              'packages': [
                {
                  'id': 'DemoPkg',
                  'name': 'DemoPkg',
                  if (failStatic) 'icon': path,
                  'version': '1.0-1',
                  'additional': {'status': 'running', 'startable': true}
                }
              ]
            }
          }));
          return;
        }
        if (api == 'SYNO.Core.Package.Server') {
          h.resolve(Response(requestOptions: r, statusCode: 200, data: {
            'success': true,
            'data': {
              'categories': [
                {'id': 'utilities', 'dname': '实用工具'}
              ],
              'packages': [
                {
                  'id': failThumb ? 'DemoPkg' : 'RemotePkg',
                  'dname': 'RemotePkg',
                  'version': '2.0-1',
                  'source': 'syno',
                  'category': ['utilities'],
                  'thumbnail': [
                    'https://packages.example.invalid/RemotePkg/thumb_256.png'
                  ],
                }
              ]
            }
          }));
          return;
        }
        h.resolve(Response(
            requestOptions: r,
            statusCode: 200,
            data: ResponseBody.fromBytes(base64Decode(png), 200)));
      }));

    final cubit = PackageCubit(
      PackageRepository(dio, 'https://nas.invalid/dsm', 'secret-sid'),
      () {},
    );
    addTearDown(cubit.close);
    await tester.runAsync(cubit.load);
    if (failThumb) await tester.runAsync(() => cubit.loadCatalog());
    final links = ManagementLinks(
        docker: () => throw StateError('unexpected'),
        packages: () => cubit,
        music: () {},
        selectTab: (_) {});
    await tester.pumpWidget(MaterialApp(
        home: RepositoryProvider.value(
            value: links,
            child: BlocProvider.value(
                value: cubit, child: const PackagesPage()))));
    Future<void> settleIcons() async {
      await tester.pumpAndSettle();
      for (var i = 0; i < 10; i++) {
        await tester.runAsync(() => Future<void>.delayed(Duration.zero));
        await tester.pumpAndSettle();
        if (find.byType(Image).evaluate().isNotEmpty) break;
      }
    }

    await settleIcons();
    expect(find.byType(Image), findsOneWidget);
    if (failStatic || failThumb) {
      final expected = [
        if (failStatic) '/dsm$path',
        'SYNO.Core.Package.Thumb',
        if (failThumb) 'SYNO.Core.Package.Thumb.Server',
      ];
      List<String> calls() => [
            for (final r in requests)
              if (r.responseType == ResponseType.stream)
                r.method == 'GET' ? r.uri.path : r.data['api'] as String,
          ];
      expect(calls(), expected);
      final provider =
          tester.widget<Image>(find.byType(Image)).image as ResizeImage;
      expect((provider.imageProvider as MemoryImage).bytes, base64Decode(png));
      cubit.toggleStar('DemoPkg');
      await settleIcons();
      expect(find.byType(Image), findsOneWidget);
      expect(calls(), expected);
      return;
    }
    final listReq =
        requests.firstWhere((r) => r.data['api'] == 'SYNO.Core.Package');
    expect(listReq.data['additional'], isNot(contains('icon')));
    final installedThumbReq =
        requests.firstWhere((r) => r.data['api'] == 'SYNO.Core.Package.Thumb');
    expect(installedThumbReq.method, 'POST');
    expect(installedThumbReq.uri.toString(), isNot(contains('secret-sid')));

    await tester.tap(find.text('全部套件'));
    await settleIcons();
    expect(find.byType(Image), findsOneWidget);
    final serverThumbReq = requests
        .firstWhere((r) => r.data['api'] == 'SYNO.Core.Package.Thumb.Server');
    expect(serverThumbReq.method, 'POST');
    expect(serverThumbReq.uri.toString(), isNot(contains('secret-sid')));
    expect(serverThumbReq.data['bls'], 'true');
  }

  testWidgets('发现 Thumb 与 Thumb.Server 能力后通过同源 POST 加载已安装和目录图标', checkIcons);
  testWidgets('静态失败转 Thumb', (tester) => checkIcons(tester, failStatic: true));
  testWidgets('Thumb 失败转目录', (tester) => checkIcons(tester, failThumb: true));
}

class _FallbackRepo extends PackageRepository {
  _FallbackRepo(Dio dio, this.catalogPath)
      : super(dio, 'https://nas.invalid/dsm', 'unused');
  final String catalogPath;

  @override
  Future<PackageList> list(
          {bool discover = false, Map<String, String>? catalog}) async =>
      PackageList([
        NasPackage.parse({
          'id': 'ContainerManager',
          'icon': 'https://bad.invalid/icon.png',
        })!,
      ], false);

  @override
  Future<CatalogSnapshot?> readCatalog() async => CatalogSnapshot(entries: [
        CatalogEntry(
          id: 'ContainerManager',
          name: 'Container Manager',
          iconPath: catalogPath,
        ),
      ]);
}
