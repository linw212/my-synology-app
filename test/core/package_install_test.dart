import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:my_synology_app/core/api/management_operation_guard.dart';
import 'package:my_synology_app/core/api/synology_api.dart';
import 'package:my_synology_app/core/packages/package_catalog.dart';
import 'package:my_synology_app/core/packages/package_cubit.dart';

void main() {
  const pkgApi = 'SYNO.Core.Package';
  const serverApi = '$pkgApi.Server';
  const installApi = '$pkgApi.Installation';

  late List<RequestOptions> calls;
  late Map<String, dynamic> discovery;
  late List<Map<String, dynamic>> installed;
  late List<Map<String, dynamic>> catalog;
  late Map<String, dynamic> Function(RequestOptions) onInstall;
  late Map<String, dynamic> Function(RequestOptions) onUpgrade;
  late Map<String, dynamic> Function(RequestOptions) onStatus;
  late ManagementOperationGuard guard;
  late PackageCubit cubit;
  late List<String> changed;

  setUp(() {
    calls = [];
    changed = [];
    discovery = {
      pkgApi: {'path': 'entry.cgi', 'maxVersion': 2},
      '$pkgApi.Control': {'path': 'entry.cgi', 'maxVersion': 1},
      serverApi: {'path': 'entry.cgi', 'maxVersion': 2},
      installApi: {
        'path': 'entry.cgi',
        'maxVersion': 2,
        'requestFormat': 'JSON'
      },
    };
    installed = [
      {
        'id': 'AudioStation',
        'name': 'Audio Station',
        'version': '7.0-1',
        'source_id': 'synology',
        'additional': {
          'status': 'running',
          'startable': true,
          'has_update': true,
          'update_version': '7.1-2',
          'installed_info': {'install_path': '/volume1/@appstore/AudioStation'},
        }
      },
    ];
    catalog = [
      {
        'id': 'DemoApp',
        'name': 'Demo App',
        'version': '1.0-1',
        'source': 'syno',
        'source_id': 'synology',
      },
    ];
    onInstall = (r) => {
          'success': true,
          'data': {'taskid': 'task-101'}
        };
    onUpgrade = (r) => {
          'success': true,
          'data': {'taskid': 'task-202'}
        };
    onStatus = (r) {
      installed.add({
        'id': 'DemoApp',
        'name': 'Demo App',
        'version': '1.0-1',
        'source_id': 'synology',
        'additional': {'status': 'running'}
      });
      return {
        'success': true,
        'data': {
          'finished': true,
          'installing': false,
          'progress': 1.0,
          'success': true
        }
      };
    };

    final dio = Dio()
      ..interceptors.add(InterceptorsWrapper(onRequest: (r, h) {
        calls.add(r);
        Object data;
        if (r.method == 'GET') {
          data = {'success': true, 'data': discovery};
        } else if (r.data['api'] == pkgApi) {
          data = {
            'success': true,
            'data': {'packages': installed, 'total': installed.length}
          };
        } else if (r.data['api'] == serverApi) {
          data = {
            'success': true,
            'data': {'packages': catalog, 'complete': true}
          };
        } else if (r.data['api'] == installApi) {
          data = switch (r.data['method']) {
            'install' => onInstall(r),
            'upgrade' => onUpgrade(r),
            _ => onStatus(r),
          };
        } else {
          data = {
            'success': false,
            'error': {'code': 102}
          };
        }
        h.resolve(Response(requestOptions: r, data: data));
      }));
    guard = ManagementOperationGuard();
    cubit = PackageCubit(
      SynologyApi(dio).packages('https://nas.invalid:5001', 'sid-secret'),
      () {},
      guard: guard,
      interval: Duration.zero,
      onChanged: changed.add,
      enabledInstalls: PackageInstallAction.values.toSet(),
    );
    addTearDown(() async {
      await cubit.close();
      dio.close(force: true);
    });
  });

  test('发现阶段拒绝外部路径且不携带会话，install 映射 taskid -> task_id 并回读确认', () async {
    await cubit.load();
    await cubit.loadCatalog();
    expect(cubit.knownVolumes, ['/volume1']);

    discovery[installApi] = {
      'path': 'https://bad.invalid/entry.cgi',
      'maxVersion': 2
    };
    const entry = CatalogEntry(
      id: 'DemoApp',
      name: 'Demo App',
      version: '1.0-1',
      source: CatalogSource.official,
      sourceId: 'synology',
    );
    expect(await cubit.installPackage(entry, volumePath: '/volume1'),
        PackageInstallResult.rejected);
    expect(calls.where((r) => r.data?['api'] == installApi), isEmpty);
    expect(
      calls
          .where((r) => r.method == 'GET')
          .every((r) => !r.uri.queryParameters.containsKey('_sid')),
      isTrue,
    );

    discovery[installApi] = {
      'path': 'entry.cgi',
      'maxVersion': 2,
      'requestFormat': 'JSON'
    };
    expect(await cubit.installPackage(entry, volumePath: '/volume1'),
        PackageInstallResult.confirmed);
    final installCall = calls.firstWhere(
        (r) => r.data?['api'] == installApi && r.data['method'] == 'install');
    expect(installCall.data['volume_path'], '"/volume1"');
    expect(installCall.followRedirects, isFalse);
    final statusCall = calls.firstWhere(
        (r) => r.data?['api'] == installApi && r.data['method'] == 'status');
    expect(statusCall.data['task_id'], '"task-101"');
    expect(cubit.history.first.action, 'install');
    expect(cubit.history.first.success, isTrue);
  });

  test('finished 后若套件仍未出现则保持 pending，绝不误报成功', () async {
    await cubit.load();
    await cubit.loadCatalog();
    onStatus = (r) => {
          'success': true,
          'data': {'finished': true, 'success': true}
        };
    const entry = CatalogEntry(
      id: 'DemoApp',
      name: 'Demo App',
      version: '1.0-1',
      source: CatalogSource.official,
      sourceId: 'synology',
    );
    expect(await cubit.installPackage(entry, volumePath: '/volume1'),
        PackageInstallResult.pending);
    expect(cubit.history.first.success, isFalse);
  });

  const done = {
    'success': true,
    'data': {'finished': true, 'success': true}
  };

  for (final (version, status) in [
    ('7.0-0', 'running'),
    ('7.2-3', 'running'),
    ('7.1-2', 'upgrading'),
    ('7.1-2', 'unknown')
  ]) {
    test('升级回读 $version $status 不能确认', () async {
      await cubit.load();
      onStatus = (_) {
        installed.first['version'] = version;
        installed.first['additional']['has_update'] = false;
        installed.first['additional']['status'] = status;
        return done;
      };
      expect(await cubit.upgradePackage(cubit.state.list!.items.first),
          PackageInstallResult.pending);
    });
  }

  for (final field in ['install_path', 'update_version']) {
    test('升级预检 $field 改变时不写入', () async {
      await cubit.load();
      final extra = installed.first['additional'];
      if (field == 'install_path') {
        extra['installed_info'][field] = '/volume2/@appstore/AudioStation';
      } else {
        extra[field] = '7.2-3';
      }
      expect(await cubit.upgradePackage(cubit.state.list!.items.first),
          PackageInstallResult.changed);
      expect(calls.where((r) => r.data?['api'] == installApi), isEmpty);
    });
  }

  test('安装预检核对卷和最新目录目标', () async {
    await cubit.load();
    await cubit.loadCatalog();
    final entry = cubit.state.catalog!.entries.single;
    expect(await cubit.installPackage(entry, volumePath: '/volume9'),
        PackageInstallResult.rejected);
    catalog.first['version'] = '1.0-2';
    expect(await cubit.installPackage(entry, volumePath: '/volume1'),
        PackageInstallResult.changed);
    expect(calls.where((r) => r.data?['api'] == installApi), isEmpty);
  });

  test('安装回读版本不符时锁定控制直到完整稳定回读', () async {
    await cubit.load();
    await cubit.loadCatalog();
    final entry = cubit.state.catalog!.entries.single;
    onStatus = (_) {
      installed.add({
        ...catalog.first,
        'version': '0.9',
        'additional': {'status': 'running', 'startable': true}
      });
      return done;
    };
    expect(await cubit.installPackage(entry, volumePath: '/volume1'),
        PackageInstallResult.pending);
    bool allowed() => cubit.state.canChange(cubit.state.list!.find(entry.id)!);
    await cubit.load();
    expect(allowed(), isFalse);
    installed.last['version'] = entry.version;
    installed.add({'id': '!'});
    await cubit.load();
    expect(allowed(), isFalse);
    installed.removeLast();
    await cubit.checkUpdates();
    expect(allowed(), isTrue);
  });

  test('提交后验证被拒只锁定对应套件，目录刷新和旧列表不能解锁', () async {
    await cubit.load();
    await cubit.loadCatalog();
    onStatus = (_) => {
          'success': false,
          'error': {'code': 105}
        };
    final entry = cubit.state.catalog!.entries.single;
    expect(await cubit.installPackage(entry, volumePath: '/volume1'),
        PackageInstallResult.pending);
    await cubit.loadCatalog();
    await cubit.load();
    expect(cubit.canInstall(entry), isFalse);
    expect(cubit.canUpgrade(cubit.state.list!.items.first), isTrue);
    expect(guard.acquire(), isTrue);
    guard.release();
  });

  test('DSM 报告降级目标时不能通过目录中的高版本放行', () async {
    installed.first['additional']['update_version'] = '6.0-1';
    catalog.add({...catalog.first, 'id': 'AudioStation', 'version': '8.0-1'});
    await cubit.load();
    await cubit.loadCatalog();
    expect(cubit.canUpgrade(cubit.state.list!.items.first), isFalse);
  });

  test('提交后残缺回读不覆盖完整清单，不阻塞其他套件', () async {
    await cubit.load();
    await cubit.loadCatalog();
    onStatus = (_) {
      installed.add({'id': '!'});
      return done;
    };
    final entry = cubit.state.catalog!.entries.single;
    expect(await cubit.installPackage(entry, volumePath: '/volume1'),
        PackageInstallResult.pending);
    expect(cubit.canUpgrade(cubit.state.list!.items.first), isTrue);
  });

  test('正确识别依赖冲突、空间不足与许可向导', () async {
    await cubit.load();
    await cubit.loadCatalog();
    const entry = CatalogEntry(
      id: 'DemoApp',
      name: 'Demo App',
      version: '1.0-1',
      source: CatalogSource.official,
      sourceId: 'synology',
    );
    for (final (body, expected) in [
      (
        {
          'success': false,
          'error': {'code': 4301}
        },
        PackageInstallResult.dependencyConflict
      ),
      (
        {
          'success': false,
          'error': {'code': 4305, 'insufficient_space': true}
        },
        PackageInstallResult.insufficientSpace
      ),
      (
        {
          'success': false,
          'error': {'code': 1190, 'need_wizard': true}
        },
        PackageInstallResult.requiresDsmWizard
      ),
    ]) {
      onInstall = (_) => body;
      expect(
          await cubit.installPackage(entry, volumePath: '/volume1'), expected);
    }
  });

  test('更新 ContainerManager 复用互斥锁并触发 Docker 失效通知，完成后核对版本', () async {
    installed.first['id'] = 'ContainerManager';
    installed.first['name'] = 'Container Manager';
    await cubit.load();
    final target = cubit.state.list!.items.first;
    expect(guard.acquire(), isTrue);
    expect(await cubit.upgradePackage(target), PackageInstallResult.busy);
    guard.release();

    onStatus = (r) {
      installed.first['version'] = '7.1-2';
      installed.first['additional']['has_update'] = false;
      return {
        'success': true,
        'data': {'finished': true, 'success': true}
      };
    };
    expect(await cubit.upgradePackage(target), PackageInstallResult.confirmed);
    expect(changed, ['ContainerManager']);
    expect(guard.acquire(), isTrue);
    guard.release();
    expect(cubit.history.first.action, 'upgrade');
  });
}
