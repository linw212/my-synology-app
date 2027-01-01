import 'dart:convert';
import 'dart:typed_data';
import 'package:dio/dio.dart';
import '../api/management_capabilities.dart';
import 'notes_models.dart';
export 'notes_models.dart';

class StationError implements Exception {
  const StationError(this.code, {this.confirmed = false});
  final int code;
  final bool confirmed;
  bool get expired => const {106, 107, 119}.contains(code);
  bool get revoked => expired || code == 105 || code == 403 || code == 401;
}

enum NoteAction { tag, move, star, unstar, trash, restore, purge }

typedef NotesPageData = ({List<Note> notes, int? total});

class NotesRepository {
  NotesRepository(this._dio, this._server, this._sid);
  final Dio _dio;
  final String _server, _sid;
  final _cancel = CancelToken();
  void Function(StationError)? onRevoke;
  bool get closed => _cancel.isCancelled;
  void close() {
    _cancel.cancel();
    _caps = {};
    onRevoke = null;
  }

  static const _versions = {
    'Setting': 1,
    'Info': 2,
    'Notebook': 2,
    'Note': 3,
    'Tag': 1,
    'Shortcut': 1,
    'Todo': 2,
    'Smart': 1,
    'FTS': 1,
    'Note.Version': 2,
    'Shard.Link': 1
  };
  static const _commit = {
    'commit_msg': {'device': 'desktop'}
  };
  Map _caps = {};
  late int _owner;
  String _api(String name) => 'SYNO.NoteStation.$name';
  Never _fail(int code, {bool confirmed = false}) {
    final error = StationError(code, confirmed: confirmed);
    if (error.revoked && !closed) {
      onRevoke?.call(error);
      close();
    }
    throw error;
  }

  Map _decode(Object? body) {
    final json = body is String ? jsonDecode(body) : body;
    if (json is! Map) throw const FormatException();
    if (json['success'] == false) {
      final code = number(json['error']?['code']);
      _fail(code, confirmed: code > 0);
    }
    if (json['success'] != true) throw const FormatException();
    return json['data'] is Map ? json['data'] : {'data': json['data']};
  }

  Future<Response> _request(String path,
      {Map<String, dynamic>? query, Object? body, bool bytes = false}) async {
    if (closed) throw const StationError(-1);
    try {
      final response = await _dio.request('$_server/webapi/$path',
          queryParameters: query,
          data: body,
          cancelToken: _cancel,
          options: Options(
              method: body == null ? 'GET' : 'POST',
              followRedirects: false,
              contentType: body is FormData
                  ? Headers.multipartFormDataContentType
                  : Headers.formUrlEncodedContentType,
              responseType: bytes ? ResponseType.bytes : ResponseType.plain));
      if (closed) throw const StationError(-1);
      return response;
    } on DioException catch (e) {
      _fail(e.response?.statusCode ?? -1);
    }
  }

  Future<void> init() async {
    _caps = _decode((await _request('query.cgi', query: {
      'api': 'SYNO.API.Info',
      'version': 1,
      'method': 'query',
      'query': _versions.keys.map(_api).join(',')
    }))
        .data);
    if (!_caps.containsKey(_api('Note'))) throw const StationError(102);
    await _call('Setting', 'init');
    final info = await _call('Info', 'get');
    _owner = int.parse('${info['uid']}');
    await _call('Setting', 'get', {}, 2);
  }

  Future<Response> _post(
      String name, String method, Map<String, dynamic> values,
      {int? version, List<PendingFile> files = const []}) {
    final api = _api(name);
    final v = version ?? _versions[name]!;
    if (managementCapability(_caps[api], {v})?.json != true) {
      throw const StationError(104);
    }
    final auth = {'api': api, 'method': method, 'version': '$v', '_sid': _sid};
    final fields = {for (final e in values.entries) e.key: jsonEncode(e.value)};
    if (files.isEmpty) {
      return _request('entry.cgi',
          body: {...auth, ...fields}, bytes: method == 'download');
    }
    final form = FormData.fromMap(fields);
    for (final (i, file) in files.indexed) {
      form.files.add(MapEntry(
          'file_$i', MultipartFile.fromBytes(file.bytes, filename: file.name)));
    }
    return _request('entry.cgi', query: auth, body: form);
  }

