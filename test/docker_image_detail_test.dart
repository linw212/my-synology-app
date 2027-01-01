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

const _imageApi = 'SYNO.Docker.Image';

void main() {
  late DockerFixture fixture;
  late DockerCubit cubit;
  late Map<String, Object?> detailPayload;
  late Map<String, Object?> listPayload;
  int? detailError;
  int? listError;
  int expired = 0;

  Iterable<RequestOptions> getCalls() => fixture.calls
      .where((r) => r.data?['api'] == _imageApi && r.data?['method'] == 'get');

  setUp(() {
    expired = 0;
    detailError = null;
    listError = null;
    fixture = DockerFixture();
    fixture.caps[_imageApi] = fixture.caps[containerApi]!;
    listPayload = {
      'total': 1,
      'images': [
        {
          'id': 'sha256:abc123',
          'repository': 'demo/web',
          'tags': ['latest'],
          'size': 2097152,
        }
      ],
    };
    detailPayload = {
      'id': 'sha256:abc123',
      'size': 2097152,
      'virtual_size': 4194304,
      'ports': {'80/tcp': {}, '443': {}, 'bad-port': {}},
      'volumes': {'/data': {}, '/etc/../bad': {}, 'https://evil.invalid': {}},
      'env': ['SECRET=top-secret'],
      'cmd': ['--token=cmd-secret'],
      'entrypoint': ['/entrypoint-secret'],
    };
    final dio = Dio()
      ..interceptors.add(InterceptorsWrapper(onRequest: (r, h) {
        fixture.calls.add(r);
        final api = r.data?['api'];
        final method = r.data?['method'];
        if (api == _imageApi) {
          final err = method == 'get' ? detailError : listError;
          h.resolve(Response(
            requestOptions: r,
            data: err != null
                ? {
                    'success': false,
                    'error': {'code': err}
                  }
                : {
                    'success': true,
                    'data': method == 'get' ? detailPayload : listPayload,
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

  test('镜像详情解析 Map/List 端口与挂载并排除敏感字段', () async {
    final s1 = cubit.repository.openImageDetail('sha256:abc123');
    addTearDown(s1.close);
    final mapDetail = await s1.load();
    expect(mapDetail.ports, ['80/tcp', '443/tcp']);
    expect(mapDetail.volumes, ['/data']);
    expect(mapDetail.size, 2097152);
    expect(mapDetail.virtualSize, 4194304);

    detailPayload = {
      'ports': ['8080/udp', 9090, '8080/udp', 'bad\nport'],
      'volumes': ['/cache', '/cache', 'rel/path', '/bad\x00path'],
      'size': -1,
      'virtual_size': 'unknown',
    };
    final s2 = cubit.repository.openImageDetail('sha256:def456');
    addTearDown(s2.close);
    final listDetail = await s2.load();
    expect(listDetail.ports, ['8080/udp', '9090/tcp']);
    expect(listDetail.volumes, ['/cache']);
    expect(listDetail.size, isNull);
    expect(listDetail.virtualSize, isNull);
  });

  test('镜像详情拒绝非法 ID、非 entry.cgi 路径并支持关闭取消', () async {
    final invalid = cubit.repository.openImageDetail('../secret');
    await expectLater(invalid.load(), throwsStateError);
    invalid.close();
    expect(fixture.calls, isEmpty);

    fixture.caps[_imageApi] = {'path': 'other.cgi', 'maxVersion': 1};
    final badCap = cubit.repository.openImageDetail('sha256:abc123');
    addTearDown(badCap.close);
    await expectLater(badCap.load(), throwsException);
    expect(getCalls(), isEmpty);

    final started = Completer<RequestOptions>();
    final dio = Dio()
      ..interceptors.add(InterceptorsWrapper(onRequest: (r, h) {
        started.complete(r);
      }));
    final repo = DockerRepository(dio, 'https://nas.invalid', 'test');
    addTearDown(repo.close);
    final session = repo.openImageDetail('sha256:abc123');
    final pending = expectLater(session.load(), throwsA(isA<DioException>()));
    final request = await started.future;
    session.close();
    expect(request.cancelToken!.isCancelled, isTrue);
    await pending;
  });

  Future<void> openImages(WidgetTester t, {bool english = false}) async {
    t.view.physicalSize = const Size(320, 740);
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
    expect(getCalls(), isEmpty);
  }

  testWidgets('点击镜像按需读取脱敏详情，支持刷新、撤权清空与过期上报', (t) async {
    await openImages(t);
    await t.tap(find.text('demo/web'));
    await t.pumpAndSettle();

    final req = getCalls().single;
    expect(req.path, endsWith('/webapi/entry.cgi'));
    expect(req.followRedirects, isFalse);
    expect(req.data, {
      'api': _imageApi,
      'version': '1',
      'method': 'get',
      'identity': '"sha256:abc123"',
      '_sid': 'test',
    });
    expect(find.text('80/tcp'), findsOneWidget);
    expect(find.text('443/tcp'), findsOneWidget);
    expect(find.text('/data'), findsOneWidget);
    expect(find.text('大小 2 MiB'), findsOneWidget);
    expect(find.text('虚拟大小 4 MiB'), findsOneWidget);
    expect(find.text('为保护隐私已隐藏环境变量与启动命令'), findsOneWidget);
    expect(find.textContaining('secret'), findsNothing);

    detailError = 105;
    await t.tap(find.byTooltip('刷新').last);
    await t.pumpAndSettle();
    expect(find.text('80/tcp'), findsNothing);
    expect(find.text('当前账号没有权限'), findsOneWidget);

    detailError = 119;
    await t.tap(find.byTooltip('刷新').last);
    await t.pumpAndSettle();
    expect(expired, 1);
    expect(cubit.state.containersStatus, DockerStatus.expired);
  });

  testWidgets('英文深色窄屏展示空端口挂载与上层撤权失效', (t) async {
    detailPayload = {'ports': [], 'volumes': []};
    await openImages(t, english: true);
    await t.tap(find.text('demo/web'));
    await t.pumpAndSettle();
    expect(find.text('No exposed ports'), findsOneWidget);
    expect(find.text('No declared volumes'), findsOneWidget);
    expect(
      find.text('Environment variables and startup commands are hidden'),
      findsOneWidget,
    );
    expect(t.takeException(), isNull);

    fixture.dockerInfoError = 105;
    final refresh = cubit.refresh();
    await t.pumpAndSettle();
    await refresh;
    expect(find.text('No exposed ports'), findsNothing);
  });
}
