import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:my_synology_app/core/api/synology_api.dart';
import 'package:my_synology_app/core/auth/bloc/auth_bloc.dart';
import 'package:my_synology_app/core/auth/models/login_history.dart';
import 'package:my_synology_app/core/auth/repositories/auth_repository.dart';
import 'package:my_synology_app/core/auth/repositories/login_history_repository.dart';
import 'package:my_synology_app/core/crypto/crypto_service.dart';
import 'package:my_synology_app/features/auth/pages/login_page.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  late AuthBloc bloc;
  late SharedPreferences prefs;
  late List<RequestOptions> requests;

  setUpAll(CryptoService.init);
  Future<void> openPage(WidgetTester tester) async {
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
    prefs = await SharedPreferences.getInstance();
    requests = [];
    final dio = Dio()
      ..interceptors.add(InterceptorsWrapper(onRequest: (r, handler) {
        if (r.method == 'GET') {
          handler.resolve(Response(requestOptions: r, data: {
            'success': true,
            'data': {
              'SYNO.API.Auth': {'path': 'entry.cgi'}
            }
          }));
          return;
        }
        requests.add(r);
        final otp = r.data['otp_code'];
        handler.resolve(Response(
            requestOptions: r,
            data: otp == null
                ? {
                    'success': false,
                    'error': {
                      'code': 403,
                      'errors': {
                        'token': 'challenge',
                        'types': ['otp']
                      }
                    }
                  }
                : otp == '012345'
                    ? {
                        'success': true,
                        'data': {'sid': 'new-session', 'device_id': 'trusted'}
                      }
                    : {
                        'success': false,
                        'error': {'code': 404}
                      }));
      }));
    bloc = AuthBloc(AuthRepository(SynologyApi(dio), prefs));
    addTearDown(bloc.close);
    await tester.pumpWidget(BlocProvider.value(
        value: bloc, child: const MaterialApp(home: LoginPage())));
  }

  Future<void> showLogin(WidgetTester tester, {bool remember = true}) async {
    await openPage(tester);
    final fields = find.byType(TextFormField);
    await tester.enterText(fields.at(0), 'nas.example');
    await tester.enterText(fields.at(1), 'tester');
    await tester.enterText(fields.at(2), 'sample');
    if (!remember) await tester.tap(find.text('记住密码'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('登录'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('登录'));
    await tester.pumpAndSettle();
    expect(find.text('双重验证'), findsOneWidget);
  }

  Future<void> verify(WidgetTester tester, String code) async {
    await tester.enterText(find.byType(TextField), code);
    await tester.pump();
    await tester.tap(find.text('验证并登录'));
    await tester.pumpAndSettle();
  }

  testWidgets('端口菜单、协议切换与无凭据测试连接', (tester) async {
    await openPage(tester);
    final address = find.byType(TextFormField).first;
    await tester.enterText(address, 'nas.example');
    await tester.pumpAndSettle();
    await tester.tap(find.text('端口 5001'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('443'));
    await tester.pumpAndSettle();
    expect(find.text('端口 443'), findsOneWidget);
    await tester.ensureVisible(find.text('HTTPS'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('HTTPS'));
    await tester.pumpAndSettle();
    expect(find.text('http://nas.example:80'), findsOneWidget);
    await tester.tap(find.text('HTTPS'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('测试连接'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('测试连接'));
    await tester.pumpAndSettle();
    expect(find.text('DSM 连接成功 · https://nas.example:443'), findsOneWidget);
    expect(requests, isEmpty);
    await tester.enterText(address, 'localnas');
    await tester.pumpAndSettle();
    expect(find.text('QuickConnect · HTTPS'), findsOneWidget);
    await tester.tap(find.text('直接连接主机名'));
    await tester.pumpAndSettle();
    expect(find.text('端口 5001'), findsOneWidget);
  });

  testWidgets('从历史账号登录时，设备信任失效会关闭列表并显示验证码', (tester) async {
    await openPage(tester);
    await LoginHistoryRepository(prefs).addHistory(LoginHistory(
      server: 'https://nas.example:5001',
      username: 'saved-user',
      password: 'sample',
      useHttps: true,
      loginTime: DateTime.now(),
      deviceId: 'revoked',
      deviceToken: 'revoked',
    ));
    await tester.ensureVisible(find.text('历史账号'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('历史账号'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('saved-user'));
    await tester.pumpAndSettle();
    expect(find.text('双重验证'), findsOneWidget);
    expect(requests.single.data['device_id'], 'revoked');
    await verify(tester, '012345');
    expect((bloc.state as Authenticated).user.username, 'saved-user');
    expect(
        (await LoginHistoryRepository(prefs).getHistory())
            .single
            .isTrustedDevice,
        isFalse);
  });

  testWidgets('验证码错误时可以重试，成功后保存用户同意的设备信任', (tester) async {
    await showLogin(tester);
    await tester.tap(find.text('信任此设备'));
    await verify(tester, '111111');
    expect(find.text('验证码错误'), findsOneWidget);
    expect(tester.widget<TextField>(find.byType(TextField)).controller!.text,
        isEmpty);
    await verify(tester, '012345');
    expect(bloc.state, isA<Authenticated>());
    for (final r in requests) {
      final uri = Uri.parse(r.uri.queryParameters['url'] ?? r.uri.toString());
      expect(uri.path, '/webapi/entry.cgi');
      expect(uri.port, 5001);
      expect(r.followRedirects, isFalse);
    }
    expect(requests.last.headers['X-SYNO-TOKEN'], 'challenge');
    expect(requests.last.data['enable_device_token'], 'yes');
    final history = await LoginHistoryRepository(prefs).getHistory();
    expect(history.single.deviceId, 'trusted');
  });

  testWidgets('不记住密码时隐藏信任选项，OTP 成功也不保存凭据', (tester) async {
    await showLogin(tester, remember: false);
    expect(find.text('信任此设备'), findsNothing);
    await verify(tester, '012345');
    expect(bloc.state, isA<Authenticated>());
    expect(requests.last.data.containsKey('enable_device_token'), isFalse);
    expect(await CryptoService.storage.readAll(), isEmpty);
    expect(prefs.getKeys(), isEmpty);
  });

  testWidgets('验证码不完整时不能提交，返回后保留登录表单', (tester) async {
    await showLogin(tester);
    await tester.enterText(find.byType(TextField), '123');
    await tester.pump();
    expect(tester.widget<FilledButton>(find.byType(FilledButton)).onPressed,
        isNull);
    await tester.tap(find.text('返回登录'));
    await tester.pumpAndSettle();
    expect(find.text('nas.example'), findsOneWidget);
    expect(bloc.state, isA<Unauthenticated>());
    expect(requests.length, 1);
  });
}
