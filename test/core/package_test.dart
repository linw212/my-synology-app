import 'dart:convert';
import 'package:my_synology_app/core/api/management_operation_guard.dart';

import 'package:shared_preferences/shared_preferences.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:my_synology_app/core/api/synology_api.dart';
import 'package:my_synology_app/core/packages/package_cubit.dart';
import 'package:my_synology_app/core/packages/package_repository.dart';

void main() {
  test('ctl_stop 禁止控制时旧字段不能重新开放启停', () {
    for (final status in ['running', 'stopped']) {
      for (final flag in ['no', false, 0, 'false', 'yes']) {
        final item = NasPackage.parse({
          'id': 'sample',
          'status': status,
          'startable': true,
          'additional': {
            'installed_info': {'ctl_stop': flag}
          }
        });
        expect(item!.action,
            flag == 'yes' ? (status == 'running' ? 'stop' : 'start') : null);
      }
    }
  });

  const service = 'SYNO.Core.Package';
  const control = '$service.Control';
  final calls = <RequestOptions>[];
  late Map<String, dynamic> discovery;
  late ManagementOperationGuard guard;
  late PackageCubit cubit;
  late List<dynamic> items;
  late int expired;
  int? listError, controlError;
  late bool apply, disconnect;
  late SharedPreferences prefs;
  late Dio dio;
  bool revoke = false;
  Iterable<RequestOptions> writes() =>
      calls.where((r) => r.data?['api'] == control);
  Map error(int code) => {
        'success': false,
        'error': {
          'code': code,
          'message': 'https://nas.invalid/?_sid=sensitive'
        }
      };
  setUp(() async {
    revoke = false;
    SharedPreferences.setMockInitialValues({});
    prefs = await SharedPreferences.getInstance();
    calls.clear();
    listError = controlError = null;
    expired = 0;
    apply = true;
    disconnect = false;
    discovery = {
      service: {'path': 'entry.cgi', 'maxVersion': 4},
      control: {'path': 'entry.cgi', 'maxVersion': 1, 'requestFormat': 'JSON'}
    };
    items = [
      {
        'id': 'AudioStation',
        'name': 'Audio Station',
        'version': '7.0',
        'additional': {
          'startable': true,
          'status': 'running',
          'maintainer': 'Example'
        }
      },
      {
        'id': 'System',
        'name': 'System',
        'status': 'stopped',
        'startable': false
      },
    ];
    dio = Dio()
      ..interceptors.add(InterceptorsWrapper(onRequest: (r, h) {
        calls.add(r);
        Object result;
        if (r.method == 'GET') {
          result = {'success': true, 'data': discovery};
        } else if (r.data['api'] == '$service.Server') {
          result = {
            'success': true,
            'data': {
              'packages': [
                {'id': 'AudioStation', 'version': '7.2-3'},
                {'id': 'System', 'version': '1.0'}
              ]
            }
          };
        } else if (r.data['api'] == service) {
          result = listError == null ||
                  (const {101, 120}.contains(listError) &&
                      !r.data['additional'].contains('installed_info'))
              ? {
                  'success': true,
                  'data': {'packages': items}
                }
              : error(listError!);
        } else {
          if (disconnect) {
            h.reject(DioException.connectionError(
                requestOptions: r,
                reason: 'https://nas.invalid/?_sid=sensitive'));
            return;
          }
          if (apply && controlError == null) {
            if (revoke) items.first['additional']['startable'] = false;
            items.first['additional']['status'] =
                r.data['method'] == 'stop' ? 'stopped' : 'running';
          }
          result =
              controlError == null ? {'success': true} : error(controlError!);
        }
        h.resolve(Response(requestOptions: r, data: result));
      }));
    guard = ManagementOperationGuard();
    cubit = PackageCubit(
        SynologyApi(dio).packages('https://nas.invalid:5001', 'sensitive'),
        () => expired++,
        guard: guard,
        interval: Duration.zero,
        prefs: prefs,
        server: 'nas',
        user: 'user');
    addTearDown(() async {
      if (!cubit.isClosed) await cubit.close();
      dio.close(force: true);
    });
  });

  test('套件管理与容器操作共用互斥锁，失败后释放', () async {
    items.first['id'] = 'ContainerManager';
    await cubit.load();
    final item = cubit.state.list!.items.first;
    expect(guard.acquire(), isTrue);
    await cubit.change(item);
    expect(writes(), isEmpty);
    guard.release();
    controlError = 105;
    final pending = cubit.change(item);
    expect(guard.acquire(), isFalse);
    await pending;
    expect(writes(), hasLength(1));
    expect(guard.acquire(), isTrue);
    guard.release();
  });

  test('重启须先确认停止，再启动并验证，连点不重复发送', () async {
    await cubit.load();
    final item = cubit.state.list!.items.first;
    final pending = cubit.change(item, restart: true);
    expect(cubit.state.operating, item.id);
    await Future.wait([pending, cubit.change(item, restart: true)]);
    expect(writes().map((r) => r.data['method']), ['stop', 'start']);
    expect(cubit.state.notice, '套件已重启');
    expect(cubit.history.single.success, isTrue);
  });

  test('重启中失去启动权限不得继续，记录失败', () async {
    await cubit.load();
    revoke = true;
    await cubit.change(cubit.state.list!.items.first, restart: true);
    expect(writes().single.data['method'], 'stop');
    expect(cubit.history.single.success, isFalse);
    expect(cubit.state.error, contains('已停止'));
  });

  test('重启在停止后失去权限仍须通知 Docker 清除旧快照', () async {
    items.first['id'] = 'ContainerManager';
    final changed = <String>[];
    final linked = PackageCubit(
        SynologyApi(dio).packages('https://nas.invalid', 'test'), () {},
        interval: Duration.zero, onChanged: changed.add);
    addTearDown(linked.close);
    await linked.load();
    revoke = true;
    await linked.change(linked.state.list!.find('ContainerManager')!,
        restart: true);
    expect(writes().single.data['method'], 'stop');
    expect(changed, ['ContainerManager']);
  });

  test('同名同版本的套件来源改变后不能沿用旧确认', () async {
    items.first['source_id'] = 'first';
    await cubit.load();
    items.first['source_id'] = 'second';
    await cubit.change(cubit.state.list!.items.first);
    expect(writes(), isEmpty);
    expect(cubit.state.notice, '套件状态已变化，请重新查看');
  });

  test('启停状态未确认不得进入重启第二阶段', () async {
    await cubit.load();
    apply = false;
    await cubit.change(cubit.state.list!.items.first, restart: true);
    expect(writes().length, 1);
    expect(cubit.state.error, contains('尚未确认'));
  });

  test('常用和操作记录按服务器、账号隔离且可恢复', () async {
    await cubit.load();
    cubit.toggleStar('AudioStation');
    await cubit.change(cubit.state.list!.items.first);
    PackageCubit restore(String host, String user) {
      final c = PackageCubit(
          SynologyApi(dio).packages('https://nas.invalid', 'sensitive'), () {},
          prefs: prefs, server: host, user: user);
      addTearDown(c.close);
      return c;
    }

    final same = restore('nas', 'user');
    expect(same.starred('AudioStation'), isTrue);
    expect(same.history.single.action, 'stop');
    expect(restore('nas', 'other').history, isEmpty);
    expect(restore('other', 'user').starred('AudioStation'), isFalse);
    expect(prefs.getKeys().map((k) => prefs.get(k)).toString(),
        isNot(contains('sensitive')));
  });

  test('仅显式检查时查询兼容目录，保留已安装清单且不提交控制', () async {
    await cubit.load();
    await cubit.checkUpdates();
    expect(cubit.state.list!.items, isNotEmpty);
    expect(cubit.state.notice, contains('目录'));
    discovery['$service.Server'] = {'path': 'entry.cgi', 'maxVersion': 2};
    await cubit.checkUpdates();
    expect(cubit.state.list!.items.first.updateVersion, '7.2-3');
    expect(cubit.state.list!.items.first.hasUpdate, isTrue);
    expect(cubit.state.list!.items.last.hasUpdate, isFalse);
    discovery.remove('$service.Server');
    discovery.remove(control);
    await cubit.checkUpdates();
    expect(cubit.state.list!.items.first.hasUpdate, isFalse);
    expect(cubit.state.list!.control, isFalse);
    await cubit.load();
    expect(cubit.state.list!.items.first.hasUpdate, isFalse);
    expect(writes(), isEmpty);
  });

  test('可选详情处理关联项、位置和不可信图标', () {
    final item = NasPackage.parse({
      'id': 'one',
      'additional': {
        'installed_info': {'install_path': '/volume1'},
        'dependent_packages': [
          {'id': 'two'},
          'three',
          'https://bad.invalid'
        ],
        'icon': 'https://bad.invalid',
        'available_operation': ['upgrade']
      }
    })!;
    expect(item.dependencies, ['two', 'three']);
    expect(item.location, '/volume1');
    expect(item.icon, isNull);
    expect(item.hasUpdate, isTrue);
  });

  test('比较 DSM 版本时独立处理构建号，不把旧版大构建号误判为升级', () {
    NasPackage item(String version, String candidate) =>
        NasPackage.parse({'id': 'demo', 'version': version},
            candidate: candidate)!;
    expect(item('7.0-4321', '7.0.1-12').hasUpdate, isTrue);
    expect(item('7.0.1-12', '7.0-4321').hasUpdate, isFalse);
    expect(item('7.0.0-12', '7.0-13').hasUpdate, isTrue);
    expect(item('7.0-12', '8.0-beta').hasUpdate, isFalse);
  });

  test('基础字段降级只读，完整响应恢复后才允许启停', () async {
    final repo = PackageRepository(dio, 'https://nas.invalid', 'fixture');
    addTearDown(repo.close);
    for (final code in [101, 120]) {
      listError = code;
      final basic = await repo.list();
      expect(basic.control, isFalse);
      await expectLater(
          repo.control(basic.find('AudioStation')!), throwsA(anything));
      expect(writes(), isEmpty);
      listError = null;
      expect((await repo.list()).control, isTrue);
    }
  });

  test('list 不请求 icon，遇 101 或 120 时降级为基础字段', () async {
    for (final code in [101, 120]) {
      calls.clear();
      listError = code;
      await cubit.load();
      final lists = calls.where((r) => r.data?['method'] == 'list').toList();
      expect(lists.length, 2, reason: 'code=$code');
      expect(lists.first.data['additional'], isNot(contains('"icon"')));
      expect(lists.first.data['additional'], contains('installed_info'));
      expect(lists.last.data['additional'], isNot(contains('installed_info')));
      expect(lists.last.data['additional'], contains('status'));
      expect(writes(), isEmpty);
    }
  });

  test('解析真实 DSM 7.4 installed_info.path、Map 依赖与 upgrade 对象', () {
    final item = NasPackage.parse({
      'id': 'DemoPkg',
      'name': 'Demo Package',
      'version': '4.10.2.0-724100200',
      'additional': {
        'status': 'running',
        'startable': true,
        'installed_info': {
          'is_brick': false,
          'is_broken': false,
          'path': '/volume2/@appstore/DemoPkg',
        },
        'dependent_packages': {
          'SMBService': '',
          'WebStation': {'>=': '3.0.0-0280'},
        },
        'available_operation': {
          'upgrade': {
            'version': '4.10.3.0-724100300',
            'changelog': '<p>Fix crash</p><br><li>Better speed</li>',
          },
        },
      },
    })!;
    expect(item.location, '/volume2/@appstore/DemoPkg');
    expect(item.dependencies, ['SMBService', 'WebStation']);
    expect(item.dsmUpgrade, isTrue);
    expect(item.hasUpdate, isTrue);
    expect(item.offeredVersion, '4.10.3.0-724100300');
    expect(item.updateVersion, '4.10.3.0-724100300');
    expect(item.releaseNotes, 'Fix crash\n\nBetter speed');
  });

  test('协商列表版本，凭据只随表单提交，识别字段及只读限制', () async {
    await cubit.load();
    expect(calls.first.uri.queryParameters['query'],
        '$service,$control,$service.Thumb,$service.Thumb.Server');
    expect(
        calls.every((r) =>
            !r.followRedirects && !r.uri.toString().contains('sensitive')),
        isTrue);
    final r = calls.last;
    expect(r.uri.path, '/webapi/entry.cgi');
    expect(r.method, 'POST');
    expect(r.data['version'], '2');
    expect(r.data['_sid'], 'sensitive');
    expect(jsonDecode(r.data['additional']), contains('status'));
    final list = cubit.state.list!;
    expect(list.items.first.matches('EXAMP'), isTrue);
    expect(list.items.first.matches('audiostation'), isTrue);
    expect(list.items.first.action, 'stop');
    expect(cubit.state.canChange(list.items.last), isFalse);
    await cubit.change(list.items.last);
    expect(writes(), isEmpty);
  });

  test('无控制接口、禁停、未知或变更中均不可写', () async {
    discovery.remove(control);
    await cubit.load();
    expect(cubit.state.list!.control, isFalse);
    await cubit.change(cubit.state.list!.items.first);
    expect(writes(), isEmpty);
    for (final status in ['running', 'stopping', 'unknown', null]) {
      final item = NasPackage.parse(
          {'id': 'pkg', 'status': status, 'startable': true, 'stoppable': 0})!;
      expect(item.action, isNull);
    }
  });

  test('拒绝外部路径与不兼容版本，发现阶段不携带凭据', () async {
    for (final spec in [
      null,
      {'path': 'https://other.invalid/entry.cgi', 'maxVersion': 1},
      {'path': 'entry.cgi', 'minVersion': 3, 'maxVersion': 5}
    ]) {
      discovery[service] = spec;
      await cubit.load();
      expect(cubit.state.error, PackageRepository.unavailable);
    }
    expect(
        calls.every((r) =>
            r.method == 'GET' && !r.uri.queryParameters.containsKey('_sid')),
        isTrue);
  });

  test('清单仅部分行有效时保留可见更新但隐藏总数', () async {
    items.first['has_update'] = true;
    items.add({'id': 'bad&id=two'});
    await cubit.load();
    expect(cubit.state.list!.complete, isFalse);
    expect(cubit.state.list!.items.first.dsmUpgrade, isTrue);
    expect(cubit.state.updateCount, 0);
    await cubit.loadCatalog();
    expect(cubit.state.updateCount, 0);
    items.removeLast();
    await cubit.load();
    expect(cubit.state.updateCount, 1);
  });

  test('空清单、异常标识、重复项、原始地址与错误正文分离', () async {
    final item = items.first;
    items = [];
    await cubit.load();
    expect(cubit.state.list!.items, isEmpty);
    expect(cubit.state.error, isNull);
    for (final bad in [
      [
        {'id': 'bad&id=two'}
      ],
      [item, item]
    ]) {
      items = bad;
      await cubit.load();
      expect(cubit.state.error, contains('有效响应'));
    }
    expect(
        NasPackage.parse({
          'id': 'ok',
          'description': 'https://nas.invalid/?_sid=sensitive'
        })!
            .description,
        isEmpty);
  });

  test('权限不足保留旧清单并禁用操作，仅会话失效通知认证模块', () async {
    await cubit.load();
    final first = cubit.state.list!.items.first;
    listError = 105;
    await cubit.load();
    expect(cubit.state.error, contains('权限'));
    expect(cubit.state.error, isNot(contains('sensitive')));
    expect(expired, 0);
    expect(cubit.state.list!.items.first, same(first));
    await cubit.change(first);
    expect(writes(), isEmpty);
    listError = 119;
    await cubit.load();
    expect(expired, 1);
  });

  test('单次写入，拦截连点和过期目标，回读确认后可启动', () async {
    await cubit.load();
    final first = cubit.state.list!.items.first;
    await Future.wait([cubit.change(first), cubit.change(first), cubit.load()]);
    expect(cubit.state.notice, '套件已停止');
    expect(writes().single.data['id'], '"AudioStation"');
    expect(writes().single.data['method'], 'stop');
    expect(calls.last.data['method'], 'list');
    await cubit.change(first);
    expect(writes().length, 1);
    discovery[control].remove('requestFormat');
    await cubit.change(cubit.state.list!.items.first);
    expect(writes().last.data['id'], 'AudioStation');
    expect(writes().last.data['method'], 'start');
    expect(cubit.state.notice, '套件已启动');
  });

  test('确认后设备状态或版本改变，中止旧指令', () async {
    await cubit.load();
    items.first['version'] = '7.2';
    await cubit.change(cubit.state.list!.items.first);
    expect(cubit.state.notice, contains('变化'));
    items.first['additional']['status'] = 'stopped';
    await cubit.change(cubit.state.list!.items.first);
    expect(writes(), isEmpty);
    expect(cubit.state.list!.items.first.action, 'start');
  });

  test('控制返回成功但状态未变化，有限轮询后只提供读取', () async {
    apply = false;
    await cubit.load();
    await cubit.change(cubit.state.list!.items.first);
    expect(cubit.state.error, contains('尚未确认'));
    expect(calls.where((r) => r.data?['method'] == 'list').length, 6);
    await cubit.change(cubit.state.list!.items.first);
    await cubit.load();
    expect(writes().length, 1);
  });

  test('提交后断线不重放，刷新不下发控制，权限拒绝不清会话', () async {
    disconnect = true;
    await cubit.load();
    await cubit.change(cubit.state.list!.items.first);
    expect(cubit.state.error, contains('尚未确认'));
    expect(cubit.state.error, isNot(contains('sensitive')));
    disconnect = false;
    await cubit.load();
    expect(writes().length, 1);
    controlError = 105;
    await cubit.change(cubit.state.list!.items.first);
    expect(cubit.state.error, contains('权限'));
    expect(expired, 0);
    expect(writes().length, 2);
  });

  test('退出会话时打断预检，不再提交', () async {
    await cubit.load();
    final pending = cubit.change(cubit.state.list!.items.first);
    await cubit.close();
    await pending;
    expect(writes(), isEmpty);
  });

  test('提交启停后通知联动失效回调，仅提交前失败不通知', () async {
    final notified = <String>[];
    final linked = PackageCubit(
        SynologyApi(dio).packages('https://nas.invalid:5001', 'sensitive'),
        () {},
        interval: Duration.zero,
        onChanged: notified.add);
    addTearDown(linked.close);
    await linked.load();
    items.first['version'] = '7.2';
    await linked.change(linked.state.list!.items.first);
    expect(notified, isEmpty);
    await linked.load();
    await linked.change(linked.state.list!.items.first);
    expect(notified, ['AudioStation']);
  });
}
