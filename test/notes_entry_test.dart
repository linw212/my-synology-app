import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:my_synology_app/app/l10n.dart';
import 'package:my_synology_app/core/api/synology_api.dart';
import 'package:my_synology_app/core/api/synology_photos_api.dart';
import 'package:my_synology_app/core/auth/bloc/auth_bloc.dart';
import 'package:my_synology_app/core/auth/repositories/auth_repository.dart';
import 'package:my_synology_app/core/crypto/crypto_service.dart';
import 'package:my_synology_app/features/dashboard/home_layout.dart';
import 'package:my_synology_app/features/dashboard/pages/dashboard_page.dart';
import 'package:my_synology_app/features/notes/notes_page.dart';
import 'package:my_synology_app/main.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUpAll(CryptoService.init);

  test('notes is a configurable shortcut only', () {
    final layout = HomeLayout(['notes'], ['notes']);
    expect(layout.quick, ['notes']);
    expect(layout.dock, ['home', 'files', 'cinema', 'photos', 'music']);
    expect(quickApps['notes']?.$1, Icons.sticky_note_2_rounded);
  });

  for (final language in ['zh', 'en']) {
    testWidgets('notes label in $language', (tester) async {
      await tester.pumpWidget(MaterialApp(
        locale: Locale(language),
        supportedLocales: const [Locale('zh'), Locale('en')],
        localizationsDelegates: const [
          NasLanguage(),
          ...GlobalMaterialLocalizations.delegates
        ],
        home: Builder(builder: (context) => Text(appLabel(context, 'notes'))),
      ));
      expect(
          find.text(language == 'zh' ? '便签' : 'Note Station'), findsOneWidget);
    });
  }

  for (final entry in ['快捷区', '抽屉', '设置', '套件中心']) {
    testWidgets(
        '$entry opens notes with authenticated context and returns home',
        (tester) async {
      SharedPreferences.setMockInitialValues({});
      FlutterSecureStorage.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final dio = Dio()
        ..interceptors.add(InterceptorsWrapper(onRequest: (r, handler) {
          handler.resolve(Response(requestOptions: r, data: {
            'success': true,
            'data': {
              'sid': 'placeholder',
              'model': 'Test NAS',
              'SYNO.Core.Package': {'path': 'entry.cgi', 'maxVersion': 1},
              'packages': [
                {
                  'id': 'NoteStation',
                  'name': 'Note Station',
                  'status': 'running'
                }
              ],
              'list': [],
              'tasks': [],
              'volumes': [],
              'disks': [],
            }
          }));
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

      Future<void> tap(Finder item) async {
        expect(item, findsOneWidget);
        await tester.ensureVisible(item);
        await settle();
        await tester.tap(item);
        await settle();
      }

      await settle();
      final home = tester.element(find.byType(DashboardPage));
      if (entry == '快捷区') {
        await home.read<HomeLayoutCubit>().save(['notes'], defaultDock);
        await settle();
      } else if (entry == '抽屉') {
        await tap(find.byTooltip('我的'));
      } else {
        await tap(find.text('设置'));
        if (entry == '套件中心') {
          await tap(find.text('套件中心'));
          await tap(find.text('Note Station').last);
        }
      }
      await tap(find.text(entry == '套件中心' ? '打开' : '便签').last);
      final page = tester.element(find.byType(NotesPage));
      expect(page.read<SynologyApi>(), same(api));
      expect(page.read<AuthBloc>().state, isA<Authenticated>());
      Navigator.of(page).pop();
      await settle();
      expect(find.byType(DashboardPage), findsOneWidget);
      expect(find.byType(HomeDock), findsOneWidget);
      expect(find.byType(Drawer), findsNothing);
      await tester.pumpWidget(const SizedBox.shrink());
    });
  }
}
