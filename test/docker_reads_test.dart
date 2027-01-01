import 'dart:async';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:my_synology_app/core/docker/docker_cubit.dart';
import 'package:my_synology_app/core/docker/docker_repository.dart';
import 'package:my_synology_app/features/docker/pages/docker_page.dart';
import 'core/docker_fixture.dart';

const logApi = '$containerApi.Log', imageApi = 'SYNO.Docker.Image';

void main() {
  late DockerFixture f;
  late DockerCubit c;
  late BuildContext ctx;
  setUp(() {
    f = DockerFixture();
    for (final api in [logApi, imageApi]) {
      f.caps[api] = f.caps[containerApi]!;
    }
    c = DockerCubit(f.repository(), () {});
  });
  tearDown(() => c.close());
  test('关闭面板取消慢请求，发现结果到达后不再发起列表请求', () async {
    final started = Completer<RequestOptions>();
    final dio = Dio()
      ..interceptors.add(InterceptorsWrapper(onRequest: (r, h) {
        started.complete(r);
      }));
    final repository = DockerRepository(dio, 'https://nas.invalid', 'test');
    addTearDown(repository.close);
    final session = repository.openRead();
    final pending = expectLater(session.next(), throwsA(isA<DioException>()));
    final request = await started.future;
    expect(request.queryParameters['query'], imageApi);
    session.close();
    expect(request.cancelToken!.isCancelled, isTrue);
    await pending;
  });

  test('镜像不访问非 entry.cgi 路径', () async {
    f.caps[imageApi] = {'path': 'other.cgi', 'maxVersion': 1};
    final session = c.repository.openRead();
    addTearDown(session.close);
    await expectLater(session.next(), throwsA(isA<Exception>()));
    expect(f.count(imageApi), 0);
  });

  test('单页最多保留 50 行，超长日志正文截断保留前 1000 字符', () async {
    f.data[logApi] = {
      'logs': [
        for (int i = 0; i < 60; i++)
          {'docid': '$i', 'text': 'server started ${'x' * 2000}'}
      ]
    };
    final session = c.repository.openRead(
        container:
            const DockerContainer(id: 'i', name: 'demo', status: 'running'));
    addTearDown(session.close);
    final page = await session.next();
    expect(page.rows, hasLength(50));
    expect(page.rows.every((row) => row.title.startsWith('server started ')),
        isTrue);
    expect(page.rows.every((row) => row.title.length == 1001), isTrue);
    expect(page.rows.every((row) => row.title.endsWith('…')), isTrue);
    expect(page.more, isTrue);
  });

  Future<void> mount(WidgetTester t, {bool dark = false}) async {
    final refresh = c.refresh();
    await t.pumpAndSettle();
    await refresh;
    await t.pumpWidget(MaterialApp(
        theme: dark ? ThemeData.dark() : ThemeData.light(),
        home: BlocProvider.value(
            value: c,
            child: Builder(builder: (context) {
              ctx = context;
              return const Scaffold();
            }))));
    expect(f.count(logApi) + f.count(imageApi), 0);
  }

  final logCases = {
    '{"Authorization":"Bearer abc","status":200}':
        '{"Authorization":"Bearer ***","status":200}',
    r'{"password":"two \"words\" here","ok":true}':
        '{"password":"***","ok":true}',
    r"pwd='a b\'c tail' ready": "pwd='***' ready",
    'Cookie: session=abc; theme=private': 'Cookie: ***',
    '{"Cookie":"a=1; b=2","ok":true}': '{"Cookie":"***","ok":true}',
    'INFO password reset complete, cookie count 2':
        'INFO password reset complete, cookie count 2',
  };
  for (final entry in logCases.entries) {
    test('日志整值脱敏并保留上下文 ${entry.value}', () async {
      await c.refresh();
      f.data[logApi] = {
        'total': 1,
        'logs': [
          {'docid': '1', 'text': entry.key}
        ]
      };
      final session =
          f.repository().openRead(container: c.state.containers.first);
      addTearDown(session.close);
      expect((await session.next()).rows.single.title, entry.value);
    });
  }
  testWidgets('同名多容器时不按名称请求日志', (t) async {
    f.data[containerApi] = {
      'containers': [
        {'id': '1', 'name': 'app'},
        {'id': '2', 'name': 'app'}
      ]
    };
    await mount(t);
    showDockerLogs(ctx, c.state.containers.first);
    await t.pumpAndSettle();
    expect(f.count(logApi), 0);
    expect(find.textContaining('已失效'), findsOneWidget);
  });
  testWidgets('只按需读取容器日志，展示清理脱敏后的正文，按原始行数翻页并去重', (t) async {
    await mount(t, dark: true);
    f.data[logApi] = {
      'total': 6,
      'logs': [
        {
          'docid': '1',
          'text':
              '\x1b[33mWARN\x1b[0m [Timer-0] java.util.prefs - Couldn\'t lock\n',
          'stream': 'stdout'
        },
        {'docid': '1', 'text': 'duplicate'},
        {
          'docid': '2',
          'text':
              'connect password=secret123 token=tok456 Authorization: Bearer eyJabc /api?_sid=sid789',
          'stream': 'invalid',
          'created': 'invalid'
        },
        {'docid': '3', 'text': '\n', 'stream': 'stderr'},
      ]
    };
    showDockerLogs(ctx, c.state.containers.first);
    await t.pumpAndSettle();
    expect(find.textContaining('常见凭据字段已自动脱敏'), findsOneWidget);
    expect(find.text("WARN [Timer-0] java.util.prefs - Couldn't lock"),
        findsOneWidget);
    expect(find.textContaining('password=*** token=***'), findsOneWidget);
    expect(find.textContaining('Authorization: Bearer ***'), findsOneWidget);
    expect(find.textContaining('_sid=***'), findsOneWidget);
    for (final secret in [
      'secret123',
      'tok456',
      'eyJabc',
      'sid789',
      'invalid'
    ]) {
      expect(find.textContaining(secret), findsNothing);
    }
    expect(find.text('（空行）'), findsOneWidget);
    expect(find.textContaining('内容已隐藏'), findsNothing);
    expect(f.calls.last.data, containsPair('limit', '50'));
    expect(f.calls.last.data, containsPair('name', '"library"'));
    expect(f.calls.last.data, containsPair('method', 'get'));
    f.data[logApi] = {
      'total': 6,
      'logs': [
        {'docid': '1', 'text': 'duplicate'},
        {'docid': '4', 'text': 'connection refused'}
      ]
    };
    await t.tap(find.text('下一页'));
    await t.pumpAndSettle();
    expect(f.calls.last.data, containsPair('offset', '4'));
    expect(find.textContaining('WARN [Timer-0]'), findsNothing);
    expect(find.text('connection refused'), findsOneWidget);
    f.errors[logApi] = 105;
    await t.tap(find.byTooltip('刷新'));
    await t.pumpAndSettle();
    expect(find.text('connection refused'), findsNothing);
    expect(find.textContaining('没有权限'), findsOneWidget);
    expect(c.state.containersStatus, DockerStatus.ready);
  });
  testWidgets('镜像支持无标签、空列表及会话失效', (t) async {
    await mount(t);
    f.data[imageApi] = {
      'images': [
        {'id': 'i', 'repository': 'demo/app', 'size': 1024}
      ]
    };
    showDockerImages(ctx);
    await t.pumpAndSettle();
    expect(find.text('demo/app'), findsOneWidget);
    expect(find.textContaining('无标签'), findsOneWidget);
    expect(f.calls.last.data, containsPair('show_dsm', 'false'));
    f.data[imageApi] = {'images': []};
    await t.tap(find.byTooltip('刷新'));
    await t.pumpAndSettle();
    expect(find.text('暂无镜像'), findsOneWidget);
    f.errors[imageApi] = 119;
    await t.tap(find.byTooltip('刷新'));
    await t.pumpAndSettle();
    expect(c.state.containersStatus, DockerStatus.expired);
    expect(find.text('暂无镜像'), findsNothing);
  });
  testWidgets('容器不可见后丢弃已加载日志', (t) async {
    await mount(t);
    f.data[logApi] = {
      'logs': [
        {'docid': 1, 'text': 'server started'}
      ]
    };
    showDockerLogs(ctx, c.state.containers.first);
    await t.pumpAndSettle();
    expect(find.text('server started'), findsOneWidget);
    f.errors[containerApi] = 105;
    final refresh = c.refresh();
    await t.pumpAndSettle();
    await refresh;
    await t.pumpAndSettle();
    expect(find.text('server started'), findsNothing);
    expect(f.count(logApi), 1);
  });
}
