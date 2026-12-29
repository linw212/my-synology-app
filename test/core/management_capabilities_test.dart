import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:my_synology_app/core/api/management_capabilities.dart';
import 'package:my_synology_app/core/docker/docker_models.dart';
import 'package:my_synology_app/core/packages/package_catalog.dart';
import 'package:my_synology_app/core/packages/package_repository.dart';
import 'docker_fixture.dart';

Map<String, dynamic> _readFixture(String name) =>
    jsonDecode(File('test/fixtures/management/$name').readAsStringSync())
        as Map<String, dynamic>;

void main() {
  test('只选择已支持的版本，不能从服务端最高版本推断客户端支持', () {
    final cases = _readFixture('capabilities_cases.json');
    final spec = cases['valid'] as Map<String, dynamic>;
    expect(managementCapability(spec, {1, 2}), (version: 2, json: true));
    expect(managementCapability({...spec, 'minVersion': 2}, {1, 4}),
        (version: 4, json: true));
    expect(
        managementCapability(
            {...spec, 'minVersion': 2, 'maxVersion': 3}, {1, 4}),
        isNull);
    expect(managementCapability({'path': 'entry.cgi', 'maxVersion': 1}, {1}),
        (version: 1, json: false));
  });

  test('拒绝外部路径、缺少或矛盾的版本区间', () {
    final cases = _readFixture('capabilities_cases.json');
    for (final item in cases['invalid'] as List) {
      expect(managementCapability(item, {1, 2}), isNull);
    }
  });

  test('脱敏样本覆盖套件清单、目录、冲突和 Docker 只读响应', () async {
    final listFixture = _readFixture('packages_list.json');
    final validPkg = NasPackage.parse(
        ((listFixture['valid'] as Map)['data'] as Map)['packages'][0]);
    expect(validPkg?.id, 'Demo');
    expect(validPkg?.status, PackageStatus.running);

    final dupRows =
        ((listFixture['duplicate'] as Map)['data'] as Map)['packages'] as List;
    final ids = dupRows.map((e) => (e as Map)['id']).toSet();
    expect(dupRows.length, greaterThan(ids.length));

    final catalogFixture = _readFixture('packages_catalog.json');
    final snapshot =
        CatalogSnapshot.parse(catalogFixture['data'] as Map<String, dynamic>);
    expect(snapshot.entries, hasLength(2));
    expect(snapshot.find('Demo'), isNull);
    expect(
        snapshot.entries.every((e) => e.category == '媒体' || e.category.isEmpty),
        isTrue);

    final dockerFixture = _readFixture('docker_readonly.json');
    final server = DockerFixture();
    for (final (api, section) in [
      (containerApi, 'containers'),
      (projectApi, 'projects'),
      (resourceApi, 'resources')
    ]) {
      server.data[api] = dockerFixture[section]['data'] as Map;
    }
    final repo = server.repository();
    addTearDown(repo.close);
    await repo.discover();
    final containers = (await repo.containers()).items;
    expect(containers.map((item) => item.group),
        [DockerGroup.running, DockerGroup.stopped]);
    final project = (await repo.projects()).single;
    expect(project.id, 'p01');
    expect(project.containerIds, containers.map((item) => item.id));
    final resource = (await repo.resources()).single;
    expect(resource.name, containers.first.name);
    expect(resource.memory, 256 * 1024 * 1024);
    expect(resource.cpu, 7.5);

    final denied = _readFixture('capabilities_cases.json')['permissionDenied']
        as Map<String, dynamic>;
    expect((denied['error'] as Map)['code'], 105);
  });
}
