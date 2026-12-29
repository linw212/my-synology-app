import 'dart:async';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:my_synology_app/core/packages/package_catalog.dart';
import 'package:my_synology_app/core/packages/package_cubit.dart';
import 'package:my_synology_app/core/packages/package_repository.dart';

class _Repo extends PackageRepository {
  _Repo() : super(Dio(), 'https://nas.invalid', '');
  final calls = <String>[];
  Future<CatalogSnapshot?> Function() read = () async => CatalogSnapshot.parse({
        'packages': [
          {'id': 'demo', 'version': '2.1-10'}
        ]
      });
  bool upgrade = false;
  @override
  Future<CatalogSnapshot?> readCatalog() {
    calls.add('catalog');
    return read();
  }

  @override
  Future<PackageList> list(
      {bool discover = false, Map<String, String>? catalog}) async {
    calls.add('list');
    return PackageList([
      NasPackage.parse({
        'id': 'demo',
        'version': '2.1-9',
        'status': 'running',
        'startable': true,
        'available_operation': {'upgrade': upgrade}
      }, candidate: catalog?['demo'])!
    ], true);
  }
}

void main() {
  test('多源同 ID 保留，排除测试版、错误日期和未经证实的发布者来源', () {
    final catalog = CatalogSnapshot.parse({
      'packages': [
        {
          'id': 'demo',
          'source_id': 'a',
          'version': '2.1-10',
          'maintainer': 'Synology',
          'updated_at': '2024-02-03'
        },
        {
          'id': 'demo',
          'source_id': 'b',
          'version': '2.1-11',
          'release_date': '2024-02-31'
        },
        {'id': 'beta', 'beta': true},
        {'id': 'test', 'version': '3.0-beta'},
      ],
      'beta_packages': [
        {'id': 'other'}
      ]
    });
    expect(catalog.entries, hasLength(2));
    expect(catalog.find('demo'), isNull);
    expect(catalog.versions, isEmpty);
    expect(catalog.entries.first.source, CatalogSource.unknown);
    expect(catalog.latest, isEmpty);
    expect(catalog.complete, isFalse);
  });
  test('读取分类与纯文本说明，同来源去重，按有效发布日期降序', () {
    final row = {
      'id': 'one',
      'source_id': 'a',
      'category': 'media',
      'release_notes': '<b>说明</b>',
      'release_date': '2026-01-03'
    };
    final catalog = CatalogSnapshot.parse({
      'categories': [
        {'id': 'media', 'name': '媒体'}
      ],
      'packages': [
        row,
        row,
        {'id': 'two', 'release_date': '2026-03-01'}
      ]
    });
    expect(catalog.latest.map((e) => e.id), ['two', 'one']);
    expect(catalog.find('one')!.category, '媒体');
    expect(catalog.find('one')!.releaseNotes, '说明');
    expect(
        () => CatalogSnapshot.parse({
              'packages': [null]
            }),
        throwsFormatException);
  });
  test('缺构建号不猜测版本，同版本与旧版本可比较', () {
    expect(comparePackageVersion('2.1', '2.1-9'), isNull);
    expect(comparePackageVersion('2.1', '2.1.0'), isFalse);
    expect(comparePackageVersion('2.0-888', '2.1-9'), isFalse);
    expect(comparePackageVersion('beta', '2.1-9'), isNull);
  });
  late PackageCubit cubit;
  late _Repo repo;
  late int expired;
  setUp(() {
    repo = _Repo();
    expired = 0;
    cubit = PackageCubit(repo, () => expired++);
    addTearDown(() async {
      if (!cubit.isClosed) await cubit.close();
    });
  });
  test('按需读取，目录较新仅提示，DSM 确认后才计数', () async {
    await cubit.load();
    expect(repo.calls, ['list']);
    final item = cubit.state.list!.items.single;
    await cubit.loadCatalog();
    expect(cubit.state.evidence(item), UpdateEvidence.newer);
    expect(cubit.state.versionFor(item), '2.1-10');
    expect(cubit.state.updateCount, 0);
    cubit.toggleStar(item.id);
    expect(cubit.state.catalogUpdatedAt, isNotNull);
    repo.upgrade = true;
    await cubit.checkUpdates();
    expect(repo.calls, ['list', 'catalog', 'catalog', 'list']);
    expect(cubit.state.updateCount, 1);
    expect(cubit.state.listUpdatedAt, isNotNull);
  });
  test('超时后清除过期提示，独立重读清单并保持控制可用', () async {
    await cubit.load();
    await cubit.checkUpdates();
    repo.read = () async => throw TimeoutException('timeout');
    await cubit.checkUpdates();
    expect(repo.calls, ['list', 'catalog', 'list', 'catalog', 'list']);
    final item = cubit.state.list!.items.single;
    expect(cubit.state.catalogError, contains('超时'));
    expect(cubit.state.catalog, isNull);
    expect(cubit.state.error, isNull);
    expect(cubit.state.evidence(item), UpdateEvidence.unknown);
    expect(cubit.state.canChange(item), isTrue);
  });
  test('切换账号关闭后丢弃迟到的目录，不再读清单', () async {
    await cubit.load();
    final pending = Completer<CatalogSnapshot?>();
    repo.read = () => pending.future;
    final check = cubit.checkUpdates();
    await cubit.close();
    pending.complete(const CatalogSnapshot(entries: []));
    await check;
    expect(repo.calls, ['list', 'catalog']);
    expect(cubit.state.catalog, isNull);
  });

  test('单独刷新目录被拒绝，撤销旧版本推断并保留清单权限', () async {
    await cubit.load();
    await cubit.checkUpdates();
    expect(cubit.state.list!.items.single.hasUpdate, isTrue);
    repo.read = () async => throw Exception('code: 105');
    await cubit.loadCatalog();
    expect(cubit.state.catalogError, contains('权限'));
    expect(expired, 0);
    final item = cubit.state.list!.items.single;
    expect(cubit.state.canChange(item), isTrue);
    expect(item.hasUpdate, isFalse);
  });
  test('目录会话失效停止后续请求并通知一次', () async {
    await cubit.load();
    repo.read = () async => throw Exception('code: 119');
    await cubit.checkUpdates();
    expect(expired, 1);
    expect(repo.calls, ['list', 'catalog']);
    expect(cubit.state.canChange(cubit.state.list!.items.single), isFalse);
  });
  test('显式不同来源不比较版本', () {
    final item =
        NasPackage.parse({'id': 'demo', 'source_id': 'a', 'version': '1'})!;
    const state = PackageState(
        catalog: CatalogSnapshot(entries: [
      CatalogEntry(id: 'demo', name: 'demo', version: '3', sourceId: 'b')
    ]));
    expect(state.evidence(item), UpdateEvidence.unknown);
  });
  test('同来源同 ID 版本冲突时不依赖返回顺序推断更新', () {
    final item =
        NasPackage.parse({'id': 'demo', 'source_id': 'a', 'version': '2'})!;
    for (final versions in [
      ['1', '3'],
      ['3', '1']
    ]) {
      final snapshot = CatalogSnapshot.parse({
        'packages': [
          for (final version in versions)
            {'id': 'demo', 'source_id': 'a', 'version': version}
        ]
      });
      expect(PackageState(catalog: snapshot).evidence(item),
          UpdateEvidence.unknown);
      expect(snapshot.versions, isEmpty);
    }
  });
}
