import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:my_synology_app/app/themes/app_theme.dart';
import 'package:my_synology_app/core/auth/bloc/auth_bloc.dart';
import 'package:my_synology_app/core/auth/repositories/auth_repository.dart';
import 'package:my_synology_app/features/notes/notes_page.dart';
import 'package:my_synology_app/shared/widgets/glass_lens.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../core/notes/fixture.dart';
import 'notes_page_test.dart' show Files, Session;

Future<void> openDrawer(WidgetTester tester, bool dark) async {
  SharedPreferences.setMockInitialValues({});
  final session = Session();
  addTearDown(session.close);
  final fixture = StationFixture()
    ..reply = (key, _) => key == 'Notebook.list'
        ? {
            'notebooks': [
              {'object_id': 'book', 'title': '随手记'},
              {'object_id': 'read', 'title': '读书摘录', 'stack': '学习与阅读'}
            ]
          }
        : null;
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = const Size(390, 844);
  addTearDown(tester.view.reset);
  await tester.pumpWidget(MultiRepositoryProvider(
      providers: [
        RepositoryProvider.value(value: fixture.api),
        RepositoryProvider<AuthRepository>.value(value: Files()),
        RepositoryProvider<AuthBloc>.value(value: session)
      ],
      child: MaterialApp(
          theme: dark ? SynoTheme.darkTheme : SynoTheme.lightTheme,
          home: Builder(
              builder: (context) => TextButton(
                  onPressed: () => Navigator.push(context,
                      MaterialPageRoute(builder: (_) => const NotesPage())),
                  child: const Text('NAS'))))));
  await tester.tap(find.text('NAS'));
  await tester.pumpAndSettle();
  await tester.tap(find.byTooltip('菜单'));
  await tester.pumpAndSettle();
}

void main() {
  for (final dark in [false, true]) {
    testWidgets('drawer layout and exit in ${dark ? 'dark' : 'light'} mode',
        (tester) async {
      await openDrawer(tester, dark);
      Finder inside(Finder child) =>
          find.descendant(of: find.byType(Drawer), matching: child);
      expect(inside(find.byType(Divider)), findsNothing);
      expect(inside(find.byType(GlassLens)), findsOneWidget);
      expect(inside(find.text('记事本')), findsOneWidget);
      expect(inside(find.text('整理')), findsOneWidget);
      final rows = inside(find.byType(ListTile));
      final left = tester.getTopLeft(inside(find.text('全部便签'))).dx;
      for (final row in rows.evaluate()) {
        final tile = row.widget as ListTile;
        expect(row.size!.height, greaterThanOrEqualTo(48));
        expect((tile.leading! as Icon).size, 20);
        expect(tester.getTopLeft(find.byWidget(tile.title!)).dx, left);
      }
      for (final name in ['学习与阅读', '标签', '智能记事本']) {
        await tester.tap(inside(find.text(name)));
        await tester.pumpAndSettle();
        expect(
            inside(find.text(switch (name) {
              '标签' => '无标签',
              '智能记事本' => '新建智能记事本',
              _ => '读书摘录',
            })),
            findsOneWidget);
        await tester.tap(inside(find.text(name)));
        await tester.pumpAndSettle();
      }
      await tester.tap(find.text('返回 NAS'));
      await tester.pumpAndSettle();
      expect(find.byType(Drawer, skipOffstage: false), findsNothing);
      expect(find.byType(NotesPage, skipOffstage: false), findsNothing);
      expect(find.text('NAS'), findsOneWidget);
    });
  }
}
