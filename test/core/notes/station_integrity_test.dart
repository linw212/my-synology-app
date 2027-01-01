import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:my_synology_app/core/notes/notes_cubit.dart';
import 'fixture.dart';

void main() {
  late StationFixture f;
  late NotesCubit c;
  setUp(() async {
    f = StationFixture();
    c = NotesCubit(f.api.noteStation('https://example.invalid', 'sid'));
    await c.sync();
  });
  tearDown(() => c.close());

  test('tag batch merges the tags of the selected revision, not a stale index',
      () async {
    f.reply = (k, p) => k == 'Note.get'
        ? {
            ...f.note,
            'tag': ['Current']
          }
        : null;
    final result = await c.batch(c.state.notes, NoteAction.tag, value: 'New');
    expect(result.success, 1);
    final set = f.requests.singleWhere((r) => r.data?['method'] == 'set');
    expect(jsonDecode(set.data['tag']), ['Current', 'New']);
    expect(set.data['ver'], '"v"');
    expect(set.data['check_conflict'], 'true');
  });

  test('a stale selection cannot be rebased silently onto a new revision',
      () async {
    f.reply = (k, p) => k == 'Note.get' ? {...f.note, 'ver': 'newer'} : null;
    final result = await c.batch(c.state.notes, NoteAction.tag, value: 'New');
    expect(result.success, 0);
    expect(f.requests.where((r) => r.data?['method'] == 'set'), isEmpty);
  });

  test('an array rejection does not confirm individual failures', () async {
    f.reply = (k, p) => k == 'Note.delete' ? 117 : null;
    final result = await c.batch([
      Note(f.note),
      Note({...f.note, 'object_id': 'b'})
    ], NoteAction.purge);
    expect(result.failed, isEmpty);
    expect(result.uncertain, 2);
  });

  test('large binary session error cancels the session', () async {
    f.reply = (k, p) => utf8.encode(jsonEncode({
          'success': false,
          'error': {'code': 119, 'details': 'x' * 66000}
        }));
    await expectLater(c.repo.download(c.state.notes.single, 'key'),
        throwsA(isA<StationError>()));
    expect(c.active, isFalse);
    expect(c.state.notes, isEmpty);
  });

  test('an incomplete attachment is never handed to the file picker', () async {
    final n = Note({
      ...f.note,
      'attachment': {
        'key': {'name': 'a', 'size': 5, 'type': 'binary'}
      }
    });
    await expectLater(c.repo.download(n, 'key'), throwsFormatException);
    expect(await c.repo.download(n, 'key', thumb: true), [1, 2, 3]);
  });

  test('an incomplete detail cannot become an empty editable document',
      () async {
    f.note.remove('content');
    await expectLater(c.repo.get('n'), throwsFormatException);
  });
}
