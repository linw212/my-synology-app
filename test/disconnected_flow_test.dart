import 'dart:async';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:my_synology_app/core/api/synology_api.dart';
import 'package:my_synology_app/core/api/synology_photos_api.dart';
import 'package:my_synology_app/core/api/web_proxy_helper.dart';
import 'package:my_synology_app/core/auth/repositories/auth_repository.dart';
import 'package:my_synology_app/core/auth/repositories/login_history_repository.dart';
import 'package:my_synology_app/core/crypto/crypto_service.dart';
import 'package:my_synology_app/main.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUpAll(CryptoService.init);
  for (final offlineAtStartup in [true, false]) {
    testWidgets(
        offlineAtStartup
            ? '旧地址断线，启动保留会话并支持重试连接恢复'
            : '九个页面模拟断线、重试、迟到的个人目录响应与前台复检', (tester) async {
      tester.view.physicalSize = const Size(360, 780);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      SharedPreferences.setMockInitialValues({});
      FlutterSecureStorage.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      var disconnected = true;
      var expireSession = false;
      var checking = true;
      var hold = false;
      final lateFolder = Completer<void>();
      final requests = <String>[];
      final dio = Dio()
        ..interceptors.add(InterceptorsWrapper(onRequest: (r, h) async {
          final uri = WebProxyHelper.isProxyUri(r.uri)
              ? Uri.parse(r.uri.queryParameters['url']!)
              : r.uri;
          final q = r.data ?? uri.queryParameters;
          final name = "${q['api']}.${q['method']}";
          requests.add(name);
          final login = q['method'] == 'login';
          if (expireSession && name == 'SYNO.Core.System.info') {
            h.resolve(Response(requestOptions: r, data: {
              'success': false,
              'error': {'code': 119}
            }));
            return;
          }
          final probe = checking && !login;
          if (probe) checking = false;
          final blocked =
              disconnected && !login && (!probe || offlineAtStartup);
          if (hold && name == 'SYNO.Foto.Browse.Folder.get') {
            await lateFolder.future;
          }
          if (blocked) {
            h.reject(DioException(
                requestOptions: r,
                type: DioExceptionType.connectionError,
                error:
                    'Connection closed before full header was received, uri=https://private.invalid/webapi/entry.cgi?_sid=marker'));
            return;
          }
          h.resolve(Response(requestOptions: r, data: {
            'success': true,
            'data': {
              'sid': 'marker',
              'model': 'Mock NAS',
              'id': 42,
              'cpu': {'total': 15},
              'memory': {'total_real': 1048576, 'real_usage': 25},
              'volumes': [],
              'interfaces': [],
              'list': name == 'SYNO.FotoTeam.Browse.Folder.list'
                  ? [
                      {'id': 8, 'name': 'SharedFolder'}
                    ]
                  : [],
              'shares': [
                {'name': 'home', 'path': '/home'}
              ],
              'tasks': [
                {'id': '1', 'title': 'sample.zip', 'status': 'finished'}
              ]
            }
          }));
        }));
      final api = SynologyApi(dio);
      final auth = AuthRepository(api, prefs);
      await tester.runAsync(() => auth.login(
          server: 'mock.invalid', username: 'local', password: 'test'));
      await tester.pumpWidget(SynologyApp(
          prefs: prefs,
          authRepo: auth,
          api: api,
          photosApi: SynologyPhotosApi(dio)));
      Future<void> settle() async {
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 450));
        await tester.pump(const Duration(milliseconds: 350));
        expect(
            find.textContaining(
                RegExp(r'DioException|_sid|private\.invalid|marker|entry\.cgi'),
                skipOffstage: false),
            findsNothing);
      }

      Future<void> tap(String label) async {
        final item = find.text(label).last;
        await tester.ensureVisible(item);
        await settle();
        await tester.tap(item);
        await settle();
      }

      Future<void> back() async {
        await tester.binding.handlePopRoute();
        await settle();
      }

      void problem() {
        expect(find.textContaining('响应前中断'), findsWidgets);
        expect(find.text('重试'), findsWidgets);
      }

      await settle();
      if (offlineAtStartup) {
        expect(find.text('登录'), findsOneWidget);
        expect(find.text('重试连接'), findsOneWidget);
        expect(find.textContaining('重新登录'), findsNothing);
        expect(await auth.hasSavedSession(), isTrue);
        expect(requests.where((n) => n.endsWith('.login')), hasLength(1));
        disconnected = false;
        await tap('重试连接');
        expect(find.text('Mock NAS'), findsOneWidget);
        expect(auth.sessionId, 'marker');
        await tester.pumpWidget(const SizedBox.shrink());
        return;
      }
      problem();
      await tap('系统监控');
      problem();
      await back();
      await tap('设置');
      await tap('存储管理');
      problem();
      await back();
      await tap('网络设置');
      problem();
      await back();
      disconnected = false;
      await back();
      await tap('重试');
      expect(find.text('Mock NAS'), findsOneWidget);
      await tap('系统监控');
      expect(find.text('历史趋势'), findsOneWidget);
      await back();
      disconnected = true;
      await tap('文件');
      problem();
      disconnected = false;
      await tap('重试');
      expect(find.text('home'), findsOneWidget);
      disconnected = true;
      await tap('图库');
      problem();
      disconnected = false;
      await tap('重试');
      expect(find.text('暂无照片'), findsOneWidget);
      disconnected = true;
      await tap('合集');
      await tap('文件夹');
      expect(find.text('个人空间'), findsOneWidget);
      problem();
      hold = true;
      await tap('重试');
      disconnected = false;
      await tap('共享空间');
      lateFolder.complete();
      await settle();
      expect(find.text('共享空间'), findsOneWidget);
      expect(find.text('SharedFolder'), findsOneWidget);
      expect(find.textContaining('响应前中断'), findsNothing);
      expect(requests, contains('SYNO.FotoTeam.Browse.Item.list'));
      disconnected = true;
      await tester.tap(find.byType(BackButton));
      await settle();
      await tap('下载管理');
      problem();
      disconnected = false;
      await tap('重试');
      expect(find.text('sample.zip'), findsOneWidget);
      await back();
      await tap('设置');
      await tap('网络设置');
      expect(find.text('NAS 未返回网络接口'), findsOneWidget);
      disconnected = true;
      for (final state in [
        AppLifecycleState.inactive,
        AppLifecycleState.hidden,
        AppLifecycleState.paused,
        AppLifecycleState.hidden,
        AppLifecycleState.inactive
      ]) {
        tester.binding.handleAppLifecycleStateChanged(state);
      }
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await settle();
      // 瞬时断网不应踢出登录，仍保留当前会话
      expect(find.text('登录'), findsNothing);
      expect(auth.sessionId, 'marker');

      // 无记住密码且服务端返回 119 时才退出到登录页
      await tester.runAsync(() => LoginHistoryRepository(prefs).clearHistory());
      disconnected = false;
      expireSession = true;
      for (final state in [
        AppLifecycleState.inactive,
        AppLifecycleState.hidden,
        AppLifecycleState.paused,
        AppLifecycleState.hidden,
        AppLifecycleState.inactive
      ]) {
        tester.binding.handleAppLifecycleStateChanged(state);
      }
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await settle();
      expect(find.text('登录'), findsOneWidget);
      expect(find.textContaining('重新登录'), findsWidgets);
      expect(find.text('首页'), findsNothing);
      expect(auth.sessionId, isNull);
      expect(requests.where((n) => n.endsWith('.login')), hasLength(1));
      await tester.pumpWidget(const SizedBox.shrink());
    });
  }
}
