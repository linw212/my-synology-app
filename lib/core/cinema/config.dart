import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:dio/dio.dart';

import '../api/synology_api.dart';

final _id = RegExp(r'^[a-zA-Z0-9_-]{1,64}$');
final _published = RegExp(r'^config\.([a-zA-Z0-9_-]{1,64})\.json$');
const _limit = 16384;

bool _path(String path) =>
    path.startsWith('/') &&
    path.length <= 2048 &&
    !RegExp(r'[\x00-\x1f\x7f\\:]|%[a-fA-F0-9]{2}').hasMatch(path) &&
    path
        .substring(1)
        .split('/')
        .every((s) => s.isNotEmpty && s.trim() == s && s != '.' && s != '..');

class CinemaSource {
  const CinemaSource({
    required this.library,
    required this.id,
    required this.name,
    required this.type,
    required this.path,
    this.order = 0,
    this.recursive = true,
    this.ignoreSamples = true,
    this.localMetadata = true,
    this.matchSubtitles = true,
    this.revision,
    this.conflict = false,
    this.missing = false,
  });
  final String library, id, name, type, path;
  final int order;
  final bool missing; // Local status only, never published.
  final bool recursive, ignoreSamples, localMetadata, matchSubtitles, conflict;
  final String? revision;

  static String newId() {
    final random = Random.secure();
    return base64Url.encode(List.generate(18, (_) => random.nextInt(256)));
  }

  bool _valid(String base) =>
      _id.hasMatch(library) &&
      _id.hasMatch(id) &&
      name.trim().isNotEmpty &&
      name.length <= 128 &&
      !RegExp(r'[\x00-\x1f\x7f]').hasMatch(name) &&
      const {'movie', 'series', 'anime', 'documentary', 'other'}
          .contains(type) &&
      order.abs() <= 2147483647 &&
      _path(path) &&
      path.toLowerCase() != base.toLowerCase() &&
      !path.toLowerCase().startsWith('${base.toLowerCase()}/');

  Map<String, dynamic> _encode(String rev, bool remove) => {
        'version': 1,
        'revision': rev,
        'parents': revision?.split(',') ?? <String>[],
        'removed': remove,
        'library': library,
        'id': id,
        'name': name,
        'type': type,
        'path': path,
        'order': order,
        'recursive': recursive,
        'ignoreSamples': ignoreSamples,
        'localMetadata': localMetadata,
        'matchSubtitles': matchSubtitles,
      };

  factory CinemaSource._decode(Map row, String revision) => CinemaSource(
        library: row['library'],
        id: row['id'],
        name: row['name'],
        type: row['type'],
        path: row['path'],
        order: row['order'],
        recursive: row['recursive'],
        ignoreSamples: row['ignoreSamples'],
        localMetadata: row['localMetadata'],
        matchSubtitles: row['matchSubtitles'],
        revision: revision,
        conflict: revision.contains(','),
      );
}

class CinemaConfig {
  CinemaConfig(this._api, this._server, this._sid, this._base) {
    if (!_path(_base)) throw const FormatException('配置路径无效');
  }
  final SynologyApi _api;
  final String _server, _sid, _base;
  String get _root => '$_base/libraries';

  Future<Map> _request(
      String api, String method, Map<String, String> params) async {
    final result = await _api.cinemaTransport.get(
        '${SynologyApi.normalizeServer(_server)}/webapi/entry.cgi',
        queryParameters: {
          'api': 'SYNO.FileStation.$api',
          'version': api == 'List' ? '2' : '3',
          'method': method,
          '_sid': _sid,
          ...params
        });
    final body = result.data as Map;
    if (body['success'] != true) throw _Failure(body['error']?['code']);
    return body;
  }

  Future<Map> _list(String path, int offset, int limit) async =>
      (await _request('List', 'list', {
        'folder_path': path,
        'offset': '$offset',
        'limit': '$limit',
        'additional': '["size"]',
        'sort_by': 'name'
      }))['data'];

  Future<bool> _exists(String path) async {
    try {
      await _list(path, 0, 1);
      return true;
    } on _Failure catch (e) {
      if (e.code == 408) return false;
      rethrow;
    }
  }

  Future<void> _checkWrite(String path, String name) async {
    await _request('CheckPermission', 'write', {
      'path': jsonEncode(path),
      'filename': jsonEncode(name),
      'create_only': 'true',
    });
  }

  Future<bool> canManage() async {
    try {
      final info = await _api.getFileInfo(server: _server, sid: _sid);
      if (info['is_manager'] != true) return false;
      var path = _root;
      var name = 'config.${CinemaSource.newId()}.tmp';
      while (!await _exists(path)) {
        final index = path.lastIndexOf('/');
        if (index == 0) return false;
        name = path.substring(index + 1);
        path = path.substring(0, index);
      }
      await _checkWrite(path, name);
      return true;
    } catch (_) {
      return false;
    }
  }

  Stream<Map> _entries(String path, {bool hideDenied = false}) async* {
    var offset = 0;
    while (true) {
      final Map data;
      try {
        data = await _list(path, offset, 100);
      } on _Failure catch (e) {
        if (hideDenied && e.hidden) return;
        rethrow;
      }
      final files = data['files'] as List;
      for (final item in files.cast<Map>()) {
        if (item['path'] == '$path/${item['name']}') yield item;
      }
      offset += files.length;
      if (offset >= (data['total'] as int)) return;
      if (files.isEmpty) throw StateError('配置目录读取不完整');
    }
  }

