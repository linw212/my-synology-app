import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:my_synology_app/core/api/synology_api.dart';
import 'package:my_synology_app/core/api/web_proxy_helper.dart';
import 'package:my_synology_app/core/auth/bloc/auth_bloc.dart';
import 'package:my_synology_app/core/auth/models/login_history.dart';
import 'package:my_synology_app/core/auth/repositories/auth_repository.dart';
import 'package:my_synology_app/core/auth/repositories/login_history_repository.dart';
import 'package:my_synology_app/core/crypto/crypto_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  late SharedPreferences prefs;
  late SynologyApi api;
  late AuthRepository repo;
  late LoginHistoryRepository histories;
  late List<RequestOptions> requests;
  late Map<String, dynamic> response;
  Completer<void>? gate;
  final refreshing = Completer<void>();

  setUpAll(CryptoService.init);
  setUp(() async {
    FlutterSecureStorage.setMockInitialValues({});
    SharedPreferences.setMockInitialValues({});
    prefs = await SharedPreferences.getInstance();
    requests = [];
    gate = null;
    response = {
      'success': true,
      'data': {'sid': 'session-1'}
    };
    final dio = Dio()
      ..interceptors.add(InterceptorsWrapper(
        onRequest: (options, handler) async {
          requests.add(options);
          if (gate != null && !refreshing.isCompleted) refreshing.complete();
          await gate?.future;
          handler.resolve(Response(requestOptions: options, data: response));
        },
      ));
    api = SynologyApi(dio);
    repo = AuthRepository(api, prefs);
    histories = LoginHistoryRepository(prefs);
  });

  test('规范化地址保留显式端口、IPv6 和反向代理路径', () {
    expect(
        SynologyApi.normalizeServer('nas.example'), 'https://nas.example:5001');
    expect(SynologyApi.normalizeServer('http://[::1]/'), 'http://[::1]:5000');
    for (final address in [
      'https://nas.example:443',
      'http://nas.example:80',
      'https://nas.example:8443/dsm'
    ]) {
      expect(SynologyApi.normalizeServer('$address/'), address);
    }
    for (final invalid in [
      ' ',
      'https://',
      'ftp://nas',
      'https://u:p@nas',
      'nas:70000',
      'nas?sid=x'
    ]) {
      expect(() => SynologyApi.normalizeServer(invalid), throwsFormatException);
    }
  });

  test('表单登录、应用重启、刷新和退出始终使用实际 NAS 地址', () async {
    const endpoint = 'http://nas.example:8080';
    const password = r'ENC:abc$123&+#';
    await repo.login(
        server: endpoint,
        displayServer: 'nas.example:8080',
        username: 'a',
        password: password);
    expect(requests.single.uri.toString(), isNot(contains('passwd')));
    expect(requests.single.method, 'POST');
    expect(requests.single.contentType, Headers.formUrlEncodedContentType);
    expect(requests.single.data['passwd'], password);
    expect(prefs.getKeys(), isEmpty);
    final restored = AuthRepository(api, prefs);
    expect(await restored.isAuthenticated(), isTrue);
    final probe = requests.removeLast();
    expect(probe.data['_sid'], 'session-1');
    expect(probe.data.containsKey('passwd'), isFalse);
    expect(probe.uri.toString(),
        WebProxyHelper.wrapIfWeb('$endpoint/webapi/entry.cgi'));
    expect(restored.server, endpoint);
    expect(restored.currentUser!.server, 'nas.example:8080');
    response['data']['sid'] = 'session-2';
    expect((await restored.refreshSession())?.user?.server, 'nas.example:8080');
    expect(requests.last.data['passwd'], password);
    expect(restored.sessionId, 'session-2');
    await restored.logout();
    expect(requests.last.data['method'], 'logout');
    expect(requests.last.data['_sid'], 'session-2');
    expect(requests.last.data['session'], 'webui');
    expect(
        requests.every((r) =>
            r.uri.toString() ==
            WebProxyHelper.wrapIfWeb('$endpoint/webapi/auth.cgi')),
        isTrue);
    expect(await AuthRepository(api, prefs).isAuthenticated(), isFalse);
    expect((await histories.getHistory()).single.password, password);
  });

  test('旧版登录历史和会话迁移后不再使用偏好设置中的凭据', () async {
    final legacy = LoginHistory(
        server: 'nas.example',
        username: 'a',
        password: CryptoService.encrypt('secret'),
        useHttps: false,
        loginTime: DateTime(2025),
        deviceId: 'id',
        deviceToken: 'id');
    await prefs
        .setStringList('login_history', ['{invalid', legacy.toJsonString()]);
    await prefs.setString('session_id', 'legacy-sid');
    await prefs.setString('username', 'a');
    await prefs.setString('server', 'nas.example');
    expect(await repo.isAuthenticated(), isTrue);
    expect(prefs.containsKey('login_history'), isFalse);
    expect(prefs.getKeys(), isEmpty);
    expect(repo.sessionId, 'legacy-sid');
    expect(requests.removeLast().data['_sid'], 'legacy-sid');
    expect((await repo.refreshSession())?.user?.username, 'a');
    expect(requests.single.data['device_id'], 'id');
    expect(requests.single.data['passwd'], 'secret');
    expect((await histories.getHistory()).single.isTrustedDevice, isTrue);
  });

  test('临时登录移除同一账号的旧凭据，不影响其他账号，重启后需重新登录', () async {
    for (final username in ['a', 'b']) {
      await repo.login(
          server: 'host.example', username: username, password: 'prior');
    }
    await repo.login(
        server: 'https://host.example:5001',
        username: 'a',
        password: 'new',
        rememberPassword: false);
    expect(repo.sessionId, 'session-1');
    expect((await histories.getHistory()).single.username, 'b');
    expect(await repo.refreshSession(), isNull);
    expect(await AuthRepository(api, prefs).isAuthenticated(), isFalse);
  });

  test('设备信任失效后可重新验证，未同意信任时不保留旧令牌', () async {
    final item = LoginHistory(
        server: 'nas.example',
        username: 'a',
        password: 'pass',
        useHttps: true,
        loginTime: DateTime.now(),
        deviceId: 'expired',
        deviceToken: 'expired');
    response = {
      'success': false,
      'error': {'code': 406}
    };
    final login = await repo.loginFromHistory(item);
    expect(login.requiresOtp, isTrue);
    expect(requests.first.data['device_id'], 'expired');
    response = {
      'success': true,
      'data': {'sid': 'ok', 'device_id': 'unused'}
    };
    await repo.verifyOtp(token: login.token!, otp: '012345');
    expect(requests.last.headers.containsKey('X-SYNO-TOKEN'), isFalse);
    expect(requests.last.data.containsKey('enable_device_token'), isFalse);
    expect(requests.last.data['otp_code'], '012345');
    expect((await histories.getHistory()).single.isTrustedDevice, isFalse);
  });

  test('静默刷新需要 OTP 时清除旧 SID 并直接进入验证码界面', () async {
    await repo.login(server: 'host.example', username: 'a', password: 'secret');
    final bloc = AuthBloc(repo);
    addTearDown(bloc.close);
    bloc.add(const AuthStarted());
    await bloc.stream.firstWhere((s) => s is Authenticated);
    response = {
      'success': false,
      'error': {
        'code': 403,
        'errors': {'token': 'new-token'}
      }
    };
    bloc.add(const AuthRefreshSession());
    await bloc.stream.firstWhere((s) => s is AuthRequiresOtp);
    expect(await AuthRepository(api, prefs).isAuthenticated(), isFalse);
    response = {
      'success': true,
      'data': {'sid': 'new-sid'}
    };
    bloc.add(const AuthOtpVerified(otp: '123456'));
    await bloc.stream.firstWhere((s) => s is Authenticated);
    expect(requests.last.headers['X-SYNO-TOKEN'], 'new-token');
    expect(repo.sessionId, 'new-sid');
  });

  for (final scenario in ['启动成功', '启动OTP', '启动失败', '刷新断网']) {
    test('退出优先：$scenario 迟到响应不得恢复或保留会话', () async {
      await repo.login(server: 'nas.example', username: 'a', password: 'local');
      final cold = scenario != '刷新断网';
      final started = Completer<void>(), finish = Completer<void>();
      final transport = Dio()
        ..interceptors.add(InterceptorsWrapper(onRequest: (o, h) async {
          if (o.method == 'GET') {
            h.resolve(Response(requestOptions: o, data: {
              'success': true,
              'data': {
                'SYNO.API.Auth': {'path': 'entry.cgi', 'maxVersion': 7}
              }
            }));
            return;
          }
          final method = o.data['method'];
          void reject(int code) => h.resolve(Response(requestOptions: o, data: {
                'success': false,
                'error': {'code': code}
              }));
          if (method == 'info' && cold) return reject(119);
          if (method == 'login' && o.data['account'] == 'a') {
            started.complete();
            await finish.future;
            if (!cold) {
              h.reject(DioException(
                  requestOptions: o, type: DioExceptionType.connectionError));
              return;
            }
            if (scenario == '启动OTP') return reject(403);
            if (scenario == '启动失败') return reject(400);
          }
          if (method == 'logout') {
            h.reject(DioException(
                requestOptions: o, type: DioExceptionType.receiveTimeout));
            return;
          }
          h.resolve(Response(requestOptions: o, data: {
            'success': true,
            'data': {'sid': 'new'}
          }));
        }));
      final api2 = SynologyApi(transport);
      final r = AuthRepository(api2, prefs);
      final b = AuthBloc(r);
      addTearDown(b.close);
      final states = <AuthState>[];
      b.stream.listen(states.add);
      b.add(const AuthStarted());
      if (!cold) {
        await b.stream.firstWhere((s) => s is Authenticated);
        b.add(const AuthRefreshSession());
      }
      await started.future;
      states.clear();
      b
        ..add(const AuthLogoutRequested())
        ..add(const AuthLogoutRequested());
      await b.stream.firstWhere((s) => s is AuthLoading);
      final result = b.stream.firstWhere((s) => s is! AuthLoading);
      finish.complete();
      expect(await result, isA<Unauthenticated>());
      await pumpEventQueue();
      expect(states.where((s) => s is! AuthLoading), [isA<Unauthenticated>()]);
      expect(r.sessionId, isNull);
      expect(r.currentUser, isNull);
      expect(await r.hasSavedSession(), isFalse);
      expect(await AuthRepository(api2, prefs).isAuthenticated(), isFalse);
      final history = (await histories.getHistory()).single;
      b.add(AuthHistoryRequested(history.copyWith(username: 'b')));
      expect(await b.stream.firstWhere((s) => s is! AuthLoading),
          isA<Authenticated>());
      expect(r.currentUser!.username, 'b');
    });
  }

  test('退出时安全存储删除失败必须提示并清除内存', () async {
    await repo.login(server: 'nas.example', username: 'a', password: 'local');
    FlutterSecureStorage.setMockInitialValues(
        Map.unmodifiable(await CryptoService.storage.readAll()));
    final bloc = AuthBloc(repo);
    addTearDown(bloc.close);
    bloc.add(const AuthLogoutRequested());
    final state = await bloc.stream.firstWhere((s) => s is! AuthLoading);
    expect(state, isA<AuthError>());
    expect((state as AuthError).message, contains('安全存储'));
    expect(repo.sessionId, isNull);
  });

  test('刷新并发去重，退出登录后不会恢复刚刷新的会话', () async {
    await repo.login(server: 'host.example', username: 'a', password: 'secret');
    final bloc = AuthBloc(repo);
    addTearDown(bloc.close);
    bloc.add(const AuthStarted());
    await bloc.stream.firstWhere((s) => s is Authenticated);
    expect(requests.removeLast().data['method'], 'info');
    gate = Completer<void>();
    bloc
      ..add(const AuthRefreshSession())
      ..add(const AuthRefreshSession());
    await refreshing.future;
    expect(requests.length, 2);
    bloc.add(const AuthLogoutRequested());
    await bloc.stream.firstWhere((s) => s is AuthLoading);
    gate!.complete();
    await bloc.stream.firstWhere((s) => s is Unauthenticated);
    expect(requests.length, 3);
    expect(await AuthRepository(api, prefs).isAuthenticated(), isFalse);
  });

  test('同一地址连续五次密码失败限流，其他账号和超时后可继续登录', () async {
    var now = DateTime(2026);
    final auth = AuthRepository(api, prefs, now: () => now);
    response = {
      'success': false,
      'error': {'code': 400}
    };
    for (var i = 0; i < 5; i++) {
      await expectLater(
          auth.login(server: 'nas', username: 'a', password: 'wrong'),
          throwsException);
    }
    response = {
      'success': true,
      'data': {'sid': 'ok'}
    };
    await expectLater(
        auth.login(
            server: 'https://nas:5001/', username: 'A', password: 'right'),
        throwsException);
    expect(requests, hasLength(5));
    await auth.login(server: 'nas', username: 'b', password: 'right');
    now = now.add(const Duration(minutes: 1));
    await auth.login(server: 'nas', username: 'a', password: 'right');
    expect(auth.currentUser?.username, 'a');
  });

  test('历史导入去重，导出无敏感字段，换地址清除信任和自动刷新密码', () async {
    final entry = LoginHistory(
        server: 'https://nas:5001',
        username: 'u',
        password: 'private',
        useHttps: true,
        deviceId: 'device',
        deviceToken: 'token',
        loginTime: DateTime.now());
    await histories.addHistory(entry);
    final exported = LoginHistoryRepository.exportAccounts([entry]);
    expect(exported, '[{"server":"https://nas:5001","username":"u"}]');
    final parsed = LoginHistoryRepository.parseAccounts(
        '[{"server":"nas","username":"u"},{"server":"nas2","username":"a","password":"ignored"}]');
    expect(await histories.importAccounts(parsed), 1);
    final before = await histories.getHistory();
    expect(before.first.isTrustedDevice, isTrue);
    expect(before.last.password, isEmpty);
    await histories.editServer(entry, 'nas3');
    final changed = (await histories.getHistory()).first;
    expect(changed.server, 'https://nas3:5001');
    expect(changed.password, isEmpty);
    expect(changed.isTrustedDevice, isFalse);
    expect(
        () => LoginHistoryRepository.parseAccounts(
            '[{"server":"http://user:pw@nas","username":"a"}]'),
        throwsFormatException);
    await histories.removeMany([changed, before.last]);
    expect(await histories.getHistory(), isEmpty);
  });

  test('闲置超时后重启也不会恢复旧会话，保留记住的账号', () async {
    await prefs.setInt('idleMinutes', 5);
    var now = DateTime(2026);
    final auth = AuthRepository(api, prefs, now: () => now);
    await auth.login(server: 'nas', username: 'a', password: 'saved');
    now = now.add(const Duration(minutes: 5));
    final restored = AuthRepository(api, prefs, now: () => now);
    expect(await restored.isAuthenticated(), isFalse);
    expect(restored.sessionId, isNull);
    expect((await histories.getHistory()).single.username, 'a');
  });

  test('不同端口的 NAS 不得复用设备信任', () async {
    final history = LoginHistory(
        server: 'nas.example',
        username: 'u',
        password: 'p',
        useHttps: true,
        loginTime: DateTime.now(),
        deviceId: 'private-device',
        deviceToken: 'private-token');
    await repo.login(
        server: 'nas.example:5555',
        username: 'u',
        password: 'p',
        trustedDevice: history);
    expect(requests.single.data.containsKey('device_id'), isFalse);
    expect((await histories.getHistory()).single.isTrustedDevice, isFalse);
  });

  for (final code in [106, 107, 119]) {
    test('启动检查旧会话 $code：无记住密码时拒绝且不发送密码', () async {
      await repo.login(server: 'nas.example', username: 'a', password: 'local');
      await histories.editServer(
          (await histories.getHistory()).single, 'https://nas.example:5001');
      await histories.clearHistory();
      response = {
        'success': false,
        'error': {'code': code}
      };
      final bloc = AuthBloc(repo);
      addTearDown(bloc.close);
      bloc.add(const AuthStarted());
      final result = await bloc.stream.first;
      expect(result, isA<AuthError>());
      expect((result as AuthError).message, contains('重新登录'));
      expect(result.canRetryRestore, isFalse);
      expect(repo.sessionId, isNull);
      expect(await AuthRepository(api, prefs).isAuthenticated(), isFalse);
      expect(requests, hasLength(2));
      expect(requests.last.data.containsKey('passwd'), isFalse);
      expect(requests.last.followRedirects, isFalse);
    });

    test('启动检查旧会话 $code：有记住密码时静默刷新恢复登录', () async {
      await repo.login(server: 'nas.example', username: 'a', password: 'local');
      var expiredOnce = true;
      final dio = Dio()
        ..interceptors.add(InterceptorsWrapper(
          onRequest: (options, handler) async {
            requests.add(options);
            final method = options.data is Map ? options.data['method'] : null;
            if (method == 'info' && expiredOnce) {
              expiredOnce = false;
              handler.resolve(Response(requestOptions: options, data: {
                'success': false,
                'error': {'code': code}
              }));
              return;
            }
            handler.resolve(Response(requestOptions: options, data: {
              'success': true,
              'data': {'sid': 'session-refreshed'}
            }));
          },
        ));
      final freshApi = SynologyApi(dio);
      final freshRepo = AuthRepository(freshApi, prefs);
      final bloc = AuthBloc(freshRepo);
      addTearDown(bloc.close);
      bloc.add(const AuthStarted());
      expect(await bloc.stream.first, isA<Authenticated>());
      expect(freshRepo.sessionId, 'session-refreshed');
      expect(requests.last.data['passwd'], 'local');
    });
  }

  test('启动静默刷新需 OTP 或密码失效时清除旧会话并正确跳转', () async {
    await repo.login(server: 'nas.example', username: 'a', password: 'old');
    final dio = Dio()
      ..interceptors.add(InterceptorsWrapper(onRequest: (options, handler) {
        final method = options.data is Map ? options.data['method'] : null;
        if (method == 'info') {
          handler.resolve(Response(requestOptions: options, data: {
            'success': false,
            'error': {'code': 119}
          }));
          return;
        }
        handler.resolve(Response(requestOptions: options, data: response));
      }));
    response = {
      'success': false,
      'error': {
        'code': 403,
        'errors': {'token': 'otp-tok'}
      }
    };
    final otpBloc = AuthBloc(AuthRepository(SynologyApi(dio), prefs));
    addTearDown(otpBloc.close);
    otpBloc.add(const AuthStarted());
    expect(await otpBloc.stream.first, isA<AuthRequiresOtp>());
    expect(await AuthRepository(SynologyApi(dio), prefs).hasSavedSession(),
        isFalse);

    response = {
      'success': true,
      'data': {'sid': 'session-2'}
    };
    await repo.login(server: 'nas.example', username: 'a', password: 'wrong');
    response = {
      'success': false,
      'error': {'code': 400}
    };
    final rejBloc = AuthBloc(AuthRepository(SynologyApi(dio), prefs));
    addTearDown(rejBloc.close);
    rejBloc.add(const AuthStarted());
    final state = await rejBloc.stream.first;
    expect(state, isA<AuthError>());
    expect((state as AuthError).canRetryRestore, isFalse);
    expect(await AuthRepository(SynologyApi(dio), prefs).hasSavedSession(),
        isFalse);
    expect((await histories.getHistory()).single.username, 'a');
  });

  test('启动遇到瞬时断网时保留本地会话，网络恢复后重试即可进入', () async {
    await repo.login(server: 'nas.example', username: 'a', password: 'local');
    var offline = true;
    final dio = Dio()
      ..interceptors.add(InterceptorsWrapper(onRequest: (options, handler) {
        requests.add(options);
        if (offline) {
          handler.reject(DioException(
            requestOptions: options,
            type: DioExceptionType.connectionError,
            error: 'Network unreachable',
          ));
          return;
        }
        handler.resolve(Response(requestOptions: options, data: {
          'success': true,
          'data': {'model': 'DS'}
        }));
      }));
    final netRepo = AuthRepository(SynologyApi(dio), prefs);
    final bloc = AuthBloc(netRepo);
    addTearDown(bloc.close);
    bloc.add(const AuthStarted());
    final err =
        await bloc.stream.firstWhere((s) => s is AuthError) as AuthError;
    expect(err.canRetryRestore, isTrue);
    expect(await netRepo.hasSavedSession(), isTrue);
    expect(requests.where((r) => r.data['method'] == 'login'), hasLength(1));

    offline = false;
    bloc.add(const AuthStarted());
    await bloc.stream.firstWhere((s) => s is Authenticated);
    expect(netRepo.sessionId, 'session-1');
  });

  test('DSM 7 认证路径与 v6 版本持久化后，冷启动静默刷新复用', () async {
    final seen = <RequestOptions>[];
    var expireCheck = false;
    final dio = Dio()
      ..interceptors.add(InterceptorsWrapper(onRequest: (options, handler) {
        seen.add(options);
        final target = WebProxyHelper.isProxyUri(options.uri)
            ? Uri.parse(options.uri.queryParameters['url']!)
            : options.uri;
        if (target.path.endsWith('query.cgi')) {
          handler.resolve(Response(requestOptions: options, data: {
            'success': true,
            'data': {
              'SYNO.API.Auth': {'path': 'entry.cgi', 'maxVersion': 7}
            }
          }));
          return;
        }
        final method = options.data is Map ? options.data['method'] : null;
        if (method == 'info' && expireCheck) {
          expireCheck = false;
          handler.resolve(Response(requestOptions: options, data: {
            'success': false,
            'error': {'code': 119}
          }));
          return;
        }
        handler.resolve(Response(requestOptions: options, data: {
          'success': true,
          'data': {'sid': method == 'login' ? 'sid-${seen.length}' : 'ok'}
        }));
      }));
    final v6Repo = AuthRepository(SynologyApi(dio), prefs);
    await v6Repo.login(
      server: 'https://dsm7.example:5001',
      username: 'a',
      password: 'pw',
      discover: true,
    );
    final firstLoginTarget = WebProxyHelper.isProxyUri(seen.last.uri)
        ? Uri.parse(seen.last.uri.queryParameters['url']!)
        : seen.last.uri;
    expect(firstLoginTarget.path, '/webapi/entry.cgi');
    expect(seen.last.data['version'], '6');

    expireCheck = true;
    final coldRepo = AuthRepository(SynologyApi(dio), prefs);
    expect(await coldRepo.isAuthenticated(), isTrue);
    final refreshLogin = seen.last;
    final refreshTarget = WebProxyHelper.isProxyUri(refreshLogin.uri)
        ? Uri.parse(refreshLogin.uri.queryParameters['url']!)
        : refreshLogin.uri;
    expect(refreshTarget.path, '/webapi/entry.cgi');
    expect(refreshLogin.data['method'], 'login');
    expect(refreshLogin.data['version'], '6');
  });

  test('启动仅受限时不退出，前台断网不踢出，过期可自动刷新或无密码退出', () async {
    await repo.login(server: 'nas.example', username: 'a', password: 'local');
    var mode = '105';
    final dio = Dio()
      ..interceptors.add(InterceptorsWrapper(onRequest: (options, handler) {
        requests.add(options);
        if (mode == 'offline') {
          handler.reject(DioException(
            requestOptions: options,
            type: DioExceptionType.connectionError,
            error: 'Connection closed before full header',
          ));
          return;
        }
        if (mode == 'cert') {
          handler.reject(DioException(
            requestOptions: options,
            type: DioExceptionType.badCertificate,
            error: 'CERTIFICATE_VERIFY_FAILED',
          ));
          return;
        }
        final method = options.data is Map ? options.data['method'] : null;
        if (mode == '401' || mode == '105') {
          handler.resolve(Response(requestOptions: options, data: {
            'success': false,
            'error': {'code': int.parse(mode)}
          }));
          return;
        }
        if (mode == 'refresh' && method == 'info') {
          handler.resolve(Response(requestOptions: options, data: {
            'success': false,
            'error': {'code': 119}
          }));
          return;
        }
        if (mode == 'expire-no-pwd') {
          handler.resolve(Response(requestOptions: options, data: {
            'success': false,
            'error': {'code': 119}
          }));
          return;
        }
        handler.resolve(Response(requestOptions: options, data: {
          'success': true,
          'data': {'sid': 'sid-after-resume'}
        }));
      }));
    final r = AuthRepository(SynologyApi(dio), prefs);
    final bloc = AuthBloc(r);
    addTearDown(bloc.close);
    bloc.add(const AuthStarted());
    expect(await bloc.stream.first, isA<Authenticated>());

    mode = '401';
    bloc.add(const AuthResumed());
    await Future<void>.delayed(const Duration(milliseconds: 20));
    expect(bloc.state, isA<Authenticated>());

    mode = 'offline';
    bloc.add(const AuthResumed());
    await Future<void>.delayed(const Duration(milliseconds: 450));
    expect(bloc.state, isA<Authenticated>());
    expect(await r.hasSavedSession(), isTrue);

    mode = 'refresh';
    bloc.add(const AuthResumed());
    await bloc.stream.firstWhere((s) => s is Authenticated);
    expect(r.sessionId, 'sid-after-resume');

    await histories.clearHistory();
    mode = 'expire-no-pwd';
    bloc.add(const AuthResumed());
    await bloc.stream.firstWhere((s) => s is AuthError);
    expect(r.sessionId, isNull);
    expect(await r.hasSavedSession(), isFalse);
  });

  test('回到前台遇到证书异常时清除会话并退出', () async {
    await repo.login(server: 'nas.example', username: 'a', password: 'local');
    var certFail = false;
    final dio = Dio()
      ..interceptors.add(InterceptorsWrapper(onRequest: (options, handler) {
        if (certFail) {
          handler.reject(DioException(
            requestOptions: options,
            type: DioExceptionType.badCertificate,
            error: 'CERTIFICATE_VERIFY_FAILED',
          ));
          return;
        }
        handler.resolve(Response(requestOptions: options, data: {
          'success': true,
          'data': {'sid': 'ok'}
        }));
      }));
    final r = AuthRepository(SynologyApi(dio), prefs);
    final bloc = AuthBloc(r);
    addTearDown(bloc.close);
    bloc.add(const AuthStarted());
    await bloc.stream.firstWhere((s) => s is Authenticated);
    certFail = true;
    bloc.add(const AuthResumed());
    await bloc.stream.firstWhere((s) => s is AuthError);
    expect(r.sessionId, isNull);
    expect(await r.hasSavedSession(), isFalse);
  });
}
