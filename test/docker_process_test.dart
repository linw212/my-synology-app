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

void main() {
  late DockerFixture fixture;
  late DockerCubit cubit;
  late Map<String, Object> payload;
  int? error;
  Completer<void>? delay;
  Iterable<RequestOptions> requests() =>
      fixture.calls.where((r) => r.data?['method'] == 'get_process');

  setUp(() {
    fixture = DockerFixture();
    error = null;
    delay = null;
    payload = {
      'total': 2,
      'processes': [
        {
          'pid': '42',
          'command': '/secret/bin --token=secret',
          'cpu': '0.5',
          'memory': 4096,
          'memoryPercent': 2,
          'start': 'secret'
        },
        {
          'pid': 43,
          'cpu': 'secret',
          'memory': -1,
          'memoryPercent': 'Infinity',
          'password': 'secret'
        },
        {'pid': '44 secret'},
      ],
    };
    final dio = Dio()
      ..interceptors.add(InterceptorsWrapper(onRequest: (r, h) async {
        fixture.calls.add(r);
        final process = r.data?['method'] == 'get_process';
        if (process && delay != null) await delay!.future;
        h.resolve(Response(
            requestOptions: r,
            data: process && error != null
                ? {
                    'success': false,
                    'error': {'code': error}
                  }
                : {
                    'success': true,
                    'data': process
                        ? payload
                        : r.data == null
                            ? fixture.caps
                            : fixture.data[r.data['api']]
                  }));
      }));
    cubit = DockerCubit(
        DockerRepository(dio, 'https://nas.invalid', 'test'), () {});
  });
  tearDown(() => cubit.close());

  test('进程快照只保留有效数值，丢弃命令、参数、凭据与非法 PID', () async {
    final session = cubit.repository.openDetail(
        const DockerContainer(id: 'c01', name: 'library', status: 'running'));
    addTearDown(session.close);
    expect(await session.loadProcesses(), [
      (pid: 42, cpu: 0.5, memory: 4096, memoryPercent: 2),
      (pid: 43, cpu: null, memory: null, memoryPercent: null),
    ]);
  });

  test('非法名称和冲突容器不发请求', () async {
    for (final item in const [
      DockerContainer(id: 'c01', name: '../library', status: 'running'),
      DockerContainer(
          id: 'c01', name: 'library', status: 'running', conflict: true)
    ]) {
      final session = cubit.repository.openDetail(item);
      await expectLater(session.loadProcesses(), throwsStateError);
      session.close();
    }
    expect(fixture.calls, isEmpty);
  });

  Future<void> detail(WidgetTester t, {bool english = false}) async {
    t.view.physicalSize = const Size(320, 760);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.resetPhysicalSize);
    addTearDown(t.view.resetDevicePixelRatio);
    await t.pumpWidget(MaterialApp(
      theme: english ? ThemeData.dark() : ThemeData.light(),
      localizationsDelegates: [if (english) const NasLanguage()],
      home: BlocProvider.value(value: cubit, child: const DockerPage()),
    ));
    await t.pumpAndSettle();
    final row = find.text('library').last;
    await t.ensureVisible(row);
    await t.tap(row);
    await t.pumpAndSettle();
    expect(requests(), isEmpty);
  }

  testWidgets('按需请求仅传 JSON 名称，显示原始数值，刷新撤权清空并上报过期', (t) async {
    await detail(t);
    await t.tap(find.text('进程'));
    await t.pumpAndSettle();
    final request = requests().single;
    expect(request.path, endsWith('/webapi/entry.cgi'));
    expect(request.followRedirects, isFalse);
    expect(request.data, {
      'api': containerApi,
      'method': 'get_process',
      'version': '1',
      'name': '"library"',
      '_sid': 'test'
    });
    expect(find.text('PID 42'), findsOneWidget);
    expect(find.text('CPU 0.5'), findsOneWidget);
    expect(find.text('内存 4096'), findsOneWidget);
    expect(find.textContaining('secret'), findsNothing);
    error = 105;
    await t.tap(find.byTooltip('刷新').last);
    await t.pumpAndSettle();
    expect(find.text('PID 42'), findsNothing);
    expect(find.textContaining('没有权限'), findsOneWidget);
    error = 119;
    await t.tap(find.byTooltip('刷新').last);
    await t.pumpAndSettle();
    expect(cubit.state.containersStatus, DockerStatus.expired);
  });

  testWidgets('English dark narrow sheet retries empty and malformed snapshots',
      (t) async {
    await detail(t, english: true);
    payload = {'processes': [], 'total': 0};
    await t.tap(find.text('Processes'));
    await t.pumpAndSettle();
    expect(find.text('No processes'), findsOneWidget);
    payload = {};
    await t.tap(find.text('Retry').last);
    await t.pumpAndSettle();
    expect(find.textContaining('Could not load'), findsOneWidget);
    payload = {
      'processes': [
        {'pid': 7}
      ]
    };
    await t.tap(find.text('Retry').last);
    await t.pumpAndSettle();
    expect(find.text('PID 7'), findsOneWidget);
    expect(requests(), hasLength(3));
    expect(t.takeException(), isNull);
  });

  testWidgets('同名容器禁用进程入口', (t) async {
    fixture.data[containerApi] = {
      'containers': [
        for (final id in ['c01', 'c02'])
          {'id': id, 'name': 'library', 'status': 'running'},
      ],
    };
    await detail(t);
    final button = find.ancestor(
        of: find.text('进程'),
        matching: find.byWidgetPredicate((widget) => widget is TextButton));
    expect(t.widget<TextButton>(button).onPressed, isNull);
    expect(requests(), isEmpty);
  });

  testWidgets('清单刷新后同名容器换 ID，清空进程且不自动重读', (t) async {
    await detail(t);
    await t.tap(find.text('进程'));
    await t.pumpAndSettle();
    expect(find.text('PID 42'), findsOneWidget);
    fixture.data[containerApi] = {
      'containers': [
        {'id': 'replacement', 'name': 'library', 'status': 'running'},
      ],
    };
    final refresh = cubit.refresh();
    await t.pumpAndSettle();
    await refresh;
    expect(find.text('PID 42'), findsNothing);
    expect(find.textContaining('数据已失效'), findsOneWidget);
    expect(requests(), hasLength(1));
  });

  testWidgets('关闭面板取消在途进程请求', (t) async {
    await detail(t);
    delay = Completer<void>();
    await t.tap(find.text('进程'));
    await t.pumpAndSettle();
    await t.tap(find.byTooltip('关闭').last);
    await t.pumpAndSettle();
    expect(requests().single.cancelToken!.isCancelled, isTrue);
    delay!.complete();
    await t.pumpAndSettle();
    expect(find.text('PID 42'), findsNothing);
  });
}
