import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:my_synology_app/core/packages/package_cubit.dart';
import 'package:my_synology_app/core/packages/package_catalog.dart';
import 'package:my_synology_app/core/packages/package_repository.dart';
import 'package:my_synology_app/features/packages/pages/packages_page.dart';
import 'package:my_synology_app/features/management_navigation.dart';
import 'package:my_synology_app/app/l10n.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Repository extends PackageRepository {
  _Repository() : super(Dio(), '', '');
  int communityReads = 0;
  bool emptyCommunity = false;
  @override
  PackageRepository communityRepository() => this;
  @override
  Future<CatalogSnapshot?> readCommunity() async {
    communityReads++;
    if (emptyCommunity) return CatalogSnapshot(entries: const []);
    if (communityReads == 1) throw const FormatException();
    return CatalogSnapshot.parse({
      'packages': [
        {
          'id': 'Zeta',
          'source': 'others',
          'dname': 'Community Zeta',
          'desc': 'Community details',
          'maintainer': 'Alice'
        },
        {
          'id': 'Zeta',
          'source': 'others',
          'dname': 'Second Zeta',
          'desc': 'Wrong details'
        }
      ]
    });
  }

  bool running = true;
  int checks = 0;
  bool unsupported = false;
  bool music = false;
  bool readOnly = false;

  @override
  Future<CatalogSnapshot?> readCatalog() async {
    checks++;
    if (unsupported) return null;
    return CatalogSnapshot(entries: [
      const CatalogEntry(
          id: 'Zeta',
          name: 'Zeta',
          version: '2.1',
          releaseNotes: 'Release notes'),
      for (var i = 0; i < 30; i++)
        CatalogEntry(
            id: 'Example$i',
            name: 'Example $i',
            publisher: i == 27 ? 'Unique publisher' : 'Sample'),
    ]);
  }

  final actions = <String>[];

  @override
  Future<PackageList> list(
          {bool discover = false, Map<String, String>? catalog}) async =>
      PackageList([
        if (music)
          NasPackage.parse({'id': 'AudioStation', 'status': 'running'})!,
        NasPackage.parse({'id': 'Alpha', 'status': 'starting'})!,
        NasPackage.parse({'id': 'Beta', 'status': 'other'})!,
        NasPackage.parse({
          'id': 'Zeta',
          if (readOnly) 'name': 'Long package name ' * 18,
          'startable': true,
          'status': running ? 'running' : 'stopped',
          'version': '1.0',
          'install_path': '/volume1',
          'update_version': '2.1',
          'has_update': true,
          'install_dep_packages': ['Core']
        })!,
      ], !readOnly);

  @override
  Future<void> control(NasPackage target) async {
    actions.add(target.action!);
    running = target.action == 'start';
  }
}

Future<_Repository> _open(WidgetTester tester,
    {bool dark = false, double width = 360, String? focusId}) async {
  SharedPreferences.setMockInitialValues({});
  tester.view.physicalSize = Size(width, 800);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  final repository = _Repository()..readOnly = dark;
  final cubit = PackageCubit(repository, () {}, interval: Duration.zero);
  addTearDown(cubit.close);
  await cubit.load();
  await tester.pumpWidget(MaterialApp(
      theme: dark ? ThemeData.dark() : ThemeData.light(),
      home: BlocProvider.value(
          value: cubit, child: PackagesPage(focusId: focusId))));
  await tester.pumpAndSettle();
  return repository;
}

