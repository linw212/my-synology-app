import 'dart:convert';
import 'dart:typed_data';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:my_synology_app/core/notes/notes_cubit.dart';
import 'fixture.dart';

void main() {
  late StationFixture f;
  late NotesCubit c;
  setUp(() {
    f = StationFixture();
    c = NotesCubit(f.api.noteStation('https://example.invalid', 'sid'));
  });
  tearDown(() => c.close());
  test(
      'unknown permission, locked and shared read-only items are never written',
      () async {
    await c.sync();
    final count = f.requests.length;
    for (final extra in [
      {'perm': null},
      {'encrypt': true},
      {'perm': 'viewer'}
    ]) {
      final n = Note({...f.note, ...extra});
      expect(n.editable, false);
      await expectLater(
          c.repo.save(n, title: 'x'), throwsA(isA<StationError>()));
    }
    expect(f.requests.length, count);
  });
  test('partial tag response cannot cause replacement of unknown tags',
      () async {
    f.reply = (k, p) => k == 'Tag.list'
        ? {
            'total': 2,
            'tags': [
              {
                'title': 'one',
                'items': ['n']
              }
            ]
          }
        : null;
    await c.sync();
    expect(c.state.error, isNotNull);
    expect(c.state.synced, isNull);
  });
  test('explicit DSM rejection above 1000 counts as confirmed failure',
      () async {
    await c.sync();
    f.reply = (k, p) => k == 'Note.set' ? 1033 : null;
    final result = await c.batch(c.state.notes, NoteAction.move, value: 'b');
    expect(result.failed.single.id, 'n');
  });
  test('a first search initializes indexes before running FTS', () async {
    f.reply = (k, p) => k == 'FTS.search'
        ? {
            'matches': [f.note]
          }
        : null;
    await c.load(const NoteFilter(NoteSection.search, 'alpha'));
    expect(c.state.synced, isNotNull);
    expect(c.state.notes.single.id, 'n');
    expect(f.requests.last.data['keyword'], '"alpha"');
  });
  test('multi-word phrase, smart permissions and version metadata', () async {
    await c.sync();
    final repo = c.repo;
    f.reply = (k, p) => k == 'FTS.search' ? {'matches': []} : null;
    await repo.list(keyword: 'two words');
    expect(jsonDecode(f.requests.last.data['keyword']), '"two words"');
    await repo.list(smart: 's');
    expect(f.requests.last.data['perm_from'], '"smart"');
    expect(jsonDecode(f.requests.last.data['filter']),
        {'recycle': false, 'owner': 42});
    await repo.history('n');
    expect(f.requests.last.data['version'], '2');
    expect(f.requests.last.data['filter'], '{"listable":true}');
  });
  test('binary session error on download evicts loaded records', () async {
    await c.sync();
    final n = c.state.notes.single;
    f.reply = (k, p) => utf8.encode('{"success":false,"error":{"code":119}}');
    await expectLater(c.repo.download(n, 'file'), throwsA(isA<StationError>()));
    expect(c.state.notes, isEmpty);
  });
  test('reject discovery path before sending a SID', () async {
    f.reply = (k, p) => {
          'SYNO.NoteStation.Note': {
            'path': 'https://other.invalid',
            'maxVersion': 3
          }
        };
    await c.sync();
    expect(f.requests.length, 1);
    expect(c.state.error, isA<StationError>());
  });
  test('trash, restore, delete and shortcut send one ID array', () async {
    await c.sync();
    for (final a in [
      NoteAction.trash,
      NoteAction.restore,
      NoteAction.purge,
      NoteAction.star,
      NoteAction.unstar
    ]) {
      await c.repo.bulk(a, ['a', 'b']);
      final p = f.requests.last.data;
      expect(jsonDecode(p['object_id']), ['a', 'b']);
      if (a == NoteAction.purge || a == NoteAction.trash) {
        expect(p['recycle'], '${a == NoteAction.trash}');
      } else {
        expect(p['recycle'], isNull);
      }
    }
  });
  test(
      'simple editing round trips headings, bold, numbered lists and escapes markup',
      () {
    const input = '# **Hello**\n1. A\n2. B\n<script>';
    final html = noteHtml(input);
    expect(html, contains('<ol>'));
    expect(html, isNot(contains('<script>')));
    expect(noteSource(html), input);
  });
  test('missing empty arrays, reverse tags and UID', () async {
    await c.sync();
    expect(c.state.tags['n'], ['Work']);
    expect(c.state.trash, 0);
    expect(c.state.todos, isEmpty);
    final fields = f.requests
        .firstWhere((r) => r.data?['api'] == 'SYNO.NoteStation.Note')
        .data;
    expect(jsonDecode(fields['filter'])['owner'], 42);
    f.reply = (k, p) => k == 'Note.list' ? {'total': 1} : null;
    await c.sync();
    expect(c.state.error, isNotNull);
  });
  test('encrypted content dropped and active HTML removed', () {
    final n = Note({...f.note, 'encrypt': true, 'brief': 'secret'});
    expect(n.html, isEmpty);
    expect(n.brief, isEmpty);
    expect(noteText('<script>alert(1)</script><p>safe</p>'), 'safe');
  });
  test('history get, multipart query only, raw body download, todo version',
      () async {
    await c.sync();
    final r = c.repo;
    final n = await r.get('n', version: 'old');
    expect(f.requests.last.data['ver'], '"old"');
    await r.upload(n, [PendingFile('x.png', Uint8List(3), true)]);
    final req = f.requests.last;
    expect(req.uri.queryParameters['_sid'], 'sid');
    final data = req.data as FormData;
    final fields = Map.fromEntries(data.fields);
    expect(fields.containsKey('_sid'), false);
    expect(fields['check_conflict'], 'true');
    expect(
        jsonDecode(fields['attachment']!).first['name'], data.files.single.key);
    expect(await r.download(n, 'key', thumb: true), [1, 2, 3]);
    expect(f.requests.last.uri.hasQuery, false);
    expect(f.requests.last.data, containsPair('format', '"raw"'));
    await r.todoDelete('t');
    expect(f.requests.last.data['version'], '1');
    expect(f.requests.every((q) => !q.followRedirects), true);
  });
  for (final code in [105, 106, 107, 119]) {
    test('revocation $code clears and cancels', () async {
      await c.sync();
      expect(c.state.notes, isNotEmpty);
      f.reply = (k, p) => code;
      await c.sync();
      expect(c.state.notes, isEmpty);
      expect(c.state.tags, isEmpty);
      expect(f.requests.last.cancelToken!.isCancelled, true);
    });
  }
  test('serial tags merge and failed IDs only', () async {
    await c.sync();
    f.reply =
        (k, p) => k == 'Note.set' && p['object_id'] == '"bad"' ? 117 : null;
    final result = await c.batch([
      Note({...f.note, 'object_id': 'bad'}),
      Note(f.note)
    ], NoteAction.tag, value: 'New');
    expect(result.failed.single.id, 'bad');
    expect(result.success, 1);
    expect(
        jsonDecode(f.requests
            .lastWhere((r) => r.data?['method'] == 'set')
            .data['tag']),
        ['Work', 'New']);
  });
}
