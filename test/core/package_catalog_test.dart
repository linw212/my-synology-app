import 'dart:async';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:my_synology_app/core/packages/package_catalog.dart';
import 'package:my_synology_app/core/packages/package_cubit.dart';
import 'package:my_synology_app/core/packages/package_repository.dart';

class _CountedEntry extends CatalogEntry {
  _CountedEntry(String id) : super(id: id, name: id);
  int reads = 0;
  @override
  String get id {
    reads++;
    return super.id;
  }
}

class _CountedPackage extends Fake implements NasPackage {
  _CountedPackage(this._id);
  final String _id;
  int reads = 0;
  @override
  String get id {
    reads++;
    return _id;
  }
}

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
  test('目录按 ID 查询只读取一次清单，三个同 ID 条目仍有歧义', () {
    final entries = List.generate(100, (i) => _CountedEntry('p$i'));
    final catalog = CatalogSnapshot(entries: [
      ...entries,
      const CatalogEntry(id: 'p0', name: 'a', version: '1'),
      const CatalogEntry(id: 'p0', name: 'b', version: '2'),
    ]);
    for (var i = 0; i < entries.length; i++) {
      expect(catalog.find('p$i'), same(i == 0 ? null : entries[i]));
    }
    expect(catalog.find('missing'), isNull);
    expect(entries.fold<int>(0, (n, e) => n + e.reads), entries.length);
    expect(catalog.versions, isEmpty);
  });
  test('已安装清单按 ID 查询只读取一次清单，重复 ID 仍返回首项', () {
    final items = List.generate(100, (i) => _CountedPackage('p$i'));
    final list = PackageList([...items, _CountedPackage('p0')], true);
    for (var i = 0; i < items.length; i++) {
      expect(list.find('p$i'), same(items[i]));
    }
    expect(list.find('missing'), isNull);
    expect(items.fold<int>(0, (n, e) => n + e.reads), items.length);
  });
  test('快照冻结输入，最新发布复用只读排序且不改变目录顺序', () {
    final entries = [
      CatalogEntry(id: 'a', name: 'a', releasedAt: DateTime(2025)),
      CatalogEntry(
          id: 'b', name: 'b', version: '2', releasedAt: DateTime(2026)),
    ];
    final installed = [
      NasPackage.parse({'id': 'a'})!
    ];
    final catalog = CatalogSnapshot(entries: entries);
    final list = PackageList(installed, true);
    entries.clear();
    installed.clear();
    expect(catalog.latest.map((entry) => entry.id), ['b', 'a']);
    expect(catalog.latest, same(catalog.latest));
    expect(catalog.latest.clear, throwsUnsupportedError);
    expect(catalog.entries.map((entry) => entry.id), ['a', 'b']);
    expect(catalog.versions, {'b': '2'});
    expect(catalog.entries.clear, throwsUnsupportedError);
    expect(list.find('a'), same(list.items.single));
    expect(list.items.clear, throwsUnsupportedError);
  });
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

  test('解析真实 DSM 7.4 目录字段：dname、desc、changelog、多分类、source、依赖与缩略图链接', () {
    final catalog = CatalogSnapshot.parse({
      'categories': [
        {'id': 'backup', 'dname': '备份'},
        {'id': 'business', 'dname': '商业'},
        {'id': 'utilities', 'dname': '实用工具'},
      ],
      'packages': [
        {
          'id': 'DemoOfficial',
          'dname': '官方示例',
          'version': '3.2.4-25568',
          'source': 'syno',
          'category': ['backup', 'business'],
          'desc': '<p>描述&nbsp;&amp;&nbsp;说明</p>',
          'changelog': '<ol><li>第一项</li><li>第二项</li></ol>',
          'deppkgs': {
            'SMBService': '',
            'SynoFinder': {'>=': '1.5.1-0504'},
          },
          'thumbnail': [
            'https://packages.example.invalid/DemoOfficial/thumb_72.png',
            'https://packages.example.invalid/DemoOfficial/thumb_256.png',
          ],
          'thumbnail_retina': [
            'https://packages.example.invalid/DemoOfficial/thumb_256.png',
          ],
        },
        {
          'id': 'DemoCommunity',
          'dname': '社区示例',
          'version': '4.4.8-53',
          'source': 'others',
          'category': ['utilities'],
          'deppkgs': 'synocli-videodriver>=1.5-10:synocli-videodriver-tools',
          'thumbnail': [
            'https://community.example.invalid/DemoCommunity/icon_72.png',
            'https://community.example.invalid/DemoCommunity/icon_256.png',
          ],
        },
      ],
    });

    final official = catalog.find('DemoOfficial')!;
    expect(official.name, '官方示例');
    expect(official.source, CatalogSource.official);
    expect(official.category, '备份');
    expect(official.categories, ['备份', '商业']);
    expect(official.description, '描述 & 说明');
    expect(official.releaseNotes, '第一项\n第二项');
    expect(official.dependencies, ['SMBService', 'SynoFinder']);
    expect(official.thumbLink,
        'https://packages.example.invalid/DemoOfficial/thumb_256.png');

    final community = catalog.find('DemoCommunity')!;
    expect(community.source, CatalogSource.community);
    expect(community.category, '实用工具');
    expect(community.dependencies,
        ['synocli-videodriver', 'synocli-videodriver-tools']);
    expect(community.thumbLink,
        'https://community.example.invalid/DemoCommunity/icon_256.png');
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
    pending.complete(CatalogSnapshot(entries: const []));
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
    final state = PackageState(
        catalog: CatalogSnapshot(entries: const [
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
