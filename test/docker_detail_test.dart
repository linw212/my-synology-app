import 'dart:async';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:my_synology_app/core/docker/docker_cubit.dart';
import 'package:my_synology_app/core/docker/docker_repository.dart';
import 'package:my_synology_app/features/docker/pages/docker_page.dart';
import 'core/docker_fixture.dart';

const imageApi = 'SYNO.Docker.Image';

void main() {
  late DockerFixture f;
  late DockerCubit c;

  setUp(() {
    f = DockerFixture();
    f.caps[imageApi] = f.caps[containerApi]!;
    c = DockerCubit(f.repository(), () {});
  });
  tearDown(() => c.close());

  test('关闭配置面板取消慢请求，不发 Container.get', () async {
    final started = Completer<RequestOptions>();
    final dio = Dio()
      ..interceptors.add(InterceptorsWrapper(onRequest: (r, h) {
        started.complete(r);
      }));
    final repo = DockerRepository(dio, 'https://nas.invalid', 'test');
    addTearDown(repo.close);
    final session = repo.openDetail(
      const DockerContainer(id: 'c01', name: 'library', status: 'running'),
    );
    final pending = expectLater(session.load(), throwsA(isA<DioException>()));
    final req = await started.future;
    expect(req.queryParameters['query'], containerApi);
    session.close();
    expect(req.cancelToken!.isCancelled, isTrue);
    await pending;
  });

  test('配置详情拒绝非 entry.cgi 路径', () async {
    f.caps[containerApi] = {'path': 'other.cgi', 'maxVersion': 1};
    final session = c.repository.openDetail(
      const DockerContainer(id: 'c01', name: 'library', status: 'running'),
    );
    addTearDown(session.close);
    await expectLater(session.load(), throwsA(isA<Exception>()));
    expect(f.calls.where((r) => r.data?['method'] == 'get'), isEmpty);
  });

  test('配置解析排除宿主机路径、Env、Labels 与 Cmd，支持 profile 回退', () async {
    f.detailData = {
      'details': {
        'Env': ['SECRET=sensitive'],
        'Mounts': [
          {
            'Type': 'bind',
            'Source': '/volume1/secret-host',
            'Destination': '/data',
            'RW': true,
          },
          {
            'Type': 'bind',
            'Source': '/etc/passwd',
            'Destination': '/etc/../bad',
            'RW': false,
          }
        ],
      },
      'profile': {
        'port_bindings': [
          {'container_port': 5432, 'local_port': 15432, 'type': 'tcp'}
        ],
        'enable_restart_policy': true,
      }
    };
    final session = c.repository.openDetail(
      const DockerContainer(id: 'c01', name: 'library', status: 'running'),
    );
    addTearDown(session.close);
    final detail = await session.load();
    expect(detail.ports, hasLength(1));
    expect(detail.ports.single.hostPort, '15432');
    expect(detail.ports.single.containerPort, '5432');
    expect(detail.mounts, hasLength(2));
    expect(detail.mounts.first.destination, '/data');
    expect(detail.mounts.first.readOnly, isFalse);
    expect(detail.mounts.last.destination, isEmpty);
    expect(detail.restartPolicy, 'always');
  });

  Future<void> mountDocker(WidgetTester t,
      {double width = 360, double scale = 1, bool dark = false}) async {
    t.view.physicalSize = Size(width, 740);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.resetPhysicalSize);
    addTearDown(t.view.resetDevicePixelRatio);
    await t.pumpWidget(MaterialApp(
      theme: dark ? ThemeData.dark() : ThemeData.light(),
      home: MediaQuery(
        data: MediaQueryData(
          size: Size(width, 740),
          textScaler: TextScaler.linear(scale),
        ),
        child: BlocProvider.value(value: c, child: const DockerPage()),
      ),
    ));
    await t.pumpAndSettle();
  }

  testWidgets('打开容器详情不预取配置，点击配置后仅展示脱敏摘要并响应撤权与失效', (t) async {
    await mountDocker(t);
    final row = find.text('library').last;
    await t.ensureVisible(row);
    await t.tap(row);
    await t.pumpAndSettle();
    expect(
        f.calls.where((r) =>
            r.data?['api'] == containerApi && r.data?['method'] == 'get'),
        isEmpty);

    await t.tap(find.text('配置'));
    await t.pumpAndSettle();
    expect(
        f.calls.where((r) =>
            r.data?['api'] == containerApi && r.data?['method'] == 'get'),
        hasLength(1));
    expect(find.text('8080 → 80/tcp'), findsOneWidget);
    expect(find.text('配置端口不等于实际可达'), findsOneWidget);
    expect(find.text('/config · bind · 只读'), findsOneWidget);
    expect(find.text('为保护隐私已隐藏宿主机路径'), findsOneWidget);
    expect(find.text('bridge'), findsOneWidget);
    expect(find.text('media_net'), findsOneWidget);
    expect(find.text('除非手动停止'), findsOneWidget);
    expect(find.textContaining('sensitive'), findsNothing);
    expect(find.textContaining('secret-host-path'), findsNothing);

    f.errors[containerApi] = 105;
    await t.tap(find.byTooltip('刷新').last);
    await t.pumpAndSettle();
    expect(find.text('8080 → 80/tcp'), findsNothing);
    expect(find.textContaining('没有权限'), findsOneWidget);

    f.errors[containerApi] = 119;
    await t.tap(find.byTooltip('关闭').last);
    await t.pumpAndSettle();
    await t.tap(find.text('配置'));
    await t.pumpAndSettle();
    // Reopening after refresh fails keeps session expiration handling working.
    final refresh = c.refresh();
    await t.pumpAndSettle();
    await refresh;
    expect(c.state.containersStatus, DockerStatus.expired);
  });

  testWidgets('镜像独立页支持分页加载、本地筛选、空态、权限与深色大字布局', (t) async {
    f.data[imageApi] = {
      'total': 51,
      'images': [
        for (var i = 0; i < 50; i++)
          {
            'id': 'img$i',
            'repository': i == 0 ? 'alpha/app' : 'repo/item$i',
            if (i != 0) 'tags': ['v$i'],
            'size': 2097152,
          }
      ]
    };
    await mountDocker(t, width: 320, scale: 1.5, dark: true);
    await t.tap(find.byTooltip('镜像列表'));
    await t.pumpAndSettle();
    expect(t.takeException(), isNull);
    expect(find.text('alpha/app'), findsOneWidget);
    expect(find.textContaining('无标签'), findsOneWidget);
    expect(find.textContaining('2 MiB'), findsWidgets);

    await t.tap(find.byTooltip('搜索'));
    await t.pumpAndSettle();
    await t.enterText(find.byType(TextField), 'nomatch');
    await t.pumpAndSettle();
    expect(find.text('没有匹配的镜像'), findsOneWidget);
    await t.tap(find.text('清除筛选'));
    await t.pumpAndSettle();
    expect(find.text('alpha/app'), findsOneWidget);

    // Load next page
    f.data[imageApi] = {
      'total': 51,
      'images': [
        {
          'id': 'img50',
          'repository': 'zeta/final',
          'tags': ['latest'],
          'size': 4194304
        }
      ]
    };
    final list = find.byType(ListView);
    await t.dragUntilVisible(
      find.text('加载更多'),
      list,
      const Offset(0, -400),
    );
    await t.pumpAndSettle();
    await t.tap(find.text('加载更多'));
    await t.pumpAndSettle();
    expect(f.calls.last.data, containsPair('offset', '50'));
    await t.dragUntilVisible(
      find.text('zeta/final'),
      list,
      const Offset(0, -400),
    );
    expect(find.text('zeta/final'), findsOneWidget);

    // Empty state on refresh
    f.data[imageApi] = {'images': []};
    await t.tap(find.byTooltip('刷新'));
    await t.pumpAndSettle();
    expect(find.text('暂无镜像'), findsOneWidget);

    // Permission denied
    f.errors[imageApi] = 105;
    await t.tap(find.byTooltip('刷新'));
    await t.pumpAndSettle();
    expect(find.textContaining('没有权限'), findsOneWidget);

    // Session expired
    f.errors[imageApi] = 119;
    await t.tap(find.byTooltip('刷新'));
    await t.pumpAndSettle();
    expect(c.state.containersStatus, DockerStatus.expired);
  });

  testWidgets('同名多容器禁用配置按钮', (t) async {
    f.data[containerApi] = {
      'containers': [
        {'id': '1', 'name': 'dup', 'status': 'running'},
        {'id': '2', 'name': 'dup', 'status': 'running'},
      ]
    };
    await mountDocker(t);
    await t.tap(find.text('dup').first);
    await t.pumpAndSettle();
    expect(
      t
          .widget<TextButton>(find.ancestor(
            of: find.text('配置'),
            matching: find.byType(TextButton),
          ))
          .onPressed,
      isNull,
    );
  });
}
