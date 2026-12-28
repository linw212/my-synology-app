import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:my_synology_app/core/packages/package_cubit.dart';
import 'package:my_synology_app/core/packages/package_repository.dart';
import 'package:my_synology_app/features/packages/pages/packages_page.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Repository extends PackageRepository {
  _Repository() : super(Dio(), '', '');
  bool running = true;
  int checks = 0;

  @override
  Future<Map<String, String>?> catalog() async {
    checks++;
    return {'Zeta': '2.1'};
  }

  final actions = <String>[];

  @override
  Future<PackageList> list(
          {bool discover = false, Map<String, String>? catalog}) async =>
      PackageList([
        NasPackage.parse({'id': 'Alpha', 'status': 'starting'})!,
        NasPackage.parse({'id': 'Beta', 'status': 'other'})!,
        NasPackage.parse({
          'id': 'Zeta',
          'startable': true,
          'status': running ? 'running' : 'stopped',
          'version': '1.0',
          'install_path': '/volume1',
          'update_version': '2.1',
          'install_dep_packages': ['Core']
        })!,
      ], true);

  @override
  Future<void> control(NasPackage target) async {
    actions.add(target.action!);
    running = target.action == 'start';
  }
}

Future<_Repository> _open(WidgetTester tester) async {
  SharedPreferences.setMockInitialValues({});
  tester.view.physicalSize = const Size(360, 800);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  final repository = _Repository();
  final cubit = PackageCubit(repository, () {}, interval: Duration.zero);
  addTearDown(cubit.close);
  await cubit.load();
  await tester.pumpWidget(MaterialApp(
      home: BlocProvider.value(value: cubit, child: const PackagesPage())));
  await tester.pumpAndSettle();
  return repository;
}

void main() {
  testWidgets('常用套件置顶并可筛选', (tester) async {
    await _open(tester);
    await tester.tap(find.byTooltip('加入常用').last);
    await tester.pumpAndSettle();
    expect(tester.getTopLeft(find.text('Zeta')).dy,
        lessThan(tester.getTopLeft(find.text('Alpha')).dy));
    await tester.tap(find.widgetWithText(ChoiceChip, '常用'));
    await tester.pumpAndSettle();
    expect(find.text('Alpha'), findsNothing);
    expect(find.text('Zeta'), findsOneWidget);
  });

  testWidgets('状态筛选仅显示对应套件并阻止不明确状态下的操作', (tester) async {
    await _open(tester);
    for (final (label, id) in [('状态变更中', 'Alpha'), ('状态未知', 'Beta')]) {
      final chip = find.widgetWithText(ChoiceChip, label);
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
    await tester.tap(find.byTooltip('排序'));
    await tester.pumpAndSettle();
    await tester.tapAt(tester.getCenter(find.text('更新优先')));
    await tester.pumpAndSettle();
    expect(tester.getTopLeft(find.text('Zeta')).dy,
        lessThan(tester.getTopLeft(find.text('Alpha')).dy));
    await tester.enterText(find.byType(TextField), 'nothing');
    await tester.pumpAndSettle();
    await tester.tap(find.text('清除筛选'));
    await tester.pumpAndSettle();
    expect(find.text('Alpha'), findsOneWidget);
  });

  testWidgets('手动检查更新仅读取目录及清单', (tester) async {
    final repository = await _open(tester);
    expect(repository.checks, 0);
    await tester.tap(find.byTooltip('检查更新'));
    await tester.pumpAndSettle();
    expect(repository.checks, 1);
    expect(repository.actions, isEmpty);
    expect(find.text('已核对套件目录，更新请以 DSM 为准'), findsOneWidget);
  });

  testWidgets('更新筛选和详情展示 NAS 元数据', (tester) async {
    await _open(tester);
    await tester.tap(find.widgetWithText(ChoiceChip, '可更新'));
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
    await tap(find.byTooltip('操作记录'));
    expect(find.text('Zeta'), findsNWidgets(2));
  });
}
