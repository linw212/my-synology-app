import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:my_synology_app/core/auth/bloc/auth_bloc.dart';
import 'package:my_synology_app/app/l10n.dart';
import 'package:my_synology_app/core/auth/models/user.dart';
import 'package:my_synology_app/core/auth/repositories/auth_repository.dart';
import 'package:my_synology_app/features/notes/notes_page.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../core/notes/fixture.dart';

class Files extends Fake implements AuthRepository {
  @override
  String get server => 'https://example.invalid';
  @override
  String get sessionId => 'sid';
}

class Session extends Cubit<AuthState> implements AuthBloc {
  Session()
      : super(const Authenticated(
            user:
                User(id: '1', username: 'tester', server: 'example.invalid')));
  void logout() => emit(const Unauthenticated());
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  late StationFixture f;
  late Session session;
  Future<void> start(WidgetTester t,
      {bool narrow = false, bool english = false}) async {
    SharedPreferences.setMockInitialValues({});
    f = StationFixture();
    session = Session();
    addTearDown(session.close);
    if (narrow) {
      await t.binding.setSurfaceSize(const Size(320, 650));
      addTearDown(() => t.binding.setSurfaceSize(null));
    }
    await t.pumpWidget(MultiRepositoryProvider(
        providers: [
          RepositoryProvider.value(value: f.api),
          RepositoryProvider<AuthRepository>.value(value: Files()),
          RepositoryProvider<AuthBloc>.value(value: session)
        ],
        child: MaterialApp(
            localizationsDelegates: english ? const [NasLanguage()] : null,
            theme: narrow ? ThemeData.dark() : ThemeData.light(),
            builder: (context, child) => MediaQuery(
                data: MediaQuery.of(context).copyWith(
                    textScaler: TextScaler.linear(narrow ? 1.7 : 1),
                    disableAnimations: narrow,
                    highContrast: narrow),
                child: child!),
            home: Builder(
                builder: (context) => TextButton(
                    onPressed: () => Navigator.push(context,
                        MaterialPageRoute(builder: (_) => const NotesPage())),
                    child: const Text('NAS'))))));
    await t.tap(find.text('NAS'));
    await t.pumpAndSettle();
    expect(find.text('Alpha'), findsOneWidget);
  }

  Future<void> tap(WidgetTester t, Finder target) async {
    await t.tap(target.first);
    await t.pumpAndSettle();
  }

