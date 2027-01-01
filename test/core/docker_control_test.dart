import 'dart:async';
import 'package:flutter_test/flutter_test.dart';
import 'package:my_synology_app/core/docker/docker_cubit.dart';
import 'package:my_synology_app/core/api/management_operation_guard.dart';
import 'docker_fixture.dart';

void main() {
  late DockerFixture f;
  late DockerCubit c;
  late ManagementOperationGuard guard;
  late Map<String, dynamic> row;
  late DockerContainer target;
  late List<String> writes;
  setUp(() async {
    f = DockerFixture();
    guard = ManagementOperationGuard();
    writes = [];
    row = {
      'id': 'one',
      'name': 'demo',
      'is_package': false,
      'Labels': <String, String>{},
      'State': {'Status': 'running', 'StartedAt': '2026-01-01T00:00:00Z'}
    };
    f.data[containerApi] = {
      'containers': [row],
      'total': 1
    };
    f.data[projectApi] = <String, Object>{};
    f.onControl = writes.add;
    c = DockerCubit(f.repository(), () {},
        guard: guard,
        enabled: DockerAction.values.toSet(),
        verifyDelay: Duration.zero);
    addTearDown(c.close);
    await c.refresh();
    target = c.state.containers.single;
  });
  test('外部 Compose 标签和缺失归属证据均只读', () async {
    row['Labels'] = {'com.docker.compose.project': 'hidden'};
    await c.control(target, DockerAction.stop);
    row.remove('Labels');
    await c.refresh();
    expect(c.actions(c.state.containers.single), isEmpty);
    expect(writes, isEmpty);
  });
  test('明确的方法拒绝不会滞留待确认', () async {
    f.onControl = (method) {
      writes.add(method);
      f.errors[containerApi] = 104;
    };
    await c.control(target, DockerAction.stop);
    expect(c.pending(target.id), isFalse);
    expect(writes, ['stop']);
  });
  test('写入无响应时按总预算释放锁，刷新不补发', () async {
    final blocked = f.controlDelay = Completer<void>();
    final limited = DockerCubit(f.repository(), () {},
        guard: guard,
        enabled: {DockerAction.stop},
        controlBudget: const Duration(milliseconds: 200));
    addTearDown(limited.close);
    await limited.refresh();
    expect(
        await limited
            .control(target, DockerAction.stop)
            .timeout(const Duration(seconds: 2)),
        ControlResult.pending);
    expect(guard.acquire(), isTrue);
    guard.release();
    blocked.complete();
    await limited.refresh();
    expect(limited.pending(target.id), isTrue);
    expect(writes, ['stop']);
  });
  test('预检拦截同名重建、改名、托管、未知及项目成员', () async {
    for (final patch in [
      {'id': 'two'},
      {'name': 'changed'},
      {'is_package': true},
      {'is_package': null}
    ]) {
      final old = Map.of(row);
      row.addAll(patch);
      expect(await c.control(target, DockerAction.stop),
          isNot(ControlResult.confirmed));
      row
        ..clear()
        ..addAll(old);
      await c.refresh();
    }
    f.data[projectApi] = {
      'p': {
        'name': 'project',
        'containerIds': ['one']
      }
    };
    await c.control(target, DockerAction.stop);
    expect(writes, isEmpty);
  });
  test('互斥且单次提交，启停均须回读', () async {
    expect(guard.acquire(), isTrue);
    expect(await c.control(target, DockerAction.stop), ControlResult.busy);
    guard.release();
    f.onControl = (method) {
      writes.add(method);
      row['State']['Status'] = method == 'stop' ? 'exited' : 'running';
    };
    final first = c.control(target, DockerAction.stop);
    expect(guard.acquire(), isFalse);
    expect(await c.control(target, DockerAction.stop), ControlResult.busy);
    expect(await first, ControlResult.confirmed);
    expect(await c.control(c.state.containers.single, DockerAction.start),
        ControlResult.confirmed);
    expect(writes, ['stop', 'start']);
    final post = f.calls.firstWhere((r) => r.data?['method'] == 'stop');
    expect(post.data['name'], '"demo"');
    expect(post.followRedirects, false);
  });
  test('重启时间未变时禁止重复写入，刷新确认后解除', () async {
    expect(
        await c.control(target, DockerAction.restart), ControlResult.pending);
    await c.control(target, DockerAction.restart);
    expect(writes, ['restart']);
    row['State']['StartedAt'] = '2026-01-01T00:00:02Z';
    await c.refresh();
    expect(
        c.actions(c.state.containers.single), contains(DockerAction.restart));
  });
  test('权限拒绝后禁止继续控制', () async {
    f.onControl = (method) {
      writes.add(method);
      f.errors[containerApi] = 105;
    };
    expect(await c.control(target, DockerAction.stop), ControlResult.denied);
    expect(c.actions(target), isEmpty);
  });

  test('删除仅允许已停止独立容器，并须在完整清单中确认消失', () async {
    // Running container never exposes delete.
    expect(c.actions(target), isNot(contains(DockerAction.delete)));
    expect(await c.control(target, DockerAction.delete), ControlResult.changed);
    row['State']['Status'] = 'exited';
    await c.refresh();
    final stopped = c.state.containers.single;
    expect(c.actions(stopped), contains(DockerAction.delete));

    // Truncated list after delete keeps pending status.
    f.onControl = (method) {
      writes.add(method);
      f.data[containerApi] = {'containers': []}; // missing total -> incomplete
    };
    expect(
        await c.control(stopped, DockerAction.delete), ControlResult.pending);
    expect(c.pending(stopped.id), isTrue);
    expect(writes, ['delete']);

    // Complete empty list confirms deletion and clears pending lock.
    f.data[containerApi] = {'containers': [], 'total': 0};
    await c.refresh();
    expect(c.pending(stopped.id), isFalse);
  });

  test('Compose 提交前拦截成员增删和替换，允许仅顺序变化', () async {
    final project = <String, Object>{
      'name': 'media',
      'status': 'STOPPED',
      'containerIds': ['one', 'two'],
    };
    f.data[projectApi] = {'p01': project};
    f.onProjectControl = (method, id) {
      writes.add(method);
      project['status'] = 'RUNNING';
    };
    final pc = DockerCubit(f.repository(), () {},
        enabledProjectActions: {DockerProjectAction.start},
        verifyDelay: Duration.zero);
    addTearDown(pc.close);
    Future<ControlResult> startWith(List<String> ids) async {
      project['containerIds'] = ['one', 'two'];
      await pc.refresh();
      final before = pc.state.projects.single;
      project['containerIds'] = ids;
      return pc.controlProject(before, DockerProjectAction.start);
    }

    for (final ids in [
      ['one', 'three'],
      ['one'],
      ['one', 'two', 'three'],
    ]) {
      expect(await startWith(ids), ControlResult.changed);
      expect(writes, isEmpty);
      expect(pc.projectPending('p01'), isFalse);
    }
    expect(await startWith(['two', 'one']), ControlResult.confirmed);
    expect(writes, ['start']);
  });

  test('Compose 项目启停共享互斥锁，非 JSON 流响应锁定为待确认且不重试', () async {
    final projectWrites = <String>[];
    final pRow = <String, Object>{
      'name': 'media',
      'status': 'STOPPED',
      'containerIds': ['one'],
    };
    f.data[projectApi] = {'p01': pRow};
    f.onProjectControl = (method, id) {
      projectWrites.add('$method:$id');
      if (f.projectControlResponse == null) {
        pRow['status'] = method == 'start' ? 'RUNNING' : 'STOPPED';
      }
    };
    final pc = DockerCubit(
      f.repository(),
      () {},
      guard: guard,
      enabledProjectActions: DockerProjectAction.values.toSet(),
      verifyDelay: Duration.zero,
    );
    addTearDown(pc.close);
    await pc.refresh();
    final project = pc.state.projects.single;
    expect(pc.projectActions(project), {DockerProjectAction.start});

    // Shared mutex prevents concurrent project control.
    expect(guard.acquire(), isTrue);
    expect(await pc.controlProject(project, DockerProjectAction.start),
        ControlResult.busy);
    guard.release();

    // Normal start + readback confirmation.
    expect(await pc.controlProject(project, DockerProjectAction.start),
        ControlResult.confirmed);
    expect(projectWrites, ['start:"p01"']);

    // Non-JSON stream response must stay pending and lock project without retry.
    f.projectControlResponse = 'data: starting...\n';
    final running = pc.state.projects.single;
    expect(await pc.controlProject(running, DockerProjectAction.stop),
        ControlResult.pending);
    expect(pc.projectPending(running.id), isTrue);
    await pc.controlProject(running, DockerProjectAction.stop);
    expect(projectWrites, ['start:"p01"', 'stop:"p01"']);

    // Once readback confirms STOPPED, lock clears.
    pRow['status'] = 'STOPPED';
    await pc.refresh();
    expect(pc.projectPending(running.id), isFalse);

    // 104 write rejection clears pending lock; 105 disables project controls.
    f.projectControlResponse = null;
    f.onProjectControl = (method, id) {
      projectWrites.add('$method:$id');
      f.errors[projectApi] = 104;
    };
    final stoppedProject = pc.state.projects.single;
    expect(await pc.controlProject(stoppedProject, DockerProjectAction.start),
        ControlResult.rejected);
    expect(pc.projectPending(stoppedProject.id), isFalse);
    f.errors.clear();
    await pc.refresh();
    final targetProject = pc.state.projects.single;
    f.onProjectControl = (method, id) {
      projectWrites.add('$method:$id');
      f.errors[projectApi] = 105;
    };
    expect(await pc.controlProject(targetProject, DockerProjectAction.start),
        ControlResult.denied);
    expect(pc.projectControlDenied, isTrue);
    expect(pc.state.projects, isEmpty);
    expect(pc.projectActions(targetProject), isEmpty);
  });
}
