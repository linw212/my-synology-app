import 'dart:async';
import 'package:dio/dio.dart';
import 'package:my_synology_app/core/docker/docker_repository.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:my_synology_app/app/l10n.dart';
import 'package:my_synology_app/core/docker/docker_cubit.dart';
import 'package:my_synology_app/features/docker/pages/docker_page.dart';
import 'core/docker_fixture.dart';

const api = 'SYNO.Docker.Network';

void main() {
  late DockerFixture f;
  late DockerCubit cubit;
  late int expired;
  setUp(() {
    expired = 0;
    f = DockerFixture();
    f.caps[api] = f.caps[containerApi]!;
    f.data[api] = {
      'network': [
        {
          'id': 'private-id',
          'name': 'frontend',
          'driver': 'bridge',
          'subnet': '172.16.0.0/16',
          'gateway': '172.16.0.1',
          'containers': [
            {'name': 'private-app'}
          ],
          'labels': 'private-label'
        },
        {'name': 'host', 'containers': [], 'Driver': 'private-alias'},
        {
          'name': 'other',
          'containers': 'private-value',
          'gateway': {'value': 'private-ip'}
        }
      ]
    };
    cubit = DockerCubit(f.repository(), () => expired++);
  });
  tearDown(() => cubit.close());

  test('关闭网络读取会取消进行中的请求', () async {
    final started = Completer<RequestOptions>();
    final dio = Dio()
      ..interceptors.add(InterceptorsWrapper(onRequest: (r, h) {
        started.complete(r);
      }));
    final repo = DockerRepository(dio, 'https://nas.invalid', 'test');
    addTearDown(repo.close);
    final session = repo.openNetworks();
    final pending = expectLater(session.load(), throwsA(isA<DioException>()));
    final request = await started.future;
    expect(request.queryParameters['query'], api);
    session.close();
    expect(request.cancelToken!.isCancelled, isTrue);
    await pending;
  });

  Future<void> open(WidgetTester t, {bool english = false}) async {
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = const Size(320, 740);
    addTearDown(t.view.resetPhysicalSize);
    addTearDown(t.view.resetDevicePixelRatio);
    await t.pumpWidget(MaterialApp(
      theme: english ? ThemeData.dark() : ThemeData.light(),
      localizationsDelegates: [if (english) const NasLanguage()],
      home: BlocProvider.value(value: cubit, child: const DockerPage()),
    ));
    await t.pumpAndSettle();
    expect(f.calls.any((r) => '${r.queryParameters['query']}'.contains(api)),
        isFalse);
    expect(f.count(api), 0);
    await t.tap(find.byTooltip(english ? 'Networks' : '网络列表'));
    await t.pumpAndSettle();
  }

  Future<void> refresh(WidgetTester t) async {
    await t.tap(find.byTooltip('刷新').hitTestable().last);
    await t.pumpAndSettle();
  }

  testWidgets('按需发现并仅请求 v1 list，安全字段和本地搜索', (t) async {
    await open(t);
    expect(
        f.calls.where((r) => r.queryParameters['query'] == api), hasLength(1));
    final request = f.calls.singleWhere((r) => r.data?['api'] == api);
    expect(request.path, endsWith('/webapi/entry.cgi'));
    expect(request.method, 'POST');
    expect(request.followRedirects, isFalse);
    expect(request.data,
        {'api': api, 'method': 'list', 'version': '1', '_sid': 'test'});
    for (final text in [
      'frontend',
      'bridge',
      '172.16.0.0/16',
      '172.16.0.1',
      '成员数 1',
      '成员数 0',
      '成员数 —'
    ]) {
      expect(find.textContaining(text), findsWidgets);
    }
    expect(find.textContaining('private'), findsNothing);
    await t.enterText(find.byType(TextField), ' BRIDGE ');
    await t.pumpAndSettle();
    expect(find.text('frontend'), findsOneWidget);
    expect(find.text('host'), findsNothing);
    await t.enterText(find.byType(TextField), 'private');
    await t.pumpAndSettle();
    expect(find.text('没有匹配的网络'), findsOneWidget);
    expect(f.count(api), 1);
    await t.tap(find.text('清除筛选'));
    await t.pumpAndSettle();
    expect(find.text('frontend'), findsOneWidget);
    f.data[api] = {'network': []};
    await refresh(t);
    expect(f.count(api), 2);
    expect(find.text('暂无网络'), findsOneWidget);
  });

  testWidgets('过滤网络字段控制字符，失败时提供重试按钮', (t) async {
    f.data[api] = {
      'network': [
        {
          'name': 'safe',
          'driver': 'bridge\nsecret',
          'subnet': '10.0.0.0/24\x00',
          'gateway': '10.0.0.1\tbad',
          'containers': []
        }
      ]
    };
    await open(t);
    expect(find.text('safe'), findsOneWidget);
    expect(find.textContaining('secret'), findsNothing);
    expect(find.textContaining('bad'), findsNothing);
    expect(find.textContaining('驱动 —'), findsOneWidget);
    expect(find.textContaining('子网 —'), findsOneWidget);
    expect(find.textContaining('网关 —'), findsOneWidget);
    f.data[api] = {'networks': []};
    await refresh(t);
    expect(find.text('重试'), findsOneWidget);
    f.data[api] = {
      'network': [
        {'name': 'recovered', 'driver': 'bridge', 'containers': []}
      ]
    };
    await t.tap(find.text('重试'));
    await t.pumpAndSettle();
    expect(find.text('recovered'), findsOneWidget);
  });

  testWidgets('英文深色窄屏拒绝未经验证的路径', (t) async {
    f.caps[api] = {'path': 'other.cgi', 'maxVersion': 1};
    await open(t, english: true);
    expect(find.text('Unavailable on this device'), findsOneWidget);
    expect(f.count(api), 0);
  });

  testWidgets('错误集合不能显示为空，撤权清空，过期通知认证层', (t) async {
    await open(t);
    f.data[api] = {'networks': []};
    await refresh(t);
    expect(find.textContaining('无法读取'), findsOneWidget);
    f.errors[api] = 105;
    await refresh(t);
    expect(find.text('当前账号没有权限'), findsOneWidget);
    expect(find.text('frontend'), findsNothing);
    f.errors[api] = 119;
    await refresh(t);
    expect(expired, 1);
    expect(find.textContaining('会话已过期'), findsWidgets);
  });

  testWidgets('上层撤权立即移除网络快照', (t) async {
    await open(t);
    expect(find.text('frontend'), findsOneWidget);
    f.dockerInfoError = 105;
    final pending = cubit.refresh();
    await t.pumpAndSettle();
    await pending;
    expect(find.text('frontend'), findsNothing);
  });
}
