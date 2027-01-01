import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:my_synology_app/core/packages/package_catalog.dart';
import 'package:my_synology_app/core/packages/package_cubit.dart';
import 'package:my_synology_app/core/packages/package_repository.dart';
import 'package:my_synology_app/features/packages/pages/packages_page.dart';
import 'package:my_synology_app/shared/widgets/glass.dart';

class _InstallHarness {
  _InstallHarness() {
    dio = Dio()
      ..interceptors.add(InterceptorsWrapper(onRequest: (r, h) {
        Object data;
        if (r.method == 'GET') {
          data = {
            'success': true,
            'data': {
              'SYNO.Core.Package': {'path': 'entry.cgi', 'maxVersion': 2},
              'SYNO.Core.Package.Server': {
                'path': 'entry.cgi',
                'maxVersion': 2
              },
              'SYNO.Core.Package.Installation': {
                'path': 'entry.cgi',
                'maxVersion': 1,
                'requestFormat': 'JSON',
              },
            }
          };
        } else if (r.data['api'] == 'SYNO.Core.Package.Installation') {
          final method = r.data['method'];
          if (method == 'install') {
            calls.add('install:${r.data['name']}:${r.data['volume_path']}');
            data = {
              'success': true,
              'data': {'taskid': 't1'}
            };
          } else if (method == 'upgrade') {
            calls.add('upgrade:${r.data['name']}');
            data = {
              'success': true,
              'data': {'taskid': 't2'}
            };
          } else {
            final tid = r.data['task_id'];
            if (tid == '"t1"') installedDemo = true;
            if (tid == '"t2"') upgradedCm = true;
            data = {
              'success': true,
              'data': {'finished': true, 'success': true}
            };
          }
        } else {
          data = {
            'success': false,
            'error': {'code': 102}
          };
        }
        h.resolve(Response(requestOptions: r, data: data));
      }));
    repo = _InstallRepo(dio, this);
  }

  late final Dio dio;
  late final _InstallRepo repo;
  bool installedDemo = false;
  bool upgradedCm = false;
  final calls = <String>[];
}

class _InstallRepo extends PackageRepository {
  _InstallRepo(Dio dio, this.harness)
      : super(dio, 'https://nas.invalid', 'unused');
  final _InstallHarness harness;

  @override
  Future<PackageList> list(
          {bool discover = false, Map<String, String>? catalog}) async =>
      PackageList([
        NasPackage.parse({
          'id': 'ContainerManager',
          'name': 'Container Manager',
          'version': harness.upgradedCm ? '24.0-2' : '24.0-1',
          'source_id': 'synology',
          'additional': {
            'status': 'running',
            'startable': true,
            'has_update': !harness.upgradedCm,
            'update_version': '24.0-2',
            'installed_info': {'install_path': '/volume1/@appstore/cm'},
          }
        })!,
        if (harness.installedDemo)
          NasPackage.parse({
            'id': 'DemoPkg',
            'name': 'Demo Pkg',
            'version': '1.0-1',
            'source_id': 'synology',
            'additional': {'status': 'running'}
          })!,
      ], true);

  @override
  Future<CatalogSnapshot?> readCatalog() async => CatalogSnapshot(
        complete: true,
        entries: const [
          CatalogEntry(
            id: 'DemoPkg',
            name: 'Demo Pkg',
            version: '1.0-1',
            source: CatalogSource.official,
            sourceId: 'synology',
          ),
        ],
      );
}

void main() {
  Future<(_InstallHarness, PackageCubit)> mount(WidgetTester tester,
      {Set<PackageInstallAction>? enabled}) async {
    final harness = _InstallHarness();
    final cubit = PackageCubit(
      harness.repo,
      () {},
      interval: Duration.zero,
      enabledInstalls: enabled,
    );
    addTearDown(() async {
      await cubit.close();
      harness.dio.close(force: true);
    });
    await cubit.load();
    await cubit.loadCatalog();
    await tester.pumpWidget(MaterialApp(
      home: BlocProvider.value(
        value: cubit,
        child: const PackagesPage(),
      ),
    ));
    await tester.pumpAndSettle();
    return (harness, cubit);
  }

  testWidgets('默认构建隐藏安装和更新按钮，保留 DSM 指引', (tester) async {
    final (harness, _) = await mount(tester);
    await tester.tap(find.text('Container Manager'));
    await tester.pumpAndSettle();
    expect(find.text('更新套件'), findsNothing);
    expect(find.text('请在 DSM 套件中心查看并安装更新。'), findsOneWidget);
    await tester.tap(find.byType(CloseButton));
    await tester.pumpAndSettle();
    await tester.tap(find.text('全部套件'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Demo Pkg'));
    await tester.pumpAndSettle();
    expect(find.text('安装套件'), findsNothing);
    expect(harness.calls, isEmpty);
  });

  testWidgets('启用安装和更新后使用 GlassAlert 选择卷与确认容器风险', (tester) async {
    final (harness, _) = await mount(
      tester,
      enabled: PackageInstallAction.values.toSet(),
    );
    // Upgrade ContainerManager
    await tester.tap(find.text('Container Manager'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('更新套件'));
    await tester.pumpAndSettle();
    expect(find.byType(GlassAlert), findsOneWidget);
    expect(find.textContaining('所有容器服务'), findsOneWidget);
    await tester.tap(find.widgetWithText(FilledButton, '更新'));
    await tester.pumpAndSettle();
    expect(harness.calls, ['upgrade:"ContainerManager"']);
    expect(
        find.descendant(
            of: find.byType(GlassAlert), matching: find.text('套件已更新')),
        findsOneWidget);
    await tester.tap(find.text('关闭'));
    await tester.pumpAndSettle();

    // Install DemoPkg
    await tester.tap(find.text('全部套件'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Demo Pkg'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('安装套件'));
    await tester.pumpAndSettle();
    expect(find.byType(GlassAlert), findsOneWidget);
    final volume = find.descendant(
        of: find.byType(GlassAlert), matching: find.byType(TextField));
    await tester.enterText(volume, '/volume9');
    await tester.pump();
    expect(
        tester
            .widget<FilledButton>(find.widgetWithText(FilledButton, '安装'))
            .onPressed,
        isNull);
    await tester.enterText(volume, '/volume1');
    await tester.pump();
    await tester.tap(find.widgetWithText(FilledButton, '安装'));
    await tester.pumpAndSettle();
    expect(harness.calls,
        ['upgrade:"ContainerManager"', 'install:"DemoPkg":"/volume1"']);
    expect(
        find.descendant(
            of: find.byType(GlassAlert), matching: find.text('套件已安装')),
        findsOneWidget);
  });
}
