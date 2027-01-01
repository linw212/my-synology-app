import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:my_synology_app/core/docker/docker_cubit.dart';
import 'package:my_synology_app/features/docker/pages/docker_page.dart';
import 'package:my_synology_app/shared/widgets/glass.dart';
import 'core/docker_fixture.dart';

void main() {
  Future<DockerCubit> mount(WidgetTester t, DockerFixture f,
      {Set<DockerAction>? enabled,
      Set<DockerProjectAction>? enabledProjectActions,
      double width = 360,
      double scale = 1,
      bool dark = false}) async {
    t.view.physicalSize = Size(width, 740);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.resetPhysicalSize);
    addTearDown(t.view.resetDevicePixelRatio);
    final c = DockerCubit(
      f.repository(),
      () {},
      enabled: enabled,
      enabledProjectActions: enabledProjectActions,
    );
    addTearDown(c.close);
    await t.pumpWidget(MaterialApp(
        theme: dark ? ThemeData.dark() : ThemeData.light(),
        home: MediaQuery(
            data: MediaQueryData(
                size: Size(width, 740), textScaler: TextScaler.linear(scale)),
            child: BlocProvider.value(value: c, child: const DockerPage()))));
    await t.pumpAndSettle();
    return c;
  }

  Future<void> tap(WidgetTester t, String label) async {
    final w = find.text(label).first;
    await t.ensureVisible(w);
    await t.tap(w);
    await t.pumpAndSettle();
  }

  testWidgets('独立容器需二次确认，取消不发请求，确认只提交一次', (t) async {
    final f = DockerFixture();
    final row = {
      'id': 'one',
      'name': 'sample',
      'is_package': false,
      'Labels': <String, String>{},
      'status': 'running'
    };
    f.data[containerApi] = {
      'containers': [row],
      'total': 1
    };
    f.data[projectApi] = <String, Object>{};
    final writes = <String>[];
    f.onControl = (method) {
      writes.add(method);
      row['status'] = 'exited';
    };
    await mount(t, f, enabled: {DockerAction.stop});
    await tap(t, 'sample');
    await tap(t, '停止');
    expect(find.byType(GlassAlert), findsOneWidget);
    expect(find.textContaining('服务将中断'), findsOneWidget);
    await tap(t, '取消');
    expect(writes, isEmpty);
    await tap(t, '停止');
    await t.tap(find.widgetWithText(FilledButton, '停止'));
    await t.pumpAndSettle();
    expect(writes, ['stop']);
    expect(find.byType(GlassAlert), findsOneWidget);
    expect(find.textContaining('已核对状态'), findsOneWidget);
  });

  testWidgets('删除已停止容器需输入精确名称，项目启停须二次确认', (t) async {
    final f = DockerFixture();
    final row = {
      'id': 'one',
      'name': 'sample',
      'is_package': false,
      'Labels': <String, String>{},
      'status': 'exited'
    };
    f.data[containerApi] = {
      'containers': [row],
      'total': 1
    };
    final pRow = {
      'name': 'media',
      'status': 'RUNNING',
      'containerIds': ['c99']
    };
    f.data[projectApi] = {'p01': pRow};
    final writes = <String>[];
    f.onControl = (method) {
      writes.add('c:$method');
      f.data[containerApi] = {'containers': [], 'total': 0};
    };
    f.onProjectControl = (method, id) {
      writes.add('p:$method:$id');
      pRow['status'] = 'STOPPED';
    };
    await mount(
      t,
      f,
      enabled: {DockerAction.delete},
      enabledProjectActions: {DockerProjectAction.stop},
    );
    await tap(t, '容器');
    await tap(t, 'sample');
    await tap(t, '删除');
    expect(find.byType(GlassAlert), findsOneWidget);
    final confirmBtn = find.widgetWithText(FilledButton, '删除');
    expect(t.widget<FilledButton>(confirmBtn).onPressed, isNull);
    await t.enterText(find.byType(TextField), 'wrong');
    await t.pumpAndSettle();
    expect(t.widget<FilledButton>(confirmBtn).onPressed, isNull);
    await t.enterText(find.byType(TextField), 'sample');
    await t.pumpAndSettle();
    expect(t.widget<FilledButton>(confirmBtn).onPressed, isNotNull);
    await t.tap(confirmBtn);
    await t.pumpAndSettle();
    expect(writes, ['c:delete']);
    await tap(t, '关闭');
    await t.binding.handlePopRoute();
    await t.pumpAndSettle();
    await t.binding.handlePopRoute();
    await t.pumpAndSettle();

    await tap(t, 'Compose');
    await tap(t, 'media');
    await tap(t, '停止项目');
    expect(find.byType(GlassAlert), findsOneWidget);
    expect(find.textContaining('1 个成员容器'), findsOneWidget);
    await tap(t, '取消');
    expect(writes, ['c:delete']);
    await tap(t, '停止项目');
    await t.tap(find.widgetWithText(FilledButton, '停止项目'));
    await t.pumpAndSettle();
    expect(writes, ['c:delete', 'p:stop:"p01"']);
    expect(find.textContaining('已核对状态'), findsOneWidget);
  });
  testWidgets('会话失效后如认证未返回，清除快照并保留重试入口', (t) async {
    final f = DockerFixture();
    final c = await mount(t, f);
    f.errors[containerApi] = 106;
    await t.pump(const Duration(seconds: 30));
    await t.pumpAndSettle();
    expect(find.text('library'), findsNothing);
    expect(find.textContaining('会话已过期'), findsWidgets);
    f.errors.clear();
    await tap(t, '重试');
    expect(c.state.containersStatus, DockerStatus.ready);
    expect(find.textContaining('会话已过期'), findsNothing);
    expect(find.text('7.5%'), findsOneWidget);
  });

  testWidgets('Compose 不将不可见或重复 ID 的成员当成已停止', (t) async {
    final f = DockerFixture();
    f.data[containerApi] = {
      'containers': [
        {'id': 'c01', 'name': 'first', 'status': 'running'},
        {'id': 'c02', 'name': 'ambiguous'},
        {'id': 'c02', 'name': 'duplicate'},
      ]
    };
    await mount(t, f);
    await tap(t, 'Compose');
    expect(find.textContaining('1/2 个成员运行'), findsNothing);
    expect(find.textContaining('部分成员不可见'), findsOneWidget);
    await tap(t, 'media');
    expect(find.text('ambiguous'), findsNothing);
    expect(find.text('first'), findsOneWidget);
  });

  testWidgets('容器刷新失败时项目不再显示旧运行比例', (t) async {
    final f = DockerFixture();
    await mount(t, f);
    await tap(t, 'Compose');
    expect(find.textContaining('1/2 个成员运行'), findsOneWidget);
    f.errors[containerApi] = 500;
    await t.pump(const Duration(seconds: 30));
    await t.pumpAndSettle();
    expect(find.textContaining('1/2 个成员运行'), findsNothing);
    expect(find.textContaining('成员状态已过期'), findsOneWidget);
    await tap(t, 'media');
    expect(find.textContaining('显示上次读取的数据'), findsWidgets);
  });

  testWidgets('从项目找成员，搜索容器和查看详情，设置手动刷新', (t) async {
    final f = DockerFixture();
    final c = await mount(t, f);
    expect(find.text('7.5%'), findsOneWidget);
    await tap(t, 'Compose');
    await tap(t, 'media');
    await tap(t, 'library');
    expect(find.text('c01'), findsOneWidget);
    expect(find.textContaining('sensitive'), findsNothing);
    for (var i = 0; i < 3; i++) {
      await t.binding.handlePopRoute();
      await t.pumpAndSettle();
    }
    await tap(t, '容器');
    await t.tap(find.byTooltip('搜索'));
    await t.pumpAndSettle();
    await t.enterText(find.byType(TextField), 'nomatch');
    await t.pumpAndSettle();
    expect(find.text('没有匹配的容器'), findsOneWidget);
    await tap(t, '清除筛选');
    expect(find.text('index'), findsOneWidget);
    await t.binding.handlePopRoute();
    await t.pumpAndSettle();
    await t.tap(find.byTooltip('Docker 设置'));
    await t.pumpAndSettle();
    await tap(t, '手动');
    expect(c.state.interval, 0);
    for (final r in f.calls) {
      if (r.method == 'POST') expect(r.data['method'], anyOf('list', 'get'));
    }
  });
  testWidgets('项目受限和资源不可用时不伪造零值，容器仍可用', (t) async {
    final f = DockerFixture();
    f.errors[projectApi] = 105;
    f.caps.remove(resourceApi);
    await mount(t, f);
    expect(find.textContaining('权限'), findsWidgets);
    expect(find.text('0%'), findsNothing);
    expect(find.text('library'), findsOneWidget);
  });
  testWidgets('空列表与权限错误分离，手动刷新后显示停止的服务', (t) async {
    final f = DockerFixture();
    f.data[containerApi] = {'containers': []};
    f.data[projectApi] = {};
    await mount(t, f);
    expect(find.text('暂无运行中的容器'), findsOneWidget);
    f.data[packageApi] = {
      'packages': [
        {'id': 'ContainerManager', 'status': 'stopped'}
      ]
    };
    f.caps.remove(containerApi);
    await t.tap(find.byTooltip('刷新'));
    await t.pumpAndSettle();
    expect(find.textContaining('服务已停止'), findsWidgets);
    expect(find.text('暂无运行中的容器'), findsNothing);
    expect(
        t
            .widget<IconButton>(find.ancestor(
                of: find.byTooltip('镜像列表'), matching: find.byType(IconButton)))
            .onPressed,
        isNull);
  });
  for (final width in [320.0, 800.0]) {
    testWidgets('深色大字布局 $width，退后台停止轮询', (t) async {
      final f = DockerFixture();
      await mount(t, f, width: width, scale: 1.5, dark: true);
      expect(t.takeException(), isNull);
      await tap(t, '容器');
      expect(t.takeException(), isNull);
      t.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      await t.pump();
      final before = f.calls.length;
      await t.pump(const Duration(minutes: 1));
      expect(f.calls.length, before);
      t.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await t.pumpAndSettle();
      expect(f.calls.length, greaterThan(before));
    });
  }
  testWidgets('部分资源缺失不伪造合计或 0%，缺失服务显示套件中心指引', (t) async {
    final f = DockerFixture();
    f.data[resourceApi] = {
      'resources': [
        {'name': 'library', 'cpu': 12.5}
      ]
    };
    await mount(t, f);
    expect(find.text('12.5%'), findsNWidgets(2));
    expect(find.text('—'), findsOneWidget);
    expect(find.text('0%'), findsNothing);
    f.data[packageApi] = {'packages': []};
    f.caps.removeWhere((k, _) => k != packageApi);
    String? jumped;
    final c = DockerCubit(f.repository(), () {});
    addTearDown(c.close);
    await t.pumpWidget(MaterialApp(
        home: BlocProvider.value(
            value: c,
            child: DockerPage(onPackages: (id) => jumped = id ?? 'none'))));
    await t.pumpAndSettle();
    expect(find.textContaining('Container Manager'), findsWidgets);
    await tap(t, '套件中心');
    expect(jumped, 'none');
  });
}
