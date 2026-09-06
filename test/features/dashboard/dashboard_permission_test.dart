// 首页权限自适应行为测试（纯本地，无需网络）
//
// 验证：非管理员（noPermission）时
// - 不出现任何"需要管理员权限"提示
// - 有兜底数据时展示存储卡
// - 无兜底数据时隐藏存储卡
import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:my_synology_app/core/api/json_transformer.dart';
import 'package:my_synology_app/core/api/synology_api.dart';
import 'package:my_synology_app/core/auth/bloc/auth_bloc.dart';
import 'package:my_synology_app/core/auth/models/user.dart';
import 'package:my_synology_app/core/auth/repositories/auth_repository.dart';
import 'package:my_synology_app/core/system/bloc/system_bloc.dart';
import 'package:my_synology_app/core/system/models/system_info.dart';
import 'package:my_synology_app/core/system/repositories/system_repository.dart';
import 'package:my_synology_app/features/dashboard/pages/dashboard_page.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// 固定返回无权限错误的假仓库
class _DeniedRepository extends SystemRepository {
  _DeniedRepository() : super(_NeverApi());
  @override
  Future<SystemInfo> getSystemInfo({
    required String server,
    required String sid,
  }) async =>
      throw Exception('获取系统信息失败: 105');
  @override
  Future<SystemUtilization> getSystemUtilization({
    required String server,
    required String sid,
    int ramSizeMB = 0,
  }) async =>
      throw Exception('获取性能数据失败: 105');
  @override
  Future<List<StorageVolume>> getStorageUsage({
    required String server,
    required String sid,
  }) async =>
      throw Exception('获取存储空间失败: 105');
  @override
  Future<List<StorageVolume>> getVolumeStatusViaFileStation({
    required String server,
    required String sid,
  }) async =>
      throw Exception('获取共享文件夹卷状态失败: 403');
}

class _NeverApi extends SynologyApi {
  _NeverApi() : super(Dio());
}

/// 吞掉事件的 AuthBloc：避免构造时的 AuthStarted 触发 secure storage 平台调用
class _StubAuthBloc extends AuthBloc {
  _StubAuthBloc(super.authRepository);
  @override
  void add(AuthEvent event) {}
}

/// 吞掉事件的 SystemBloc：跳过构造时的自动刷新（真实仓库会发起网络请求），
/// 测试直接 emit 目标状态
class _StubSystemBloc extends SystemBloc {
  _StubSystemBloc({required super.repository, required super.server, required super.sid});
  @override
  void add(SystemEvent event) {}
}

SystemLoaded _loaded({
  List<StorageVolume>? storage,
  bool noPermission = true,
  bool storageNoPermission = true,
}) =>
    SystemLoaded(
      info: null,
      utilization: null,
      storage: storage,
      storageNoPermission: storageNoPermission,
      noPermission: noPermission,
    );

Widget _wrap(SystemBloc bloc, AuthBloc authBloc) => MultiBlocProvider(
      providers: [
        BlocProvider<AuthBloc>.value(value: authBloc),
        BlocProvider<SystemBloc>.value(value: bloc),
      ],
      child: const MaterialApp(
        home: DashboardPage(),
      ),
    );

/// 构造已挂载的 bloc：等构造时的自动刷新跑完（假仓库全部返回无权限），
/// 再 emit 目标状态，避免刷新覆盖预置数据。
/// 返回的 bloc 需在测试结束前显式 close（取消周期刷新 Timer）。
Future<(SystemBloc, AuthBloc)> prepare(
  WidgetTester tester,
  SystemLoaded seeded,
) async {

  SharedPreferences.setMockInitialValues({});
  final prefs = await SharedPreferences.getInstance();
  final authBloc = _StubAuthBloc(
    AuthRepository(SynologyApi(createApiDio()), prefs),
  )..emit(const Authenticated(user: User(
      id: '1',
      username: 'devops',
      server: 'test.synology.me',
    )));
  final bloc = _StubSystemBloc(
    repository: _DeniedRepository(),
    server: 'test',
    sid: 'test',
  );

  await tester.pumpWidget(_wrap(bloc, authBloc));

  bloc.emit(seeded);

  await tester.pump();

  return (bloc, authBloc);
}

void main() {
  testWidgets('非管理员 + 无兜底数据：不显示权限提示，不显示存储卡', (tester) async {
    final (bloc, authBloc) = await prepare(tester, _loaded());


    expect(find.textContaining('需要管理员权限'), findsNothing,
        reason: '不应出现权限提示');
    expect(find.text('存储空间'), findsNothing, reason: '无兜底数据时不显示存储卡');
    expect(find.text('快捷操作'), findsOneWidget, reason: '快捷操作正常展示');



    unawaited(bloc.close()); // stub 后 close 会等 emit.onDone 永不完成


    unawaited(authBloc.close());

  });

  testWidgets('非管理员 + FileStation 兜底数据：展示真实存储卡', (tester) async {
    final (bloc, authBloc) = await prepare(tester, _loaded(storage: [
      StorageVolume(name: '卷 1', totalSize: 7670124396544, usedSize: 5137561786240),
      StorageVolume(name: '卷 2', totalSize: 7676748042240, usedSize: 4064045782144),
    ]));

    expect(find.textContaining('需要管理员权限'), findsNothing,
        reason: '不应出现权限提示');
    expect(find.text('存储空间'), findsOneWidget, reason: '有兜底数据时展示存储卡');
    expect(find.textContaining('TB'), findsWidgets, reason: '展示真实容量数字');
    expect(find.text('正常'), findsOneWidget);

    unawaited(bloc.close()); // stub 后 close 会等 emit.onDone 永不完成
    unawaited(authBloc.close());
  });

  testWidgets('管理员：正常展示存储卡', (tester) async {
    final (bloc, authBloc) = await prepare(tester, _loaded(
      storage: [StorageVolume(name: 'volume1', totalSize: 10e12.toInt(), usedSize: 4e12.toInt())],
      noPermission: false,
      storageNoPermission: false,
    ));

    expect(find.text('存储空间'), findsOneWidget);
    expect(find.textContaining('需要管理员权限'), findsNothing);

    unawaited(bloc.close()); // stub 后 close 会等 emit.onDone 永不完成
    unawaited(authBloc.close());
  });
}