  Future<Map> _call(String name, String method,
          [Map<String, dynamic> values = const {}, int? version]) async =>
      _decode((await _post(name, method, values, version: version)).data);
  Future<List<Map>> index(String name, String key,
      {bool archived = false}) async {
    final data = await _call(name, 'list', {if (archived) 'archive': true});
    final items = rows(data, key);
    if (data['total'] != null && items.length != data['total']) {
      throw const FormatException();
    }
    return items;
  }

  Map<String, dynamic> _smart(String? id) => {
        if (id != null) ...{'perm_from': 'smart', 'smart_id': id}
      };
  static const limit = 50;
  Future<NotesPageData> list(
      {String? book,
      String? smart,
      bool archive = false,
      bool trash = false,
      String keyword = '',
      String sort = 'mtime',
      bool descending = true,
      int offset = 0}) async {
    final search = keyword.isNotEmpty;
    final data =
        await _call(search ? 'FTS' : 'Note', search ? 'search' : 'list', {
      'offset': offset,
      'limit': limit,
      'sort_by': search ? 'mtime' : sort,
      'sort_direction': search || descending ? 'desc' : 'asc',
      if (search)
        'keyword': RegExp(r'\s').hasMatch(keyword) &&
                !(keyword.startsWith('"') && keyword.endsWith('"'))
            ? jsonEncode(keyword)
            : keyword
      else ...{
        'filter': {
          'owner': _owner,
          'recycle': trash,
          if (smart == null) 'archive': archive,
          if (book != null) 'parent_id': book
        },
        'field': smart == null
            ? {'link_id': true, 'commit_msg': true}
            : <String, bool>{},
        ..._smart(smart)
      }
    });
    return (
      notes: rows(data, search ? 'matches' : 'notes').map(Note.new).toList(),
      total: data['total'] as int?
    );
  }

  Future<Note> get(String id, {String? version, String? smart}) async {
    final data = await _call('Note', 'get', {
      'object_id': id,
      if (version != null) 'ver': requiredId(version),
      ..._smart(smart)
    });
    final note = Note(data);
    if (note.id != id || !note.locked && data['content'] is! String) {
      throw const FormatException();
    }
    return note;
  }

  Future<List<NoteVersion>> history(String id) async => rows(
          await _call('Note.Version', 'list', {
            'object_id': id,
            'limit': 100,
            'filter': {'listable': true}
          }),
          'versions')
      .map(NoteVersion.new)
      .toList();
  Future<String> shareMode(String id) async => text((await _call(
      'Shard.Link', 'get', {'object_id': id, 'mode': 'public'}))['mode']);
  Future<Uint8List> download(Note n, String key,
      {bool thumb = false, String? smart, String? filename}) async {
    if (n.locked) throw const StationError(117);
    final response = await _post('Note', 'download', {
      'object_id': n.id,
      'format': 'raw',
      'file_id': requiredId(key),
      if (n.version.isNotEmpty) 'ver': n.version,
      if (thumb) 'thumb': true,
      if (filename != null) 'filename': filename,
      ..._smart(smart)
    });
    final data = response.data;
    if (data is! List<int>) {
      _decode(data);
      throw const FormatException();
    }
    if (response.headers.value('content-disposition') == null) {
      if (response.headers.value('content-type')?.startsWith('text/html') ==
          true) {
        throw const FormatException();
      }
      // A DSM error envelope can exceed the text preview limit.
      if (data.skipWhile((b) => b <= 32).firstOrNull == 123) {
        try {
          final json = jsonDecode(utf8.decode(data));
          if (json is Map && json['success'] == false) _decode(json);
        } on FormatException {/* Binary attachment. */}
      }
    }
    final file = n.files.where((f) => f.key == key).firstOrNull;
    if (!thumb && file != null && file.hasSize && data.length != file.size) {
      throw const FormatException();
    }
    return data is Uint8List ? data : Uint8List.fromList(data);
  }