void main() {
  Future<void> tapItem(WidgetTester tester, Finder f) async {
    await tester.ensureVisible(f);
    await tester.pumpAndSettle();
    await tester.tap(f);
    await tester.pumpAndSettle();
  }

  testWidgets('社区目录独立重试、搜索、同 ID 详情与返回', (t) async {
    final repo = await _open(t, dark: true, width: 320);
    await tapItem(t, find.text('全部套件'));
    expect(repo.communityReads, 0);
    await tapItem(t, find.byTooltip('社区套件'));
    await tapItem(t, find.text('重试'));
    expect(find.text('Second Zeta'), findsOneWidget);
    await t.enterText(find.byType(TextField), 'Alice');
    await t.pumpAndSettle();
    expect(find.text('Second Zeta'), findsNothing);
    await tapItem(t, find.text('Community Zeta'));
    expect(find.text('Community details'), findsOneWidget);
    expect(find.text('安装'), findsNothing);
    await t.pageBack();
    await t.pumpAndSettle();
    expect(repo.checks, 1);
    expect(repo.communityReads, 2);
    expect(repo.actions, isEmpty);
  });

  testWidgets('英文深色窄屏支持社区搜索清除与空态展示', (t) async {
    SharedPreferences.setMockInitialValues({});
    t.view.physicalSize = const Size(320, 800);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.resetPhysicalSize);
    addTearDown(t.view.resetDevicePixelRatio);
    final repo = _Repository()..communityReads = 1;
    final cubit = PackageCubit(repo, () {}, interval: Duration.zero);
    addTearDown(cubit.close);
    await cubit.load();
    await t.pumpWidget(MaterialApp(
        theme: ThemeData.dark(),
        localizationsDelegates: const [NasLanguage()],
        locale: const Locale('en'),
        home: BlocProvider.value(value: cubit, child: const PackagesPage())));
    await t.pumpAndSettle();
    await tapItem(t, find.text('All packages'));
    await tapItem(t, find.byTooltip('Community packages'));
    expect(find.text('Community Zeta'), findsOneWidget);
    await t.enterText(find.byType(TextField), 'no-match');
    await t.pumpAndSettle();
    expect(find.text('No matching packages'), findsOneWidget);
    await tapItem(t, find.text('Clear filters'));
    expect(find.text('Community Zeta'), findsOneWidget);
    repo.emptyCommunity = true;
    await tapItem(t, find.byTooltip('Refresh'));
    expect(
        find.text(
            'No community packages available. Check package sources in DSM.'),
        findsOneWidget);
    expect(t.takeException(), isNull);
  });

  testWidgets('首次进入只读已安装，分类搜索清除后保留目录位置和全量角标', (tester) async {
    final repo = await _open(tester);
    expect(repo.checks, 0);
    expect(find.text('1'), findsOneWidget);
    await tapItem(tester, find.text('全部套件'));
    expect(repo.checks, 1);
    expect(find.byKey(const Key('package-banner')), findsNothing);
    expect(find.text('最新发布'), findsNothing);
    expect(find.textContaining('群晖官方'), findsNothing);
    await tapItem(tester, find.text('其他'));
    await tester.drag(find.text('Example 1'), const Offset(0, -320));
    await tester.pumpAndSettle();
    final before = tester.getTopLeft(find.text('Example 6')).dy;
    await tapItem(tester, find.byTooltip('搜索'));
    await tester.enterText(find.byType(TextField), 'Unique publisher');
    await tester.pumpAndSettle();
    expect(find.text('Example 27'), findsOneWidget);
    await tapItem(tester, find.byTooltip('清空'));
    expect(tester.getTopLeft(find.text('Example 6')).dy, closeTo(before, 1));
    await tapItem(tester, find.text('已安装'));
    await tapItem(tester, find.text('更新说明'));
    expect(find.text('请在 DSM 套件中心查看并安装更新。'), findsOneWidget);
    await tapItem(tester, find.text('全部套件'));
    expect(repo.checks, 1);
    expect(repo.actions, isEmpty);
  });

  testWidgets('目录失败保留已安装并支持独立重试', (tester) async {
    final repo = await _open(tester);
    repo.unsupported = true;
    await tapItem(tester, find.text('全部套件'));
    expect(find.text('当前 DSM 未提供兼容的套件目录'), findsOneWidget);
    await tapItem(tester, find.text('已安装'));
    expect(find.text('Zeta'), findsOneWidget);
    repo.unsupported = false;
    await tapItem(tester, find.text('全部套件'));
    await tapItem(tester, find.text('重试'));
    expect(find.text('Example 1'), findsOneWidget);
    expect(repo.checks, 2);
    expect(repo.actions, isEmpty);
  });

  for (final width in [320.0, 720.0]) {
    testWidgets('深色长名称只读，按 ID 打开详情 $width', (tester) async {
      final repo =
          await _open(tester, dark: true, width: width, focusId: 'Zeta');
      expect(find.text('/volume1'), findsOneWidget);
      expect(find.text('停止套件'), findsNothing);
      expect(find.byTooltip('快捷操作'), findsNothing);
      expect(repo.checks, 0);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('英文目录展示真实常用入口，搜索后收起', (tester) async {
    final repo = _Repository()..music = true;
    final cubit = PackageCubit(repo, () {});
    addTearDown(cubit.close);
    await cubit.load();
    cubit.toggleStar('AudioStation');
    int opens = 0;
    final links = ManagementLinks(
        docker: () => throw StateError('unexpected'),
        packages: () => cubit,
        music: () => opens++,
        selectTab: (_) => fail('unexpected'));
    await tester.pumpWidget(MaterialApp(
        localizationsDelegates: const [NasLanguage()],
        home: RepositoryProvider.value(
            value: links,
            child: BlocProvider.value(
                value: cubit, child: const PackagesPage()))));
    await tester.pumpAndSettle();
    await tapItem(tester, find.text('All packages'));
    expect(find.byKey(const Key('package-banner')), findsOneWidget);
    await tapItem(tester, find.text('AudioStation'));
    expect(opens, 1);
    await tapItem(tester, find.byTooltip('Search'));
    await tester.enterText(find.byType(TextField), 'sample');
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('package-banner')), findsNothing);
  });

  testWidgets('常用套件置顶并可筛选', (tester) async {
    await _open(tester);
    await tester.tap(find.byTooltip('加入常用').last);
    await tester.pumpAndSettle();
    expect(tester.getTopLeft(find.text('Beta')).dy,
        lessThan(tester.getTopLeft(find.text('Alpha')).dy));
    await tester.tap(find.text('常用'));
    await tester.pumpAndSettle();
    expect(find.text('Alpha'), findsNothing);
    expect(find.text('Beta'), findsOneWidget);
    expect(find.text('1'), findsOneWidget);
  });

  testWidgets('状态筛选仅显示对应套件并阻止不明确状态下的操作', (tester) async {
    await _open(tester);
    for (final (label, id) in [('状态变更中', 'Alpha'), ('状态未知', 'Beta')]) {
      final chip = find.text(label).first;
      await tester.ensureVisible(chip);
      await tester.tap(chip);
      await tester.pumpAndSettle();
      expect(find.text(id), findsOneWidget);
      expect(find.byTooltip('加入常用'), findsOneWidget);
      expect(find.byTooltip('快捷操作'), findsNothing);
    }
  });

  testWidgets('排序后可搜索并清除筛选', (tester) async {
    await _open(tester);
    await tester.tap(find.byTooltip('更多'));
    await tester.pumpAndSettle();
    await tester.tapAt(tester.getCenter(find.text('更新优先')));
    await tester.pumpAndSettle();
    expect(tester.getTopLeft(find.text('Zeta')).dy,
        lessThan(tester.getTopLeft(find.text('Alpha')).dy));
    await tapItem(tester, find.byTooltip('搜索'));
    await tester.enterText(find.byType(TextField), 'nothing');
    await tester.pumpAndSettle();
    await tester.tap(find.text('清除筛选'));
    await tester.pumpAndSettle();
    expect(find.text('Alpha'), findsOneWidget);
  });

  testWidgets('手动检查更新仅读取目录及清单', (tester) async {
    final repository = await _open(tester);
    expect(repository.checks, 0);
    await tapItem(tester, find.byTooltip('更多'));
    await tester.tap(find.text('检查更新'));
    await tester.pumpAndSettle();
    expect(repository.checks, 1);
    expect(repository.actions, isEmpty);
    expect(find.text('已核对套件目录，更新请以 DSM 为准'), findsOneWidget);
  });

  testWidgets('更新筛选和详情展示 NAS 元数据', (tester) async {
    await _open(tester);
    await tester.tap(find.text('可更新').first);
    await tester.pumpAndSettle();
    expect(find.text('Alpha'), findsNothing);
    await tester.tap(find.text('Zeta'));
    await tester.pumpAndSettle();
    for (final field in ['/volume1', 'Core', '2.1']) {
      expect(find.textContaining(field), findsWidgets);
    }
  });

  testWidgets('快捷重启可取消，确认后记录结果', (tester) async {
    final repository = await _open(tester);
    Future<void> tap(Finder finder) async {
      await tester.tap(finder);
      await tester.pumpAndSettle();
    }

    for (final confirm in [false, true]) {
      await tap(find.byTooltip('快捷操作'));
      await tap(find.text('重启套件'));
      expect(find.textContaining('中断'), findsOneWidget);
      expect(repository.actions, isEmpty);
      await tap(find.text(confirm ? '重启' : '取消'));
    }
    expect(repository.actions, ['stop', 'start']);
    await tap(find.byTooltip('更多'));
    await tap(find.text('操作记录'));
    expect(find.text('Zeta'), findsNWidgets(2));
  });
}
