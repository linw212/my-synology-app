import 'package:flutter_test/flutter_test.dart';
import 'package:my_synology_app/core/docker/docker_models.dart';
import 'docker_fixture.dart';

void main() {
  for (final hints in [
    {'total': 3},
    {'has_more': true}
  ]) {
    test('首个空页与分页声明矛盾时不宣告空库 $hints', () async {
      final f = DockerFixture();
      f.data[containerApi] = {'containers': [], ...hints};
      final repo = f.repository();
      addTearDown(repo.close);
      await repo.discover();
      await expectLater(repo.containers(), throwsFormatException);
    });
  }

  test('服务端忽略分页限制时最多保留 2000 行并标明截断', () async {
    final f = DockerFixture();
    f.data[containerApi] = {
      'containers': List.generate(2001, (i) => {'id': 'c$i', 'name': 'c$i'}),
      'has_more': false
    };
    final repo = f.repository();
    addTearDown(repo.close);
    await repo.discover();
    final result = await repo.containers();
    expect(result.items.length, 2000);
    expect(result.complete, isFalse);
  });
  test('follow explicit pagination and stop repeated pages', () async {
    final f = DockerFixture();
    final first = {'id': 'x', 'name': 'x'};
    final second = {'id': 'y', 'name': 'y'};
    f.data[containerApi] = {
      'containers': [first],
      'total': 2
    };
    f.pages[1] = {
      'containers': [second],
      'total': 2
    };
    final repo = f.repository();
    addTearDown(repo.close);
    await repo.discover();
    final list = await repo.containers();
    expect(list.items.length, 2);
    expect(list.complete, isTrue);
    f.pages.clear();
    final repeated = await repo.containers();
    expect(repeated.complete, isFalse);
    expect(repeated.items.length, 1);
    expect(f.count(containerApi), 4);
    f.data[containerApi] = {
      'containers': [first],
      'has_more': true
    };
    f.pages[1] = {
      'containers': [second],
      'has_more': false
    };
    expect((await repo.containers()).items.length, 2);
  });
  test('untrusted discovery does not receive session POST', () async {
    final f = DockerFixture();
    f.caps[containerApi]!['path'] = 'https://outside.invalid/entry.cgi';
    final repo = f.repository();
    addTearDown(repo.close);
    await repo.discover();
    await expectLater(repo.containers(), throwsException);
    expect(f.count(containerApi), 0);
  });

  test('bounded JSON reads retain only selected fields', () async {
    final f = DockerFixture();
    final repo = f.repository();
    addTearDown(repo.close);
    final service = await repo.discover();
    expect(service.volume, '/volume1');
    final list = await repo.containers();
    expect(list.complete, isFalse);
    expect(list.items.first.group, DockerGroup.running);
    expect(list.items.last.group, DockerGroup.stopped);
    expect(list.items.last.exitCode, 1);
    expect(list.items.first.toString(), isNot(contains('sensitive')));
    expect((await repo.projects()).single.containerIds, ['c01', 'c02']);
    expect((await repo.resources()).single.cpu, 7.5);
    final fields =
        f.calls.firstWhere((r) => r.data?['api'] == containerApi).data;
    expect(fields['type'], '"all"');
    expect(int.parse(fields['limit']), isPositive);
    for (final r in f.calls) {
      expect(r.cancelToken, isNotNull);
      expect(r.followRedirects, isFalse);
      expect(r.data?['method'] ?? r.queryParameters['method'],
          isIn(['query', 'list', 'get']));
    }
  });
  test('empty project map valid, absent container array malformed', () async {
    final f = DockerFixture();
    f.data[projectApi] = {};
    f.data[containerApi] = {};
    final repo = f.repository();
    await repo.discover();
    expect(await repo.projects(), isEmpty);
    await expectLater(repo.containers(), throwsFormatException);
    repo.close();
  });
  test('duplicate IDs, health and unknown statuses', () async {
    final f = DockerFixture();
    f.data[containerApi] = {
      'containers': [
        {'id': 'x', 'name': 'a', 'status': 'paused'},
        {'id': 'x', 'name': 'b', 'status': 'running'},
        {
          'id': 'y',
          'name': 'c',
          'State': {
            'Status': 'running',
            'Health': {'Status': 'unhealthy'}
          }
        },
        {'id': 'z', 'name': 'd', 'status': 'new_status'}
      ],
      'total': 4
    };
    final repo = f.repository();
    await repo.discover();
    final list = await repo.containers();
    expect(list.complete, isFalse);
    expect(list.items.first.conflict, isTrue);
    expect(list.items.map((x) => x.group),
        [DockerGroup.other, DockerGroup.abnormal, DockerGroup.other]);
    repo.close();
  });
}
