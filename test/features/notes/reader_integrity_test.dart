import 'dart:convert';
import 'dart:typed_data';
import 'package:dio/dio.dart' show FormData;
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:my_synology_app/core/auth/bloc/auth_bloc.dart';
import 'package:my_synology_app/core/auth/repositories/auth_repository.dart';
import 'package:my_synology_app/features/notes/notes_page.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../core/notes/fixture.dart';
import 'notes_page_test.dart' show Files, Session;

class _Picker extends FilePicker {
  @override
  Future<FilePickerResult?> pickFiles(
          {String? dialogTitle,
          String? initialDirectory,
          FileType type = FileType.any,
          List<String>? allowedExtensions,
          Function(FilePickerStatus)? onFileLoading,
          bool allowCompression = false,
          int compressionQuality = 0,
          bool allowMultiple = false,
          bool withData = false,
          bool withReadStream = false,
          bool lockParentWindow = false,
          bool readSequential = false}) async =>
      FilePickerResult(
          [PlatformFile(name: 'a.png', size: 3, bytes: Uint8List(3))]);
}

void main() {
  late StationFixture f;
  Future<void> tap(WidgetTester t, Finder target) async {
    await t.tap(target.first);
    await t.pumpAndSettle();
  }

  Future<void> open(WidgetTester t) async {
    SharedPreferences.setMockInitialValues({});
    final session = Session();
    addTearDown(session.close);
    await t.pumpWidget(MultiRepositoryProvider(providers: [
      RepositoryProvider.value(value: f.api),
      RepositoryProvider<AuthRepository>.value(value: Files()),
      RepositoryProvider<AuthBloc>.value(value: session),
    ], child: const MaterialApp(home: NotesPage())));
    await t.pumpAndSettle();
    await tap(t, find.text('Alpha'));
  }

  setUp(() => f = StationFixture());

  testWidgets(
      'retry after image insertion failure only retries HTML, not upload',
      (t) async {
    FilePicker.platform = _Picker();
    await open(t);
    await tap(t, find.byTooltip('编辑'));
    await tap(t, find.byTooltip('图片'));
    String? ref;
    var inserts = 0;
    f.reply = (k, p) {
      if (k == 'Note.set' && f.requests.last.data is FormData) {
        final form = f.requests.last.data as FormData;
        ref = jsonDecode(Map.fromEntries(form.fields)['attachment']!)
            .first['ref'];
      } else if (k == 'Note.get' && ref != null) {
        return {
          ...f.note,
          'ver': 'uploaded',
          'attachment': {
            'key': {'type': 'image', 'ref': ref, 'name': 'a.png'}
          }
        };
      } else if (k == 'Note.set') {
        inserts++;
        if (inserts == 1) return 117;
        f.note['content'] = jsonDecode(p['content']);
      }
      return null;
    };
    await tap(t, find.byTooltip('保存'));
    await tap(t, find.byTooltip('保存'));
    expect(f.requests.where((r) => r.data is FormData), hasLength(1));
    expect(inserts, 2);
    expect(f.note['content'], startsWith('<p>Original</p><img '));
    expect(f.note['content'], contains('ref="$ref"'));
  });

  testWidgets('history cannot show the current body under a past revision',
      (t) async {
    f.reply = (k, p) => k == 'Note.Version.list'
        ? {
            'versions': [
              {'version': 'old', 'author': 'Alex'}
            ]
          }
        : null;
    await open(t);
    await tap(t, find.byTooltip('更多'));
    await tap(t, find.text('版本历史'));
    await tap(t, find.textContaining('Alex'));
    expect(find.textContaining('重试'), findsOneWidget);
    expect(find.textContaining('Original', findRichText: true), findsNothing);
  });

  testWidgets('removing an inline image preserves all other markup verbatim',
      (t) async {
    const before = '<TABLE class="layout"><tr><td>📝 &amp; ';
    const after = '<img ref="other"></td></tr></TABLE>';
    f.note['content'] = '$before<img ref="ref1" alt="a > b">$after';
    f.reply = (k, p) => k == 'Note.get'
        ? {
            ...f.note,
            'attachment': {
              'key': {'type': 'image', 'ref': 'ref1', 'name': 'photo.png'}
            }
          }
        : null;
    await open(t);
    await tap(t, find.byTooltip('编辑'));
    await tap(t, find.text('确定'));
    await tap(t, find.byTooltip('移除附件'));
    await tap(t, find.byTooltip('保存'));
    final set = f.requests.singleWhere((r) => r.data?['method'] == 'set').data;
    expect(set['content'], jsonEncode(before + after));
    expect(jsonDecode(set['attachment']), [
      {'action': 'delete', 'file_id': 'key'}
    ]);
  });

  testWidgets(
      'conflict copy preserves unchanged rich body and tags after retry',
      (t) async {
    const html = '<table><tr><td style="color:red">Rich</td></tr></table>';
    f.note['content'] = html;
    await open(t);
    await tap(t, find.byTooltip('编辑'));
    await tap(t, find.text('确定'));
    await t.enterText(find.byType(TextField).first, 'Copy');
    var failed = false;
    f.reply = (k, p) {
      if (k == 'Note.create') return {'object_id': 'copy'};
      if (k == 'Note.get') {
        return p['object_id'] == '"copy"'
            ? {...f.note, 'object_id': 'copy', 'content': '', 'title': 'Copy'}
            : {...f.note, 'ver': 'new'};
      }
      if (k == 'Note.set' && !failed) {
        failed = true;
        return 117;
      }
      return null;
    };
    await tap(t, find.byTooltip('保存'));
    await tap(t, find.text('另存为新便签'));
    await tap(t, find.byTooltip('保存'));
    final sets = f.requests.where((r) => r.data?['method'] == 'set');
    expect(sets, hasLength(2));
    for (final r in sets) {
      expect(r.data['object_id'], '"copy"');
      expect(r.data['content'], jsonEncode(html));
      expect(r.data['tag'], '["Work"]');
    }
  });
}