  Stream<String> _folders(String path) async* {
    await for (final item in _entries(path, hideDenied: true)) {
      if (item['isdir'] == true && _id.hasMatch(item['name'])) {
        yield item['name'];
      }
    }
  }

  Future<List<CinemaSource>> load() async {
    final sources = <CinemaSource>[];
    bool? manager;
    await for (final lib in _folders(_root)) {
      await for (final id in _folders('$_root/$lib')) {
        try {
          final current = await _current(lib, id);
          if (current != null && await _exists(current.path)) {
            sources.add(current);
          } else if (current != null && (manager ??= await canManage())) {
            sources.add(CinemaSource(
                library: lib,
                id: id,
                name: current.name,
                type: current.type,
                path: current.path,
                order: current.order,
                revision: current.revision,
                conflict: current.conflict,
                missing: true));
          }
        } on _Failure catch (e) {
          if (!e.hidden) rethrow;
        }
      }
    }
    return sources..sort((a, b) => a.order.compareTo(b.order));
  }

  Future<String> _read(String path) async {
    final response = await _api.cinemaTransport.get<ResponseBody>(
        _api.getDownloadUrl(server: _server, sid: _sid, path: path),
        options:
            Options(responseType: ResponseType.stream, followRedirects: false));
    final bytes = BytesBuilder(copy: false);
    await for (final chunk in response.data!.stream) {
      if (bytes.length + chunk.length > _limit) throw const FormatException();
      bytes.add(chunk);
    }
    return utf8.decode(bytes.takeBytes());
  }

  Future<CinemaSource?> _current(String library, String id,
      {bool editing = false}) async {
    final rows = <String, Map>{};
    await for (final item in _entries('$_root/$library/$id')) {
      final rev = _published.firstMatch(item['name'])?.group(1);
      if (rev == null || item['isdir'] != false) continue;
      final size = item['additional']?['size'];
      if (size is num && size > _limit) continue;
      try {
        final row = jsonDecode(await _read(item['path'])) as Map;
        if (row['success'] == false) throw _Failure(row['error']?['code']);
        if (row['version'] != 1 ||
            row['library'] != library ||
            row['id'] != id ||
            row['revision'] != rev ||
            row['removed'] is! bool ||
            row['parents'] is! List ||
            !(row['parents'] as List)
                .every((v) => v is String && _id.hasMatch(v))) {
          continue;
        }
        final source = CinemaSource._decode(row, rev);
        if (source._valid(_base) &&
            source._encode(rev, false).keys.toSet().containsAll(row.keys)) {
          rows[rev] = row;
        }
      } on FormatException {
        continue;
      } on TypeError {
        continue;
      }
    }

    // Only advance over a fork when a new revision explicitly names all branches.
    String parents = '';
    Map? current;
    while (true) {
      final children = rows.keys
          .where((rev) => (rows[rev]!['parents'] as List).join(',') == parents)
          .toList()
        ..sort();
      if (children.isEmpty) break;
      if (children.length == 1) current = rows[children.single];
      for (final child in children) {
        rows.remove(child);
      }
      parents = children.join(',');
    }
    if (current == null || current['removed'] == true) {
      if (editing && parents.isNotEmpty) throw StateError('该来源已移除或存在冲突');
      return null;
    }
    return CinemaSource._decode(current, parents);
  }

  Future<void> save(CinemaSource source, {bool remove = false}) async {
    if (!source._valid(_base)) throw const FormatException('来源配置无效');
    if (!await canManage()) throw StateError('无法确认管理员身份或配置写入权限');
    if (!remove && !await _exists(source.path)) throw StateError('无法访问来源目录');
    final dir = '$_root/${source.library}/${source.id}';
    var path = '';
    for (final part in dir.substring(1).split('/')) {
      final next = '$path/$part';
      if (!await _exists(next)) {
        if (path.isEmpty || remove || source.revision != null) {
          throw StateError('配置位置不存在');
        }
        await _api.createFolder(
            server: _server, sid: _sid, folderPath: path, name: part);
      }
      path = next;
    }
    final current = await _current(source.library, source.id, editing: true);
    if (current?.revision != source.revision ||
        (current?.conflict ?? false) != source.conflict ||
        (remove && current == null)) {
      throw StateError('配置已更改，请重新加载');
    }
    if (remove) {
      // Recheck the published path. Only a missing folder (408) is removable
      // alongside a readable folder. Permission failures must propagate.
      await _exists(current!.path);
    }
    final rev = CinemaSource.newId();
    final temp = 'config.$rev.tmp';
    final content = jsonEncode(source._encode(rev, remove));
    final bytes = utf8.encode(content);
    if (bytes.length > _limit) throw const FormatException('配置过大');
    await _checkWrite(dir, temp);
    await _api.upload(
        server: _server,
        sid: _sid,
        destFolderPath: dir,
        fileName: temp,
        fileBytes: bytes);
    if (await _read('$dir/$temp') != content) throw StateError('配置校验失败');
    await _api.rename(
        server: _server,
        sid: _sid,
        path: '$dir/$temp',
        newName: 'config.$rev.json');
  }
}

class _Failure implements Exception {
  const _Failure(this.code);
  final int? code;
  bool get hidden => const {105, 407, 408}.contains(code);
  @override
  String toString() => 'File Station 请求失败: $code';
}
