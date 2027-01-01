import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:my_synology_app/app/l10n.dart';
import 'package:my_synology_app/core/docker/docker_cubit.dart';
import 'package:my_synology_app/core/docker/docker_repository.dart';
import 'package:my_synology_app/features/docker/pages/docker_page.dart';

import 'core/docker_fixture.dart';

const _registryApi = 'SYNO.Docker.Registry';
const _imageApi = 'SYNO.Docker.Image';

void main() {
  late DockerFixture fixture;
  late DockerCubit cubit;
  late Map<String, Object?> getPayload;
  late Map<String, Object?> searchPayload;
  int? getError;
  int? searchError;
  int expired = 0;

  Iterable<RequestOptions> registryCalls([String? method]) =>
      fixture.calls.where((r) =>
          r.data?['api'] == _registryApi &&
          (method == null || r.data?['method'] == method));

  setUp(() {
    expired = 0;
    getError = null;
    searchError = null;
    fixture = DockerFixture();
    fixture.caps[_imageApi] = fixture.caps[containerApi]!;
    fixture.caps[_registryApi] = {
      'path': 'entry.cgi',
      'minVersion': 1,
      'maxVersion': 2,
      'requestFormat': 'JSON',
    };
    getPayload = {
      'using': 'Docker Hub',
      'registries': [
        {
          'name': 'Docker Hub',
          'url': 'https://user:pass@registry.hub.docker.com/v2?token=secret',
          'username': 'secret-user',
          'password': 'secret-password',
        },
        {
          'name': 'Local Mirror',
          'url': 'https://mirror.example.invalid:5000',
          'token': 'secret-token',
        },
      ],
    };
    searchPayload = {
      'data': [
        {
          'name': 'nginx',
          'description': 'Official build of Nginx.',
          'star_count': 19000,
          'is_official': true,
        },
      ],
    };
    final dio = Dio()
      ..interceptors.add(InterceptorsWrapper(onRequest: (r, h) {
        fixture.calls.add(r);
        final api = r.data?['api'];
        final method = r.data?['method'];
        if (api == _registryApi) {
          final err = method == 'search' ? searchError : getError;
          h.resolve(Response(
            requestOptions: r,
            data: err != null
                ? {
                    'success': false,
                    'error': {'code': err}
                  }
                : {
                    'success': true,
                    'data': method == 'search' ? searchPayload : getPayload,
                  },
          ));
          return;
        }
        if (api == _imageApi) {
          h.resolve(Response(
            requestOptions: r,
            data: {
              'success': true,
              'data': {'total': 0, 'images': []},
            },
          ));
          return;
        }
        final err = api == null &&
                r.queryParameters['query'].toString().contains(containerApi)
            ? fixture.dockerInfoError
            : fixture.errors[api];
        h.resolve(Response(
          requestOptions: r,
          data: err != null
              ? {
                  'success': false,
                  'error': {'code': err}
                }
              : {
                  'success': true,
                  'data': api == null ? fixture.caps : fixture.data[api],
                },
        ));
      }));
    cubit = DockerCubit(
      DockerRepository(dio, 'https://nas.invalid', 'test'),
      () => expired++,
    );
  });

  tearDown(() => cubit.close());

  test('注册表支持 v2、剥离含凭据 URL 并映射 1052 远端失败，支持取消', () async {
    final session = cubit.repository.openRegistry();
    addTearDown(session.close);
    final snapshot = await session.loadRegistries();
    final getReq = registryCalls('get').single;
    expect(getReq.data['version'], '2');
    expect(getReq.followRedirects, isFalse);
    expect(snapshot.registries, hasLength(2));
    expect(snapshot.registries.first.url, isEmpty);
    expect(snapshot.registries.first.using, isTrue);
    expect(snapshot.registries.last.url, 'https://mirror.example.invalid:5000');

    searchError = 1052;
    await expectLater(
      session.search('nginx'),
      throwsA(isA<DockerRegistryRemoteException>()),
    );

    fixture.caps[_registryApi] = {'path': 'other.cgi', 'maxVersion': 1};
    await expectLater(session.loadRegistries(), throwsException);

    final started = <RequestOptions>[];
    final bothStarted = Completer<void>();
    final dio = Dio()
      ..interceptors.add(InterceptorsWrapper(onRequest: (r, h) {
        started.add(r);
        if (started.length == 2 && !bothStarted.isCompleted) {
          bothStarted.complete();
        }
      }));
    final repo = DockerRepository(dio, 'https://nas.invalid', 'test');
    addTearDown(repo.close);
    final cancellable = repo.openRegistry();
    final p1 =
        expectLater(cancellable.loadRegistries(), throwsA(isA<DioException>()));
    final p2 =
        expectLater(cancellable.search('nginx'), throwsA(isA<DioException>()));
    await bothStarted.future;
    cancellable.close();
    expect(started, hasLength(2));
    expect(started.every((r) => r.cancelToken!.isCancelled), isTrue);
    await p1;
    await p2;
  });

  test('cancelSearch 仅取消在途搜索，会话与已配置仓库读取仍可用', () async {
    final searchStarted = Completer<RequestOptions>();
    final dio = Dio()
      ..interceptors.add(InterceptorsWrapper(onRequest: (r, h) {
        if (r.data?['method'] == 'search') {
          searchStarted.complete(r);
          return;
        }
        final api = r.data?['api'];
        h.resolve(Response(
          requestOptions: r,
          data: {
            'success': true,
            'data': api == null ? fixture.caps : getPayload,
          },
        ));
      }));
    final repo = DockerRepository(dio, 'https://nas.invalid', 'test');
    addTearDown(repo.close);
    final session = repo.openRegistry();
    addTearDown(session.close);

    final pending = expectLater(
      session.search('nginx'),
      throwsA(isA<DioException>()),
    );
    final req = await searchStarted.future;
    session.cancelSearch();
    expect(req.cancelToken!.isCancelled, isTrue);
    await pending;

    final snapshot = await session.loadRegistries();
    expect(snapshot.registries, hasLength(2));
    expect(snapshot.registries.first.name, 'Docker Hub');
  });

  Future<void> openRegistry(WidgetTester t, {bool english = false}) async {
    t.view.physicalSize = const Size(320, 760);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.resetPhysicalSize);
    addTearDown(t.view.resetDevicePixelRatio);
    await t.pumpWidget(MaterialApp(
      theme: english ? ThemeData.dark() : ThemeData.light(),
      localizationsDelegates: [if (english) const NasLanguage()],
      locale: english ? const Locale('en') : null,
      home: BlocProvider.value(value: cubit, child: const DockerPage()),
    ));
    await t.pumpAndSettle();
    await t.tap(find.byTooltip(english ? 'Images' : '镜像列表'));
    await t.pumpAndSettle();
    expect(registryCalls(), isEmpty);
    await t.tap(find.byTooltip(english ? 'Registries' : '镜像仓库'));
    await t.pumpAndSettle();
  }

  testWidgets('打开仓库仅读已配置列表，搜索支持 1052 独立重试且不清空已配置项', (t) async {
    await openRegistry(t);
    expect(registryCalls('get'), hasLength(1));
    expect(registryCalls('search'), isEmpty);
    expect(find.text('Docker Hub'), findsOneWidget);
    expect(find.text('使用中'), findsOneWidget);
    expect(find.text('https://mirror.example.invalid:5000'), findsOneWidget);
    expect(find.textContaining('secret'), findsNothing);
    expect(find.textContaining('pass@'), findsNothing);

    await t.enterText(find.byType(TextField), 'nginx');
    await t.pumpAndSettle();
    await t.tap(find.widgetWithText(FilledButton, '搜索'));
    await t.pumpAndSettle();
    expect(registryCalls('search').single.data['q'], '"nginx"');
    expect(find.text('Official build of Nginx.'), findsOneWidget);
    expect(find.text('官方'), findsOneWidget);
    expect(find.text('★ 19000'), findsOneWidget);

    searchError = 1052;
    await t.tap(find.widgetWithText(FilledButton, '搜索'));
    await t.pumpAndSettle();
    expect(find.text('远端镜像仓库查询失败，请检查 NAS 网络或仓库配置'), findsOneWidget);
    expect(find.text('Docker Hub'), findsOneWidget);

    searchError = null;
    searchPayload = {'data': []};
    await t.tap(find.text('重试'));
    await t.pumpAndSettle();
    expect(find.text('未找到匹配的镜像'), findsOneWidget);
    await t.tap(find.text('清除筛选'));
    await t.pumpAndSettle();
    expect(find.text('搜索结果'), findsNothing);

    getError = 105;
    await t.tap(find.byTooltip('刷新'));
    await t.pumpAndSettle();
    expect(find.text('Docker Hub'), findsNothing);
    expect(find.text('当前账号没有权限'), findsOneWidget);

    getError = 119;
    await t.tap(find.byTooltip('刷新'));
    await t.pumpAndSettle();
    expect(expired, 1);
    expect(cubit.state.containersStatus, DockerStatus.expired);
  });

  testWidgets('英文深色窄屏渲染注册表并响应上层撤权', (t) async {
    await openRegistry(t, english: true);
    expect(find.text('Configured registries'), findsOneWidget);
    expect(find.text('Active'), findsOneWidget);
    expect(t.takeException(), isNull);

    fixture.dockerInfoError = 105;
    final refresh = cubit.refresh();
    await t.pumpAndSettle();
    await refresh;
    expect(find.text('Docker Hub'), findsNothing);
  });
}
