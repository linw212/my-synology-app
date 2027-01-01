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

Future<void> openNotes(WidgetTester tester, bool dark) async {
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
}

void checkBlur(WidgetTester tester) {
  final filters = find.descendant(
      of: find.byType(GlassLens), matching: find.byType(BackdropFilter));
  expect(filters, findsWidgets);
  for (final element in filters.evaluate()) {
    final clip = element.findAncestorWidgetOfExactType<ClipRRect>();
    expect(clip, isNotNull, reason: 'Blur must be clipped to its control');
    expect(clip!.clipBehavior, isNot(Clip.none));
    expect(tester.getRect(find.byWidget(clip)),
        tester.getRect(find.byWidget(element.widget)));
  }
}

void main() {
  for (final dark in [false, true]) {
    testWidgets('loaded list keeps blur local, dark=$dark', (tester) async {
      await openNotes(tester, dark);
      expect(find.byTooltip('更多新建'), findsOneWidget);
      checkBlur(tester);
      await tester.longPress(find.text('Alpha'));
      await tester.pumpAndSettle();
      checkBlur(tester);
    });
    testWidgets('reader and editor retain list background, dark=$dark',
        (tester) async {
      await openNotes(tester, dark);
      final background =
          tester.widget<Scaffold>(find.byType(Scaffold).last).backgroundColor!;
      expect(background.a, 1);
      await tester.tap(find.text('Alpha'));
      await tester.pumpAndSettle();
      for (final label in ['随手记', '#Work']) {
        final chip =
            find.ancestor(of: find.text(label), matching: find.byType(RawChip));
        expect(tester.widget<RawChip>(chip).isEnabled, isTrue,
            reason: 'Read-only metadata must not use disabled opacity');
      }
      for (final editing in [false, true]) {
        if (editing) {
          await tester.tap(find.byTooltip('编辑'));
          await tester.pumpAndSettle();
        }
        expect(
            tester.widget<Scaffold>(find.byType(Scaffold).last).backgroundColor,
            background);
        checkBlur(tester);
      }
    });
    testWidgets('drawer layout and exit in ${dark ? 'dark' : 'light'} mode',
        (tester) async {
      await openNotes(tester, dark);
      await tester.tap(find.byTooltip('菜单'));
      await tester.pumpAndSettle();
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
