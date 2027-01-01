import 'package:dio/dio.dart';
import 'package:my_synology_app/features/auth/pages/login_history_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:my_synology_app/core/api/synology_api.dart';
import 'package:my_synology_app/core/api/synology_photos_api.dart';
import 'package:my_synology_app/core/api/web_proxy_helper.dart';
import 'package:my_synology_app/core/auth/repositories/auth_repository.dart';
import 'package:my_synology_app/core/crypto/crypto_service.dart';
import 'package:my_synology_app/main.dart';
import 'package:my_synology_app/features/music/pages/music_page.dart';
import 'package:my_synology_app/features/cinema/page.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUpAll(CryptoService.init);
  for (final appearance in Brightness.values) {
    testWidgets('窄屏全流程 · ${appearance.name} · 恢复登录、进入各模块、切换语言及退出',
        (tester) async {
      tester.platformDispatcher.platformBrightnessTestValue = appearance;
      addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
      tester.view.physicalSize = const Size(360, 780);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      SharedPreferences.setMockInitialValues({});
      FlutterSecureStorage.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      var controls = 0;
      var dockerReads = 0;
      var running = true;
      final dio = Dio()
        ..interceptors.add(InterceptorsWrapper(onRequest: (r, handler) {
          final uri = WebProxyHelper.isProxyUri(r.uri)
              ? Uri.parse(r.uri.queryParameters['url']!)
              : r.uri;
          final query = r.data ?? uri.queryParameters;
          final data = <String, dynamic>{
            'sid': 'placeholder',
            'model': 'Test NAS',
            'temperature': 31,
            'version_string': 'DSM 7',
            'ram_size': 1024,
            'memory': {
              'total_real': 1048576,
              'real_usage': 35,
              'total_swap': 10240,
              'avail_swap': 5000
            },
            'cpu': {'system_load': 16},
            'network': [
              {'rx': 1000000, 'tx': 100000}
            ],
            'volumes': [
              {
                'name': 'vol1',
                'size': {'total': '100000000000', 'used': '20000000000'}
              }
            ],
            'disks': [
              {
                'id': 'disk1',
                'model': 'Example',
                'status': 'normal',
                'temp': 36
              }
            ],
            'tasks': [
              {
                'id': '1',
                'title': 'a_very_long_filename_download_to_disk_client.zip',
                'status': 'downloading',
                'size': '9999999999',
                'additional': {
                  'transfer': {
                    'speed_download': 22222222,
                    'speed_upload': 12345678,
                    'size_downloaded': 10987654
                  }
                }
              },
              {'id': '2', 'title': 'failed.zip', 'status': 'error'}
            ],
            'list': [],
            'shares': [
              {'name': 'home', 'path': '/home'}
            ],
            'total': 1,
            'files': [
              {'name': 'test.txt', 'path': '/home/test.txt', 'isdir': false}
            ]
          };
          if (query['api'] == 'SYNO.API.Info') {
            for (final name in [
              'SYNO.Core.Package',
              'SYNO.Docker.Container',
              'SYNO.Core.Package.Control'
            ]) {
              data[name] = {'path': 'entry.cgi', 'maxVersion': 1};
            }
          }
          if (query['api'] == 'SYNO.Docker.Container') {
            expect(query['method'], 'list');
            dockerReads++;
            data['containers'] = [
              {'id': 'demo-1', 'name': 'demo-container', 'status': 'running'}
            ];
          }
          if (query['api'] == 'SYNO.Core.Package') {
            data['packages'] = [
              {
                'id': 'ContainerManager',
                'name': 'Container Manager',
                'status': 'running'
              },
              {
                'id': 'Sample',
                'name': 'Sample Server',
                'version': '2.1',
                'additional': {
                  'status': running ? 'running' : 'stopped',
                  'startable': true
                }
              },
              {
                'id': 'Other',
                'name': 'Read Only',
                'status': 'stopped',
                'startable': false
              }
            ];
          }
          if (query['api'] == 'SYNO.Core.Package.Control') {
            controls++;
            running = query['method'] == 'start';
          }
          if (query['method'] == 'logout') data.clear();
          handler.resolve(Response(
              requestOptions: r, data: {'success': true, 'data': data}));
        }));
      final api = SynologyApi(dio);
      final auth = AuthRepository(api, prefs);
      await tester.runAsync(() => auth.login(
          server: 'test.invalid', username: 'demo', password: 'demo'));
      await tester.pumpWidget(SynologyApp(
          prefs: prefs,
          authRepo: auth,
          api: api,
          photosApi: SynologyPhotosApi(dio)));
      Future<void> settle() async {
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 450));
        await tester.pump(const Duration(milliseconds: 350));
      }

      Future<void> tap(String label) async {
        final item = find.text(label).last;
        await tester.ensureVisible(item);
        await settle();
        await tester.tap(item);
        await settle();
      }

      void checkTheme(String label) {
        expect(Theme.of(tester.element(find.text(label).last)).brightness,
            appearance,
            reason: label);
      }

      await settle();
      checkTheme('系统监控');
      final avatar = find.byTooltip('我的');
      expect(tester.getCenter(avatar).dx, lessThan(90));
      await tester.tap(avatar);
      await settle();
      expect(tester.getSize(find.byType(Drawer)).width, closeTo(360 * .83, 1));
      expect(find.text('切换账号'), findsOneWidget);
      checkTheme('安全设置');
      await tester.tapAt(const Offset(340, 300));
      await settle();
      expect(find.byType(Drawer), findsNothing);
      await tester.dragFrom(const Offset(2, 300), const Offset(285, 0));
      await settle();
      expect(find.byType(Drawer), findsOneWidget);
      await tap('退出登录');
      await tap('取消');
      expect(find.byType(Drawer), findsNothing);
      await tester.tap(avatar);
      await settle();
      await tap('切换账号');
      expect(find.byType(LoginHistoryPage), findsOneWidget);
      await tester.binding.handlePopRoute();
      await settle();
      expect(find.byType(Drawer), findsNothing);
      tester.view.physicalSize = const Size(320, 600);
      await settle();
      await tester.tap(avatar);
      await settle();
      await tester.ensureVisible(find.text('退出登录'));
      await settle();
      expect(find.text('退出登录').hitTestable(), findsOneWidget);
      await tester.dragFrom(const Offset(245, 320), const Offset(-235, 0));
      await settle();
      expect(find.byType(Drawer), findsNothing);
      tester.view.physicalSize = const Size(360, 780);
      await settle();
      await tap('音乐');
      expect(find.byType(MusicPage), findsOneWidget);
      expect(find.byTooltip('音乐首页'), findsOneWidget);
      expect(find.byTooltip('音乐库'), findsOneWidget);
      expect(find.text('漫游'), findsOneWidget);
      await tester.binding.handlePopRoute();
      await settle();
      expect(find.byType(MiniPlayer), findsNothing);
      await tap('影视');
      expect(find.byType(CinemaPage), findsOneWidget);
      expect(find.byType(MiniPlayer), findsNothing);
      await tester.binding.handlePopRoute();
      await settle();
      expect(find.byType(MiniPlayer), findsNothing);
      await tap('系统监控');
      checkTheme('历史趋势');
      expect(find.text('历史趋势'), findsOneWidget);
      await tester.tap(find.byType(BackButton));
      await settle();
      await tap('文件管理');
      await tap('home');
      expect(find.text('test.txt'), findsOneWidget);
      checkTheme('test.txt');
      // 文件可直接打开操作菜单，系统返回先退出菜单、再返回上一级。
      await tap('test.txt');
      expect(find.text('重命名'), findsOneWidget);
      checkTheme('重命名');
      await tester.binding.handlePopRoute();
      await settle();
      await tester.binding.handlePopRoute();
      await settle();
      expect(find.text('test.txt'), findsNothing);
      expect(find.text('home'), findsOneWidget);
      await tap('图库');
      await tap('合集');
      expect(find.text('相册'), findsOneWidget);
      await tester.binding.handlePopRoute();
      await settle();
      expect(find.text('暂无照片'), findsOneWidget);
      checkTheme('暂无照片');
      await tester.tap(find.byType(BackButton));
      await settle();
      await tap('下载管理');
      await tap('失败');
      expect(find.text('failed.zip'), findsOneWidget);
      checkTheme('failed.zip');
      await tester.tap(find.byTooltip('新建').last);
      await settle();
      checkTheme('新建下载');
      await tester.binding.handlePopRoute();
      await settle();
      await tester.tap(find.byType(BackButton));
      await settle();
      await tester.tap(avatar);
      await settle();
      await tap('设置');
      const version =
          String.fromEnvironment('APP_VERSION', defaultValue: '1.3.0');
      expect(find.text('版本 $version'), findsOneWidget);
      expect(dockerReads, 0);
      await tap('Docker');
      expect(find.text('demo-container'), findsOneWidget);
      expect(dockerReads, 1);
      await tester.binding.handlePopRoute();
      await settle();
      await tap('套件中心');
      checkTheme('Sample Server');
      // 从套件中心打开 Container Manager 直达 Docker，返回时不重复入栈。
      await tap('Container Manager');
      await tap('打开');
      expect(find.text('demo-container'), findsOneWidget);
      final readsBeforeBack = dockerReads;
      await tester.binding.handlePopRoute();
      await settle();
      expect(find.text('套件中心'), findsOneWidget);
      expect(readsBeforeBack, greaterThanOrEqualTo(2));
      await tester.tap(find.text('已停止').first);
      await settle();
      expect(find.text('Sample Server'), findsNothing);
      await tap('Read Only');
      expect(find.text('此套件未声明可启停，仅可查看'), findsOneWidget);
      expect(find.text('启动套件'), findsNothing);
      await tester.binding.handlePopRoute();
      await settle();
      await tap('全部');
      await tester.tap(find.byTooltip('搜索'));
      await settle();
      await tester.enterText(find.byType(TextField).last, 'sample');
      await settle();
      expect(find.text('Read Only'), findsNothing);
      await tap('Sample Server');
      await tap('停止套件');
      await tap('取消');
      expect(controls, 0);
      await tap('Sample Server');
      await tap('停止套件');
      await tap('停止');
      expect(controls, 1);
      expect(find.text('套件已停止'), findsOneWidget);
      await tap('Sample Server');
      await tap('启动套件');
      await tap('启动');
      expect(controls, 2);
      expect(find.text('套件已启动'), findsOneWidget);
      await tester.binding.handlePopRoute();
      await settle();
      for (final (entry, title) in [
        ('关于', '集成的群晖服务'),
        ('通知设置', '下载完成与失败'),
        ('安全设置', '闲置后自动退出'),
        ('存储管理', '硬盘状态')
      ]) {
        await tap(entry);
        checkTheme(title);
        if (entry == '关于') expect(find.text('版本 $version'), findsOneWidget);
        await tester.binding.handlePopRoute();
        await settle();
      }
      checkTheme('主题');
      await tap('主题');
      await tap('深色模式');
      await settle();
      expect(Theme.of(tester.element(find.text('我的').last)).brightness,
          Brightness.dark);
      await tap('主题');
      await tap('浅色模式');
      await settle();
      expect(Theme.of(tester.element(find.text('我的').last)).brightness,
          Brightness.light);
      expect(prefs.getInt('theme_mode'), ThemeMode.light.index);
      await tap('主题');
      await tap('跟随系统');
      checkTheme('主题');
      expect(prefs.getInt('theme_mode'), ThemeMode.system.index);
      await tap('网络设置');
      expect(find.text('请求超时'), findsOneWidget);
      await tester.tap(find.byType(BackButton));
      await settle();
      await tap('语言');
      await tap('English');
      expect(prefs.getString('language'), 'en');
      expect(find.text('Security'), findsOneWidget);
      await tap('Security');
      expect(find.text('Sign out when idle'), findsOneWidget);
      await tester.tap(find.byType(BackButton));
      await settle();
      await tap('Sign out');
      await tap('Sign out');
      expect(find.text('Sign in'), findsOneWidget);
      expect(auth.sessionId, isNull);
      checkTheme('Sign in');
      // 未登录时，直接打开功能路由也必须经过认证容器。
      Navigator.of(tester.element(find.text('Sign in'))).pushNamed('/files');
      await settle();
      expect(find.text('Sign in'), findsOneWidget);
      expect(find.text('test.txt'), findsNothing);
      await tester.pumpWidget(const SizedBox.shrink());
    });
  }
}
