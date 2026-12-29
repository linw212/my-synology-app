import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:my_synology_app/features/dashboard/home_layout.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));
  test('原套件快捷键保留，Docker 可选且不增加底栏项', () {
    final layout = HomeLayout(['packages', 'docker'], ['docker']);
    expect(layout.quick, ['packages', 'docker']);
    expect(layout.dock, defaultDock);
    expect(defaultQuick, isNot(contains('docker')));
  });
  test('旧布局 JSON 不含 docker 时正常恢复并可手动启用 Docker', () async {
    SharedPreferences.setMockInitialValues({
      'home.layout.v1.["nas","a"]':
          '{"quick":["files","packages"],"dock":["home","files","cinema","photos","music"]}'
    });
    final prefs = await SharedPreferences.getInstance();
    final c = HomeLayoutCubit(prefs, 'nas', 'a');
    expect(c.state.quick, ['files', 'packages']);
    expect(c.state.dock, defaultDock);
    await c.save([...c.state.quick, 'docker'], c.state.dock);
    expect(HomeLayoutCubit(prefs, 'nas', 'a').state.quick,
        ['files', 'packages', 'docker']);
  });
  test('布局按主机与用户保存，过滤无效项并补全主导航', () async {
    final prefs = await SharedPreferences.getInstance();
    HomeLayoutCubit load([String host = 'nas', String user = 'a']) =>
        HomeLayoutCubit(prefs, host, user);
    final c = load();
    await c
        .save(['music', 'music', 'bad', 'files'], ['photos', 'photos', 'bad']);
    expect(load().state.quick, ['music', 'files']);
    expect(load().state.dock, ['photos', 'home', 'files', 'cinema', 'music']);
    expect(load('other').state.quick, defaultQuick);
    expect(load('nas', 'b').state.dock, defaultDock);
    await c.save([], []);
    expect(load().state.quick, defaultQuick);
    expect(load().state.dock, defaultDock);
  });
  testWidgets('编辑快捷项和底栏顺序，恢复默认', (tester) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final c =
        HomeLayoutCubit(await SharedPreferences.getInstance(), 'nas', 'a');
    await tester.pumpWidget(MaterialApp(home: HomeEditor(c)));
    await tester.tap(find.byKey(const ValueKey('toggle-files')));
    await tester.tap(find.byKey(const ValueKey('up-quick-downloads')));
    await tester.ensureVisible(find.byKey(const ValueKey('up-dock-files')));
    await tester.tap(find.byKey(const ValueKey('up-dock-files')));
    await tester.tap(find.byKey(const ValueKey('save-layout')));
    await tester.pumpAndSettle();
    expect(c.state.quick, ['downloads', 'packages', 'settings']);
    expect(c.state.dock.first, 'files');
    final reset = find.byKey(const ValueKey('reset-layout'));
    await tester.ensureVisible(reset);
    await tester.tap(reset);
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('save-layout')));
    await tester.pumpAndSettle();
    expect(c.state.quick, defaultQuick);
    expect(c.state.dock, defaultDock);
  });
  testWidgets('底栏排序后点按和拖动仍按原路由编号选择', (tester) async {
    int selected = -1;
    await tester.pumpWidget(MaterialApp(
        theme: ThemeData.dark(),
        home: Scaffold(
            bottomNavigationBar: HomeDock(
                layout: HomeLayout([], ['photos', 'music']),
                destination: 3,
                onSelect: (i) => selected = i))));
    await tester.tap(find.text('Music'));
    expect(selected, 4);
    await tester.drag(find.text('Music'), const Offset(204, 0));
    await tester.pumpAndSettle();
    expect(selected, 1);
  });
}
