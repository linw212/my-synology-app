import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:my_synology_app/core/api/synology_api.dart';
import 'package:my_synology_app/core/api/synology_photos_api.dart';
import 'package:my_synology_app/core/api/web_proxy_helper.dart';
import 'package:my_synology_app/core/auth/repositories/auth_repository.dart';
import 'package:my_synology_app/core/crypto/crypto_service.dart';
import 'package:my_synology_app/core/system/models/system_info.dart';
import 'package:my_synology_app/features/gallery/widgets/gallery_bottom_bar.dart';
import 'package:my_synology_app/main.dart';
import 'package:my_synology_app/shared/widgets/glass_dock.dart';
import 'package:my_synology_app/shared/widgets/glass_lens.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUpAll(CryptoService.init);
  test('温度读取仅接受有效读数，兼容字符串和备用字段', () {
    expect(
        SystemInfo.fromMap({'temperature': 0, 'sys_temp': '43 °C'}).temperature,
        43);
    expect(SystemInfo.fromMap({'temp': '41.5'}).temperature, 42);
    expect(SystemInfo.fromMap({'temperature': -1, 'temp': 999}).temperature, 0);
    expect(HardDiskInfo.fromMap({'temp': '0', 'temperature': '34'}).temperature,
        34);
  });

  testWidgets('窄屏上滚动卡片不采样背景，硬盘标注来源，多选操作可见且删除需要确认', (tester) async {
    tester.view.physicalSize = const Size(340, 755);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final writes = <String>[];
    final dio = Dio()
      ..interceptors.add(InterceptorsWrapper(onRequest: (r, h) {
        final uri = WebProxyHelper.isProxyUri(r.uri)
            ? Uri.parse(r.uri.queryParameters['url']!)
            : r.uri;
        final q = r.data ?? uri.queryParameters;
        if (q['method'] == 'set_favorite' || q['method'] == 'delete') {
          writes.add(q['method']);
        }
        h.resolve(Response(requestOptions: r, data: {
          'success': true,
          'data': {
            'sid': 'dummy',
            'model': 'Demo',
            'cpu': {'total': 11},
            'memory': {'total_real': 1024000, 'real_usage': 20},
            'interfaces': [],
            'network': [
              {'device': 'eth0', 'rx': 500}
            ],
            'volumes': [
              {
                'vol_path': '/volume1',
                'size': {'total': '7670000000000', 'used': '4030000000000'}
              }
            ],
            'disks': [
              {
                'id': 'sata1',
                'temp': 37,
                'model': 'A-VERY-LONG-DISK-NAME-123456789'
              },
              {'id': 'sata2', 'temp': 32}
            ],
            'list': [
              for (int i = 1; i <= 4; i++)
                {
                  'id': i,
                  'filename': 'demo$i.jpg',
                  'time': 1700000000,
                  'type': 'photo'
                }
            ]
          }
        }));
      }));
    final api = SynologyApi(dio);
    final auth = AuthRepository(api, prefs);
    await tester.runAsync(() => auth.login(
        server: 'http://127.0.0.1:1', username: 'local', password: 'demo'));
    await tester.pumpWidget(SynologyApp(
        prefs: prefs,
        authRepo: auth,
        api: api,
        photosApi: SynologyPhotosApi(dio)));
    Future<void> settle() async {
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 420));
      await tester.pump(const Duration(milliseconds: 420));
    }

    Future<void> tap(String label) async {
      await tester.tap(find.text(label).last);
      await settle();
    }

    await settle();
    expect(find.text('硬盘最高温度'), findsOneWidget);
    expect(find.text('37 °C'), findsOneWidget);
    expect(find.text('DSM '), findsNothing);
    final scroll = find.ancestor(
        of: find.text('硬盘最高温度'), matching: find.byType(Scrollable));
    expect(scroll, findsWidgets);
    expect(find.descendant(of: scroll, matching: find.byType(GlassLens)),
        findsNothing);
    expect(
        find.descendant(
            of: find.byType(GlassDock), matching: find.byType(GlassLens)),
        findsOneWidget);
    await tap('设置');
    await tap('存储管理');
    expect(find.textContaining('7.67 TB'), findsOneWidget);
    expect(find.text('硬盘状态'), findsOneWidget);
    await tester.binding.handlePopRoute();
    await settle();
    await tester.binding.handlePopRoute();
    await settle();
    await tap('图库');
    expect(find.byType(GlassDock), findsNothing);
    expect(find.byType(GalleryBottomBar), findsOneWidget);
    expect(
        find.descendant(
            of: find.byType(GalleryBottomBar),
            matching: find.byType(GlassLens)),
        findsWidgets);
    await tester.longPress(find.byKey(const ValueKey('media-1')));
    await settle();
    expect(find.byType(GlassDock), findsNothing);
    expect(find.byType(GalleryBottomBar), findsNothing);
    for (final label in ['下载', '删除', '添加相册', '收藏']) {
      expect(find.text(label).hitTestable(), findsOneWidget);
    }
    await tap('全选');
    expect(find.text('已选择 4 项'), findsOneWidget);
    await tap('删除');
    expect(find.text('删除选中的 4 项？'), findsOneWidget);
    await tap('取消');
    expect(writes, isEmpty);
    await tap('收藏');
    expect(writes, List.filled(4, 'set_favorite'));
    expect(find.byType(GalleryBottomBar), findsOneWidget);
    expect(find.byType(GlassDock), findsNothing);
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