  testWidgets(
      'narrow dark blank draft leaves previous note behind and logout clears',
      (t) async {
    await start(t, narrow: true);
    await tap(t, find.text('点击新建便签'));
    expect(find.text('Alpha'), findsNothing);
    expect(
        t
            .widget<TextField>(find.byKey(const Key('note-body')))
            .controller!
            .text,
        isEmpty);
    await t.enterText(find.byKey(const Key('note-body')), 'private');
    session.logout();
    await t.pumpAndSettle();
    expect(find.text('private'), findsNothing);
    expect(find.text('NAS'), findsOneWidget);
  });
  testWidgets('read first, conflict retains draft', (t) async {
    await start(t);
    await tap(t, find.text('Alpha'));
    expect(find.byKey(const Key('note-body')), findsNothing);
    await tap(t, find.byTooltip('编辑'));
    await t.enterText(find.byKey(const Key('note-body')), 'draft');
    f.reply =
        (key, p) => key == 'Note.get' ? {...f.note, 'ver': 'changed'} : null;
    await tap(t, find.byTooltip('保存'));
    expect(find.text('另存为新便签'), findsOneWidget);
    expect(find.text('draft'), findsOneWidget);
  });
  testWidgets('drawer filters by reverse tag', (t) async {
    await start(t);
    await tap(t, find.byTooltip('菜单'));
    await t.ensureVisible(find.text('标签'));
    await tap(t, find.text('标签'));
    await t.ensureVisible(find.text('无标签'));
    await tap(t, find.text('无标签'));
    expect(find.text('Alpha'), findsNothing);
  });
  testWidgets('narrow settings and task page navigate back to NAS', (t) async {
    await start(t, narrow: true);
    await tap(t, find.byTooltip('列表设置'));
    await tap(t, find.text('紧凑视图'));
    await t.ensureVisible(find.text('确定'));
    await tap(t, find.text('确定'));
    await tap(t, find.byTooltip('待办'));
    expect(find.text('所有任务'), findsOneWidget);
    await tap(t, find.byTooltip('菜单'));
    await t.ensureVisible(find.text('返回 NAS'));
    await tap(t, find.text('返回 NAS'));
    expect(find.text('NAS'), findsOneWidget);
  });
  testWidgets('search matches within page and complex body requires consent',
      (t) async {
    await start(t);
    f.note['content'] = '<table><tr><td>abc abc</td></tr></table>';
    await tap(t, find.text('Alpha'));
    await tap(t, find.byTooltip('页内查找'));
    await t.enterText(find.byType(TextField), 'abc');
    await t.pumpAndSettle();
    expect(find.text('1/2'), findsOneWidget);
    await tap(t, find.byTooltip('下一个'));
    expect(find.text('2/2'), findsOneWidget);
    await tap(t, find.byTooltip('编辑'));
    expect(find.text('轻量编辑可能简化网页端排版'), findsOneWidget);
    await tap(t, find.text('取消'));
    expect(find.byKey(const Key('note-body')), findsNothing);
  });
  testWidgets('denied detail closes module and cancels requests', (t) async {
    await start(t);
    f.reply = (k, p) => k == 'Note.get' ? 105 : null;
    await tap(t, find.text('Alpha'));
    expect(find.text('NAS'), findsOneWidget);
    expect(f.requests.last.cancelToken!.isCancelled, true);
  });
  testWidgets('new note creates once, retries failed content and keeps draft',
      (t) async {
    await start(t);
    await tap(t, find.text('点击新建便签'));
    await t.enterText(find.byKey(const Key('note-body')), 'unsaved');
    f.reply = (k, p) => k == 'Note.set' ? 117 : null;
    await tap(t, find.byTooltip('保存'));
    expect(find.text('unsaved'), findsOneWidget);
    f.reply = (k, p) {
      if (k == 'Note.set') {
        expect(p['content'], '"<p>unsaved</p>"');
        f.note['content'] = '<p>unsaved</p>';
      }
      return null;
    };
    await tap(t, find.byTooltip('保存'));
    expect(find.byTooltip('编辑'), findsOneWidget);
    expect(
        f.requests.where((r) => r.data?['method'] == 'create'), hasLength(1));
  });
  testWidgets('editor must not silently lose layout by editing title alone',
      (t) async {
    await start(t);
    f.note['content'] = '<table><tr><td>Keep me</td></tr></table>';
    await tap(t, find.text('Alpha'));
    await tap(t, find.byTooltip('编辑'));
    await tap(t, find.text('确定'));
    await t.enterText(find.byType(TextField).first, 'Updated');
    await tap(t, find.byTooltip('保存'));
    final p = f.requests.firstWhere((r) => r.data?['method'] == 'set').data;
    expect(p.containsKey('content'), false);
    expect(p['title'], '"Updated"');
  });
  testWidgets('linked task refresh uses filter and toggles only its ID',
      (t) async {
    await start(t);
    f.reply = (k, p) => k == 'Todo.list' && p['filter'] != null
        ? {
            'total': 1,
            'todos': [
              {'object_id': 't', 'title': 'linked', 'note_id': 'n'}
            ]
          }
        : null;
    await tap(t, find.text('Alpha'));
    await tap(t, find.byTooltip('关联待办'));
    expect(find.text('linked'), findsOneWidget);
    await tap(t, find.byType(Checkbox));
    final p = f.requests.firstWhere((r) => r.data?['method'] == 'set').data;
    expect(p['object_id'], '["t"]');
    expect(p['done'], 'true');
  });
  testWidgets(
      'attachment preview displays plain text locally and never opens URLs',
      (t) async {
    await start(t);
    f.reply = (k, p) => switch (k) {
          'Note.get' => {
              ...f.note,
              'attachment': {
                'file': {'name': 'read.txt', 'type': 'binary', 'size': 5}
              }
            },
          'Note.download' => 'Hello'.codeUnits,
          _ => null
        };
    await tap(t, find.text('Alpha'));
    await tap(t, find.byTooltip('预览'));
    expect(find.text('Hello'), findsOneWidget);
    expect(f.requests.every((r) => r.uri.host == 'example.invalid'), true);
  });
  testWidgets('English narrow preferences store only three scoped settings',
      (t) async {
    await start(t, narrow: true, english: true);
    await tap(t, find.byTooltip('Menu'));
    await tap(t, find.byTooltip('More'));
    await tap(t, find.text('Preferences'));
    await tap(t, find.text('Large'));
    await t.ensureVisible(find.text('OK'));
    await tap(t, find.text('OK'));
    final p = await SharedPreferences.getInstance();
    expect(p.getKeys(), hasLength(3));
    expect(
        p
            .getKeys()
            .every((k) => k.startsWith('notes.') && !k.contains('tester')),
        true);
  });
  testWidgets('history snapshot is read-only', (t) async {
    await start(t);
    f.reply = (k, p) => k == 'Note.Version.list'
        ? {
            'total': 1,
            'versions': [
              {'version': 'old', 'author': 'Ann'}
            ]
          }
        : null;
    await tap(t, find.text('Alpha'));
    await tap(t, find.byTooltip('更多'));
    await tap(t, find.text('版本历史'));
    await tap(t, find.textContaining('Ann'));
    expect(find.text('历史版本 · 只读'), findsOneWidget);
    expect(find.byTooltip('编辑'), findsNothing);
    expect(f.requests.last.data['ver'], '"old"');
  });
  testWidgets('batch failure offers retry', (t) async {
    await start(t);
    await t.longPress(find.text('Alpha'));
    await t.pumpAndSettle();
    f.reply = (k, p) => k == 'Shortcut.set' ? 117 : null;
    await tap(t, find.byTooltip('收藏'));
    expect(find.text('重试失败项'), findsOneWidget);
  });
}
