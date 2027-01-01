import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:my_synology_app/app/l10n.dart';
import 'package:my_synology_app/core/docker/docker_cubit.dart';
import 'package:my_synology_app/core/docker/docker_repository.dart';
import 'package:my_synology_app/features/docker/pages/docker_page.dart';

import 'core/docker_fixture.dart';

const _utilsApi = 'SYNO.Docker.Utils';

void main() {
  late DockerFixture fixture;
  late DockerCubit cubit;
  int expired = 0;

  Iterable<RequestOptions> gpuCalls() => fixture.calls.where((r) =>
      r.data?['api'] == _utilsApi && r.data?['method'] == 'get_gpu_info');

  setUp(() {
    expired = 0;
    fixture = DockerFixture();
    fixture.caps[_utilsApi] = fixture.caps[containerApi]!;
    fixture.data[_utilsApi] = {
      'is_model_support_gpu': true,
      'is_gpu_detected': false,
      'driver_version': '535.104',
      'cuda_version': '12.2\nsecret',
    };
    cubit = DockerCubit(fixture.repository(), () => expired++);
  });

  tearDown(() => cubit.close());

  test('GPU 信息保留可空布尔值，过滤非法版本，拒绝非 entry.cgi 并支持取消', () async {
    final session = cubit.repository.openGpuInfo();
    addTearDown(session.close);
    final info = await session.load();
    final req = gpuCalls().single;
    expect(req.path, endsWith('/webapi/entry.cgi'));
    expect(req.followRedirects, isFalse);
    expect(info.modelSupported, isTrue);
    expect(info.detected, isFalse);
    expect(info.compatible, isNull);
    expect(info.driverVersion, '535.104');
    expect(info.cudaVersion, isEmpty);

    fixture.caps[_utilsApi] = {'path': 'other.cgi', 'maxVersion': 1};
    final badCap = cubit.repository.openGpuInfo();
    addTearDown(badCap.close);
    await expectLater(badCap.load(), throwsException);

    final started = Completer<RequestOptions>();
    final dio = Dio()
      ..interceptors.add(InterceptorsWrapper(onRequest: (r, h) {
        started.complete(r);
      }));
    final repo = DockerRepository(dio, 'https://nas.invalid', 'test');
    addTearDown(repo.close);
    final cancellable = repo.openGpuInfo();
    final pending =
        expectLater(cancellable.load(), throwsA(isA<DioException>()));
    final request = await started.future;
    cancellable.close();
    expect(request.cancelToken!.isCancelled, isTrue);
    await pending;
  });

  Future<void> openGpu(WidgetTester t, {bool english = false}) async {
    t.view.physicalSize = const Size(320, 740);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.resetPhysicalSize);
    addTearDown(t.view.resetDevicePixelRatio);
    await t.pumpWidget(MaterialApp(
      theme: english ? ThemeData.dark() : ThemeData.light(),
      localizationsDelegates: [if (english) const NasLanguage()],
      locale: english ? const Locale('en') : null,
      home: BlocProvider.value(value: cubit, child: const DockerPage()),
    ));
    await t.pumpAndSettle();
    await t.tap(find.byTooltip(english ? 'Docker settings' : 'Docker 设置'));
    await t.pumpAndSettle();
    expect(gpuCalls(), isEmpty);
    final entry = find.text(english ? 'GPU info' : 'GPU 信息');
    await t.ensureVisible(entry);
    await t.tap(entry);
    await t.pumpAndSettle();
  }

  testWidgets('按需打开 GPU 信息并处理失败重试、不支持、撤权与过期', (t) async {
    await openGpu(t);
    expect(find.text('是'), findsOneWidget);
    expect(find.text('否'), findsOneWidget);
    expect(find.text('未知'), findsOneWidget);
    expect(find.text('535.104'), findsOneWidget);
    expect(find.text('—'), findsOneWidget);
    expect(find.textContaining('secret'), findsNothing);

    fixture.errors[_utilsApi] = 500;
    await t.tap(find.byTooltip('刷新').last);
    await t.pumpAndSettle();
    expect(find.text('重试'), findsOneWidget);
    fixture.errors.remove(_utilsApi);
    await t.tap(find.text('重试'));
    await t.pumpAndSettle();
    expect(find.text('535.104'), findsOneWidget);

    fixture.errors[_utilsApi] = 104;
    await t.tap(find.byTooltip('刷新').last);
    await t.pumpAndSettle();
    expect(find.text('此设备未提供该接口'), findsOneWidget);

    fixture.errors[_utilsApi] = 105;
    await t.tap(find.byTooltip('刷新').last);
    await t.pumpAndSettle();
    expect(find.text('当前账号没有权限'), findsOneWidget);

    fixture.errors[_utilsApi] = 119;
    await t.tap(find.byTooltip('刷新').last);
    await t.pumpAndSettle();
    expect(expired, 1);
    expect(cubit.state.containersStatus, DockerStatus.expired);
  });

  testWidgets('英文深色窄屏渲染 GPU 信息并响应上层撤权', (t) async {
    await openGpu(t, english: true);
    expect(find.text('Yes'), findsOneWidget);
    expect(find.text('No'), findsOneWidget);
    expect(find.text('Unknown'), findsOneWidget);
    expect(t.takeException(), isNull);

    fixture.dockerInfoError = 105;
    final refresh = cubit.refresh();
    await t.pumpAndSettle();
    await refresh;
    expect(find.text('535.104'), findsNothing);
  });
}
