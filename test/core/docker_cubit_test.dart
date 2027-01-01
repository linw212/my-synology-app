import 'dart:async';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:my_synology_app/core/docker/docker_cubit.dart';
import 'docker_fixture.dart';

class _CountedContainer extends DockerContainer {
  _CountedContainer(String id) : super(id: id, name: id, status: 'running');
  int reads = 0;
  @override
  String get id {
    reads++;
    return super.id;
  }
}

void main() {
  test('Compose 项目和资源轮询复用容器索引，替换清单后不沿用旧成员', () {
    final items = List.generate(100, (i) => _CountedContainer('c$i'));
    final state =
        DockerState(containersStatus: DockerStatus.ready, containers: [
      ...items,
      const DockerContainer(
          id: 'x', name: 'x', status: 'unknown', conflict: true)
    ]);
    const project = DockerProject(
        id: 'p',
        name: 'p',
        status: 'RUNNING',
        containerIds: ['c99', 'missing', 'x', 'c1']);
    var current = state;
    for (var i = 0; i < 10; i++) {
      expect(current.visibleMembers(project), [items.last, items[1]]);
      current = current
          .copyWith(resources: {'c1': DockerResource(cpu: i.toDouble())});
    }
    expect(items.fold<int>(0, (n, e) => n + e.reads), items.length);
    final denied = current.copyWith(containersStatus: DockerStatus.denied);
    expect(denied.visibleMembers(project), isEmpty);
    const replacement =
        DockerContainer(id: 'c1', name: 'new', status: 'stopped');
    final updated = current.copyWith(containers: [replacement]);
    expect(updated.visibleMembers(project), [replacement]);
    expect(state.visibleMembers(project), [items.last, items[1]]);
    expect(updated.containers.clear, throwsUnsupportedError);
  });

  test('容器索引隔离外部列表修改并排除重复及冲突 ID', () {
    final source = [
      const DockerContainer(id: 'ok', name: 'ok', status: 'running'),
      const DockerContainer(id: 'dup', name: 'dup-1', status: 'running'),
      const DockerContainer(id: 'dup', name: 'dup-2', status: 'stopped'),
      const DockerContainer(id: 'dup3', name: 'dup3-1', status: 'running'),
      const DockerContainer(id: 'dup3', name: 'dup3-2', status: 'running'),
      const DockerContainer(id: 'dup3', name: 'dup3-3', status: 'running'),
      const DockerContainer(id: 'mix', name: 'mix-1', status: 'running'),
      const DockerContainer(
          id: 'mix', name: 'mix-2', status: 'unknown', conflict: true),
    ];
    final state =
        DockerState(containersStatus: DockerStatus.ready, containers: source);
    source.clear();
    const project = DockerProject(
        id: 'p',
        name: 'p',
        status: 'RUNNING',
        containerIds: ['ok', 'dup', 'dup3', 'mix']);
    expect(state.containers, hasLength(8));
    expect(state.visibleMembers(project).map((c) => c.id), ['ok']);
  });

  test('package session expiry outranks earlier Docker discovery denial',
      () async {
    for (final code in [106, 107, 119]) {
      final f = DockerFixture()..dockerInfoError = 105;
      f.errors[packageApi] = code;
      var expired = 0;
      final c = DockerCubit(f.repository(), () {
        expired++;
      });
      await c.refresh();
      expect(expired, 1);
      expect(c.state.containers, isEmpty);
      await c.close();
    }
  });

  testWidgets(
      'history capped at 12, resets on same-name replacement, ignores ambiguous names',
      (t) async {
    final f = DockerFixture();
    final c = DockerCubit(f.repository(), () {});
    c.setVisible(true);
    await t.pump(const Duration(seconds: 65));
    expect(c.state.cpuHistory.length, 12);
    expect(c.state.memoryHistory.length, 12);
    final replacement = {'id': 'new', 'name': 'library', 'status': 'running'};
    f.data[containerApi] = {
      'containers': [replacement]
    };
    await t.pump(const Duration(seconds: 25));
    expect(c.state.cpuHistory, [7.5]);
    expect(c.state.resources.keys, ['new']);
    f.data[containerApi] = {
      'containers': [
        replacement,
        {...replacement, 'id': 'other'}
      ]
    };
    await t.pump(const Duration(seconds: 30));
    expect(c.state.resources, isEmpty);
    expect(c.state.cpuHistory, isEmpty);
    await c.close();
  });
  testWidgets('resource denial remains in force after a temporary list error',
      (t) async {
    final f = DockerFixture();
    f.errors[resourceApi] = 105;
    final c = DockerCubit(f.repository(), () {});
    c.setVisible(true);
    await t.pump(const Duration(milliseconds: 1));
    expect(c.state.resourcesStatus, DockerStatus.denied);
    f.errors[containerApi] = 500;
    await t.pump(const Duration(seconds: 30));
    f.errors.clear();
    await t.pump(const Duration(seconds: 10));
    expect(f.count(resourceApi), 1);
    expect(c.state.resourcesStatus, DockerStatus.denied);
    await c.close();
  });

  test('service checks are independent of method capabilities', () async {
    final f = DockerFixture();
    final c = DockerCubit(f.repository(), () {});
    addTearDown(c.close);
    f.errors[packageApi] = 105;
    await c.refresh();
    expect(c.state.service, DockerService.unknown);
    expect(c.state.containersStatus, DockerStatus.ready);
    f.errors.clear();
    f.data[packageApi] = {
      'packages': [
        {'id': 'Docker', 'status': 'stopped'}
      ]
    };
    await c.refresh();
    expect(c.state.service, DockerService.stopped);
    expect(c.state.containers, isEmpty);
    expect(f.count(containerApi), 1);
    f.data[packageApi] = {'packages': []};
    f.caps.removeWhere((api, _) => api != packageApi);
    await c.refresh();
    expect(c.state.service, DockerService.missing);
    f.data[packageApi] = {
      'packages': [
        {'id': 'Other'},
        {}
      ]
    };
    await c.refresh();
    expect(c.state.service, DockerService.unknown);
    f.data[packageApi] = {'packages': [], 'total': 2};
    await c.refresh();
    expect(c.state.service, DockerService.unknown);
    f.errors[packageApi] = 105;
    await c.refresh();
    expect(c.state.service, DockerService.unknown);
  });
  test('manual refresh distinguishes stale snapshot from revoked access',
      () async {
    final f = DockerFixture();
    final c = DockerCubit(f.repository(), () {});
    addTearDown(c.close);
    await c.refresh();
    final project = c.state.projects.single;
    expect(c.state.visibleMembers(project), hasLength(2));
    f.errors[containerApi] = 500;
    await c.refresh();
    expect(c.state.containersStatus, DockerStatus.stale);
    expect(c.state.visibleMembers(project), hasLength(2));
    expect(c.state.containers, isNotEmpty);
    expect(c.state.resources, isEmpty);
    expect(c.state.projectsStatus, DockerStatus.ready);
    f.errors[containerApi] = 105;
    await c.refresh();
    expect(c.state.containersStatus, DockerStatus.denied);
    expect(c.state.containers, isEmpty);
    expect(c.state.visibleMembers(project), isEmpty);
  });
  testWidgets('10/20/60 resource retries survive listing renewals', (t) async {
    final f = DockerFixture();
    f.errors[resourceApi] = 500;
    final c = DockerCubit(f.repository(), () {});
    c.setVisible(true);
    await t.pump(const Duration(milliseconds: 1));
    await t.pump(const Duration(seconds: 30));
    expect(f.count(resourceApi), 3);
    await t.pump(const Duration(seconds: 59));
    expect(f.count(resourceApi), 3);
    await t.pump(const Duration(seconds: 1));
    expect(f.count(resourceApi), 4);
    await c.close();
  });

  testWidgets(
      'independent denial, resource timer, pause, manual mode and close',
      (t) async {
    final f = DockerFixture();
    f.errors[projectApi] = 105;
    final c = DockerCubit(f.repository(), () {});
    c.setVisible(true);
    await t.pump(const Duration(milliseconds: 1));
    expect(c.state.projectsStatus, DockerStatus.denied);
    expect(c.state.containers.length, 2);
    expect(c.state.resources['c01']?.memory, 268435456);
    await t.pump(const Duration(seconds: 5));
    expect(f.count(resourceApi), 2);
    await t.pump(const Duration(seconds: 25));
    expect(f.count(containerApi), 2);
    expect(f.count(projectApi), 1);
    c.setVisible(false);
    final n = f.calls.length;
    await t.pump(const Duration(minutes: 1));
    expect(f.calls.length, n);
    c.setVisible(true);
    await t.pump(const Duration(milliseconds: 1));
    expect(f.count(containerApi), 3);
    await c.setInterval(0);
    final m = f.calls.length;
    await t.pump(const Duration(minutes: 1));
    expect(f.calls.length, m);
    await c.close();
    expect(c.state.containers, isEmpty);
  });
  testWidgets('resource backoff, single flight and old responses discarded',
      (t) async {
    final f = DockerFixture();
    f.errors[resourceApi] = 500;
    final c = DockerCubit(f.repository(), () {});
    c.setVisible(true);
    await t.pump(const Duration(milliseconds: 1));
    await t.pump(const Duration(seconds: 9));
    expect(f.count(resourceApi), 1);
    f.errors.clear();
    f.delay = Completer();
    await t.pump(const Duration(seconds: 1));
    await t.pump(const Duration(seconds: 10));
    expect(f.count(resourceApi), 2);
    c.setVisible(false);
    f.delay!.complete();
    await t.pump(const Duration(milliseconds: 1));
    expect(c.state.resources, isEmpty);
    await c.close();
  });
  for (final code in [106, 107, 119]) {
    test('session $code refreshes once and clears snapshot', () async {
      final f = DockerFixture();
      int n = 0;
      final c = DockerCubit(f.repository(), () => n++);
      await c.refresh();
      f.errors.addAll({projectApi: code, containerApi: code});
      await c.refresh();
      expect(n, 1);
      expect(c.state.containers, isEmpty);
      await c.close();
    });
  }
  test('preference isolation', () async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    DockerCubit create(String user) =>
        DockerCubit(DockerFixture().repository(), () {},
            prefs: prefs, server: 'nas', user: user);
    final c = create('user1');
    await c.setInterval(15);
    await c.close();
    final a = create('user1'), b = create('user2');
    expect(a.state.interval, 15);
    expect(b.state.interval, 5);
    await a.close();
    await b.close();
  });
}
