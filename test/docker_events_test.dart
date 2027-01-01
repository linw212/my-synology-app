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

const _logApi = 'SYNO.Docker.Log';

void main() {
  late DockerFixture fixture;
  late DockerCubit cubit;
  late Map<String, Object?> payload;
  int? logError;
  int expired = 0;

  Iterable<RequestOptions> logCalls() =>
      fixture.calls.where((r) => r.data?['api'] == _logApi);

  setUp(() {
    expired = 0;
    logError = null;
    fixture = DockerFixture();
    fixture.caps[_logApi] = fixture.caps[containerApi]!;
    payload = {
      'total': 51,
      'info_count': 12,
      'warn_count': 3,
      'error_count': 1,
      'logs': [
        {
          'event': '\x1b[31mLogin\x1b[0m password=secret-val failed',
          'level': 'error',
          'log_type': 'system',
          'time': '2026-12-31 12:00:00',
          'user': 'private-admin',
        },
        {
          'event': 'Container started',
          'level': 'warning',
          'log_type': 'container',
          'time': 1700000000,
          'user': 'hidden-user',
        },
      ],
    };
    final dio = Dio()
      ..interceptors.add(InterceptorsWrapper(onRequest: (r, h) {
        fixture.calls.add(r);
        final api = r.data?['api'];
        final err = api == _logApi
            ? logError
            : api == null &&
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
                  'data': api == _logApi
                      ? payload
                      : api == null
                          ? fixture.caps
                          : fixture.data[api],
                },
        ));
      }));
    cubit = DockerCubit(
      DockerRepository(dio, 'https://nas.invalid', 'test'),
      () => expired++,
    );
  });

  tearDown(() => cubit.close());

  test('事件日志请求参数规范、脱敏且排除账号字段，支持取消和错误集合校验', () async {
    final s =
        cubit.repository.openEventLogs(level: 'error', keyword: 'foo\nbar');
    addTearDown(s.close);
    final page = await s.next();
    final req = logCalls().single;
    expect(req.path, endsWith('/webapi/entry.cgi'));
    expect(req.followRedirects, isFalse);
    expect(req.data, {
      'api': _logApi,
      'version': '1',
      'method': 'list',
      'action': '"load"',
      'offset': '0',
      'limit': '50',
      'sort_by': '"time"',
      'sort_dir': '"DESC"',
      'loglevel': '"error"',
      'filter_content': '"foobar"',
      'datefrom': '""',
      'dateto': '""',
      '_sid': 'test',
    });
    expect(page.infoCount, 12);
    expect(page.warnCount, 3);
    expect(page.errorCount, 1);
    expect(page.rows.first.event, 'Login password=*** failed');
    expect(page.rows.first.timeText, '2026-12-31 12:00:00');
    expect(page.rows.last.level, 'warn');
    expect(page.rows.last.timestamp, isNotNull);

    payload = {'total': 5, 'logs': []};
    final badPage = cubit.repository.openEventLogs();
    addTearDown(badPage.close);
    await expectLater(badPage.next(), throwsFormatException);

    fixture.caps[_logApi] = {'path': 'other.cgi', 'maxVersion': 1};
    final badCap = cubit.repository.openEventLogs();
    addTearDown(badCap.close);
    await expectLater(badCap.next(), throwsException);

    final started = Completer<RequestOptions>();
    final dio = Dio()
      ..interceptors.add(InterceptorsWrapper(onRequest: (r, h) {
        started.complete(r);
      }));
    final repo = DockerRepository(dio, 'https://nas.invalid', 'test');
    addTearDown(repo.close);
    final session = repo.openEventLogs();
    final pending = expectLater(session.next(), throwsA(isA<DioException>()));
    final request = await started.future;
    session.close();
    expect(request.cancelToken!.isCancelled, isTrue);
    await pending;
  });

  Future<void> openEvents(WidgetTester t, {bool english = false}) async {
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
    await t.tap(find.byTooltip(english ? 'Docker settings' : 'Docker 设置'));
    await t.pumpAndSettle();
    expect(logCalls(), isEmpty);
    final entry = find.text(english ? 'Event logs' : '事件日志');
    await t.ensureVisible(entry);
    await t.tap(entry);
    await t.pumpAndSettle();
  }

  testWidgets('按需加载事件日志，支持分级计数、关键词筛选、翻页、重试、撤权与过期', (t) async {
    await openEvents(t);
    expect(find.text('信息 12'), findsOneWidget);
    expect(find.text('警告 3'), findsOneWidget);
    expect(find.text('错误 1'), findsOneWidget);
    expect(find.text('Login password=*** failed'), findsOneWidget);
    expect(find.textContaining('secret-val'), findsNothing);
    expect(find.textContaining('private-admin'), findsNothing);
    expect(find.textContaining('hidden-user'), findsNothing);

    await t.tap(find.text('错误 1'));
    await t.pumpAndSettle();
    expect(logCalls().last.data['loglevel'], '"error"');

    await t.enterText(find.byType(TextField), 'timeout');
    await t.tap(find.byTooltip('搜索'));
    await t.pumpAndSettle();
    expect(logCalls().last.data['filter_content'], '"timeout"');

    final list = find.byType(ListView);
    await t.dragUntilVisible(find.text('加载更多'), list, const Offset(0, -300));
    payload = {
      'total': 51,
      'logs': [
        {'event': 'Page 2 event', 'level': 'info', 'log_type': 'system'}
      ],
    };
    await t.tap(find.text('加载更多'));
    await t.pumpAndSettle();
    expect(logCalls().last.data['offset'], '2');
    expect(find.text('Page 2 event'), findsOneWidget);

    payload = {'total': 0, 'logs': []};
    await t.tap(find.byTooltip('刷新'));
    await t.pumpAndSettle();
    expect(find.text('没有匹配的事件日志'), findsOneWidget);
    await t.tap(find.text('清除筛选'));
    await t.pumpAndSettle();
    expect(find.text('暂无事件日志'), findsOneWidget);

    payload = {};
    await t.tap(find.byTooltip('刷新'));
    await t.pumpAndSettle();
    expect(find.text('重试'), findsOneWidget);
    payload = {
      'total': 1,
      'logs': [
        {'event': 'Recovered event', 'level': 'info'}
      ],
    };
    await t.tap(find.text('重试'));
    await t.pumpAndSettle();
    expect(find.text('Recovered event'), findsOneWidget);

    logError = 105;
    await t.tap(find.byTooltip('刷新'));
    await t.pumpAndSettle();
    expect(find.text('Recovered event'), findsNothing);
    expect(find.text('当前账号没有权限'), findsOneWidget);

    logError = 119;
    await t.tap(find.byTooltip('刷新'));
    await t.pumpAndSettle();
    expect(expired, 1);
    expect(cubit.state.containersStatus, DockerStatus.expired);
  });

  testWidgets('加载更多时遇 105 撤权立即清空首页记录与分级计数', (t) async {
    await openEvents(t);
    expect(find.text('信息 12'), findsOneWidget);
    expect(find.text('Login password=*** failed'), findsOneWidget);

    final list = find.byType(ListView);
    await t.dragUntilVisible(find.text('加载更多'), list, const Offset(0, -300));
    logError = 105;
    await t.tap(find.text('加载更多'));
    await t.pumpAndSettle();
    expect(find.text('Login password=*** failed'), findsNothing);
    expect(find.text('信息 12'), findsNothing);
    expect(find.text('当前账号没有权限'), findsOneWidget);
  });

  testWidgets('英文深色窄屏渲染事件日志并响应上层撤权', (t) async {
    await openEvents(t, english: true);
    expect(find.text('Event logs'), findsOneWidget);
    expect(find.text('Info 12'), findsOneWidget);
    expect(t.takeException(), isNull);

    fixture.dockerInfoError = 105;
    final refresh = cubit.refresh();
    await t.pumpAndSettle();
    await refresh;
    expect(find.text('Login password=*** failed'), findsNothing);
  });
}
