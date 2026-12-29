import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:my_synology_app/app/l10n.dart';
import 'package:my_synology_app/app/themes/app_theme.dart';
import 'package:my_synology_app/core/api/lan_discovery.dart';
import 'package:my_synology_app/core/api/synology_api.dart';
import 'package:my_synology_app/core/auth/bloc/auth_bloc.dart';
import 'package:my_synology_app/core/auth/models/login_history.dart';
import 'package:my_synology_app/core/auth/repositories/auth_repository.dart';
import 'package:my_synology_app/core/auth/repositories/login_history_repository.dart';
import 'package:my_synology_app/core/crypto/crypto_service.dart';
import 'package:my_synology_app/core/settings/preferences.dart';
import 'package:my_synology_app/core/theme/bloc/theme_bloc.dart';
import 'package:my_synology_app/features/auth/pages/login_page.dart';
import 'package:my_synology_app/features/auth/pages/otp_page.dart';
import 'package:my_synology_app/features/auth/widgets/auth_chrome.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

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
    await tester.tap(find.textContaining('连接选项 · 端口 5001'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('443'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('完成'));
    await tester.pumpAndSettle();
    expect(find.textContaining('连接选项 · 端口 443'), findsOneWidget);
    await tester.ensureVisible(find.text('HTTPS 安全访问'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('HTTPS 安全访问'));
    await tester.pumpAndSettle();
    await tester.tap(find.textContaining('连接选项 · 端口 80'));
    await tester.pumpAndSettle();
    expect(find.text('http://nas.example:80'), findsWidgets);
    await tester.tap(find.text('完成'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('HTTPS 安全访问'));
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
    expect(find.textContaining('连接选项 · 端口 5001'), findsOneWidget);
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
    expect(
        find.descendant(
            of: find.widgetWithText(TextFormField, '用户名'),
            matching: find.byTooltip('历史账号')),
        findsOneWidget);
    await tester.tap(find.byTooltip('历史账号'));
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

  testWidgets('OTP 长按粘贴替换已有内容并保留前导零', (tester) async {
    await showLogin(tester);
    final field = find.byType(TextField);
    await tester.enterText(field, '12');
    await tester.pump();
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(
        SystemChannels.platform,
        (call) async =>
            call.method == 'Clipboard.getData' ? {'text': '012 345'} : null);
    addTearDown(() =>
        messenger.setMockMethodCallHandler(SystemChannels.platform, null));
    await tester.longPress(find.byKey(const ValueKey('otp-1')));
    await tester.pumpAndSettle();
    await tester.tap(find.byType(PopupMenuItem<bool>));
    await tester.pumpAndSettle();
    expect(tester.widget<TextField>(field).controller!.text, '012345');
    expect(requests, hasLength(1));
  });

  testWidgets('OTP 六格支持整串输入、定位修改与删除', (tester) async {
    await showLogin(tester);
    final field = find.byType(TextField);
    final controller = tester.widget<TextField>(field).controller!;
    Finder cell(int i) => find.byKey(ValueKey('otp-$i'));
    for (var i = 0; i < 6; i++) {
      expect(tester.getSize(cell(i)).aspectRatio, closeTo(1, 0.01));
    }
    await tester.enterText(field, '01 2-345');
    await tester.pumpAndSettle();
    expect(controller.text, '012345');
    await tester.tap(cell(2));
    await tester.pump();
    expect(controller.selection,
        const TextSelection(baseOffset: 2, extentOffset: 3));
    tester.testTextInput.updateEditingValue(
        controller.value.replaced(controller.selection, '9'));
    await tester.pump();
    expect(controller.text, '019345');
    await tester.tap(cell(5));
    await tester.pump();
    tester.testTextInput.updateEditingValue(
        controller.value.replaced(controller.selection, ''));
    await tester.pump();
    expect(controller.text, '01934');
    expect(tester.widget<FilledButton>(find.byType(FilledButton)).onPressed,
        isNull);
    expect(requests, hasLength(1));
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

  testWidgets('局域网设备发现抽屉支持扫描回填、空态重扫与 Web 提示', (tester) async {
    await openPage(tester);
    var calls = 0;
    await tester.pumpWidget(BlocProvider.value(
      value: bloc,
      child: MaterialApp(
        home: LoginPage(
          lanDiscoverySupported: true,
          lanScanner: ({Duration timeout = const Duration(seconds: 4)}) {
            calls += 1;
            if (calls == 1) {
              return Stream.value(const <LanNasDevice>[]);
            }
            return Stream.value(const [
              LanNasDevice(
                host: '192.168.1.20',
                name: 'HomeNAS',
                model: 'DS920+',
                version: 'DSM 7.2',
                httpPort: 5000,
                httpsPort: 5443,
                source: 'mDNS',
              ),
            ]);
          },
        ),
      ),
    ));

    await tester.ensureVisible(find.text('发现局域网内设备'));
    await tester.tap(find.text('发现局域网内设备'));
    await tester.pumpAndSettle();
    expect(find.text('未发现局域网内的群晖 NAS'), findsOneWidget);

    await tester.tap(find.text('重新扫描'));
    await tester.pumpAndSettle();
    expect(find.text('HomeNAS · DS920+'), findsOneWidget);
    expect(find.textContaining('192.168.1.20:5443'), findsOneWidget);

    await tester.tap(find.text('HomeNAS · DS920+'));
    await tester.pumpAndSettle();
    expect(find.text('192.168.1.20:5443'), findsOneWidget);

    // Web 环境提示
    await tester.pumpWidget(BlocProvider.value(
      value: bloc,
      child: const MaterialApp(
        home: LoginPage(lanDiscoverySupported: false),
      ),
    ));
    await tester.ensureVisible(find.text('发现局域网内设备'));
    await tester.tap(find.text('发现局域网内设备'));
    await tester.pumpAndSettle();
    expect(find.text('浏览器环境不支持局域网设备扫描'), findsOneWidget);
  });

  testWidgets('外观与语言抽屉可切换深浅主题及中英文', (tester) async {
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
    prefs = await SharedPreferences.getInstance();
    final themeBloc = ThemeBloc(prefs)..add(const ThemeStarted());
    final appPrefs = AppPreferences(prefs);
    addTearDown(themeBloc.close);
    addTearDown(appPrefs.close);
    final dio = Dio();
    bloc = AuthBloc(AuthRepository(SynologyApi(dio), prefs));
    addTearDown(bloc.close);

    await tester.pumpWidget(MultiBlocProvider(
      providers: [
        BlocProvider.value(value: bloc),
        BlocProvider.value(value: themeBloc),
        BlocProvider.value(value: appPrefs),
      ],
      child: BlocBuilder<ThemeBloc, ThemeState>(
        builder: (context, themeState) {
          final lang =
              context.select<AppPreferences, String>((p) => p.language);
          return MaterialApp(
            locale: Locale(lang),
            supportedLocales: const [Locale('zh'), Locale('en')],
            localizationsDelegates: const [
              NasLanguage(),
              ...GlobalMaterialLocalizations.delegates,
            ],
            theme: SynoTheme.lightTheme,
            darkTheme: SynoTheme.darkTheme,
            themeMode: themeState.themeMode,
            home: const LoginPage(),
          );
        },
      ),
    ));
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('外观与语言'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('深色'));
    await tester.pumpAndSettle();
    expect(themeBloc.state.themeMode, ThemeMode.dark);
    await tester.tap(find.text('English'));
    await tester.pumpAndSettle();
    expect(appPrefs.language, 'en');
    await tester.tap(find.text('Done'));
    await tester.pumpAndSettle();
    expect(find.text('Sign in'), findsOneWidget);
  });

  testWidgets('连接页面支持减少动态效果与退出登录回调', (tester) async {
    var cancelled = false;
    await tester.pumpWidget(MaterialApp(
      home: MediaQuery(
        data: const MediaQueryData(disableAnimations: true),
        child: AuthConnectingScreen(
          username: 'alex',
          target: 'DS920+',
          subtitle: '正在校验会话',
          onCancel: () => cancelled = true,
        ),
      ),
    ));
    await tester.pumpAndSettle();
    expect(find.text('正在连接...'), findsOneWidget);
    expect(find.text('alex'), findsOneWidget);
    expect(find.text('DS920+'), findsOneWidget);
    await tester.tap(find.text('退出登录'));
    expect(cancelled, isTrue);
  });

  testWidgets('历史登录页展示独立卡片、单字母头像与操作菜单，无溢出', (tester) async {
    await openPage(tester);
    await LoginHistoryRepository(prefs).addHistory(LoginHistory(
      server: 'https://nas.example:5001',
      username: 'alex',
      password: 'sample',
      useHttps: true,
      loginTime: DateTime.now(),
    ));
    for (final width in [320.0, 390.0, 800.0]) {
      tester.view.physicalSize = Size(width, 780);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      for (final theme in [SynoTheme.lightTheme, SynoTheme.darkTheme]) {
        await tester.pumpWidget(BlocProvider.value(
          value: bloc,
          child: MaterialApp(
            key: ValueKey('login-$width-${theme.brightness}'),
            theme: theme,
            home: const LoginPage(lanDiscoverySupported: true),
          ),
        ));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        await tester.tap(find.byTooltip('历史账号'));
        await tester.pumpAndSettle();
        expect(find.text('A'), findsOneWidget);
        expect(find.text('alex'), findsOneWidget);
        expect(tester.takeException(), isNull);
        await tester.tap(find.byType(BackButton));
        await tester.pumpAndSettle();
      }
    }

    // OTP 页面窄宽深浅主题检查
    for (final width in [320.0, 390.0, 800.0]) {
      tester.view.physicalSize = Size(width, 780);
      for (final theme in [SynoTheme.lightTheme, SynoTheme.darkTheme]) {
        await tester.pumpWidget(BlocProvider.value(
          value: bloc,
          child: MaterialApp(
            key: ValueKey('otp-$width-${theme.brightness}'),
            theme: theme,
            home: const OtpPage(
              challenge: AuthRequiresOtp(
                token: 't',
                otpTypes: ['otp'],
                rememberPassword: true,
              ),
            ),
          ),
        ));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      }
    }
  });
}