  Future<String> create(String title, String book) async =>
      requiredId((await _call('Note', 'create', {
        ..._commit,
        'title': title,
        'parent_id': requiredId(book),
        'encrypt': false
      }))['object_id']);
  Map<String, dynamic> _revision(Note n) {
    if (!n.editable) throw const StationError(117);
    return {
      ..._commit,
      'object_id': n.id,
      'ver': requiredId(n.version),
      'check_conflict': true
    };
  }

  Future<void> save(Note n,
      {String? title,
      String? html,
      String? parent,
      List<String>? tags,
      Iterable<String> remove = const []}) async {
    await _call('Note', 'set', {
      ..._revision(n),
      if (title != null) 'title': title,
      if (html != null) ...{'content': html, 'brief': noteText(html)},
      if (parent != null) 'parent_id': parent,
      if (tags != null) 'tag': tags,
      if (remove.isNotEmpty)
        'attachment': [
          for (final key in remove) {'action': 'delete', 'file_id': key}
        ]
    });
  }

  Future<void> upload(Note n, List<PendingFile> files) async {
    _decode((await _post(
            'Note',
            'set',
            {
              ..._revision(n),
              'attachment': [
                for (final (i, file) in files.indexed)
                  {
                    'action': 'create',
                    'format': 'raw',
                    'name': 'file_$i',
                    'rotate': true,
                    if (file.ref != null) 'ref': file.ref
                  }
              ]
            },
            files: files))
        .data);
  }

  Future<void> bulk(NoteAction action, List<String> ids) async {
    final star = action == NoteAction.star || action == NoteAction.unstar;
    if (ids.isEmpty || action == NoteAction.move || action == NoteAction.tag) {
      throw ArgumentError();
    }
    await _call(
        star ? 'Shortcut' : 'Note',
        switch (action) {
          NoteAction.star => 'set',
          NoteAction.restore => 'restore',
          _ => 'delete'
        },
        {
          'object_id': ids,
          if (!star && action != NoteAction.restore)
            'recycle': action == NoteAction.trash
        });
  }

  Future<void> book({String? id, String? title, String? stack}) async {
    await _call('Notebook', id == null ? 'create' : 'set', {
      ..._commit,
      if (id != null) 'object_id': id,
      if (title != null) 'title': title,
      if (stack != null) 'stack': stack
    });
  }

  Future<void> deleteBook(Notebook book) async {
    if (book.preset) throw const StationError(117);
    await _call('Notebook', 'delete',
        {'object_id': book.id, 'recursive': book.archive});
  }

  Future<void> smartCreate(String title, String keyword) async {
    await _call('Smart', 'create', {
      ..._commit,
      'title': title,
      'query': {'keyword': keyword}
    });
  }

  Future<void> smartDelete(String id) async {
    await _call('Smart', 'delete', {
      'object_id': [id]
    });
  }

  Future<List<StationTodo>> todos({String? note}) async {
    final result = <StationTodo>[];
    while (true) {
      final data = await _call('Todo', 'list', {
        'field': {'items': true},
        if (note != null)
          'filter': {
            'note_id': [note]
          },
        'offset': result.length,
        'limit': limit,
        'sort_by': 'due_date',
        'sort_direction': 'asc'
      });
      final page = rows(data, 'todos').map(StationTodo.new).toList();
      if (page.isNotEmpty && result.any((t) => t.id == page.first.id)) {
        throw const FormatException();
      }
      result.addAll(page);
      if (result.length >= number(data['total'])) return result;
      if (page.isEmpty) throw const FormatException();
    }
  }

  Future<void> todoCreate(String title) async {
    await _call('Todo', 'create', {'title': title});
  }

  Future<void> todoSet(String id, {bool? done, bool? star}) async {
    await _call('Todo', 'set', {
      'object_id': [id],
      if (done != null) 'done': done,
      if (star != null) 'star': star
    });
  }

  Future<void> todoDelete(String id) async {
    await _call(
        'Todo',
        'delete',
        {
          'object_id': [id]
        },
        1);
  }
}
