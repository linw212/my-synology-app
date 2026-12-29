import 'dart:convert';
import 'dart:typed_data';
import 'package:dio/dio.dart';
import '../api/nas_connection.dart';

class Song {
  final String id, title, artist, album;
  final int seconds;
  const Song(this.id, this.title,
      {this.artist = '', this.album = '', this.seconds = 0});

  static Song? parse(Object? raw) {
    if (raw is! Map) return null;
    final id = raw['id'];
    if (id is! int && (id is! String || id.trim().isEmpty)) return null;
    final extra = raw['additional'];
    final tag = extra is Map ? extra['song_tag'] ?? extra['tag'] : null;
    final audio = extra is Map ? extra['song_audio'] ?? extra['audio'] : null;
    String field(String key) {
      final v = (tag is Map ? tag[key] : null) ?? raw[key];
      return v is String ? v.trim() : '';
    }

    final duration =
        (audio is Map ? audio['duration'] : null) ?? raw['duration'];
    final seconds = double.tryParse('$duration');
    final name = field('title');
    return Song('$id', name.isNotEmpty ? name : field('name'),
        artist: field('artist'),
        album: field('album'),
        seconds: seconds != null && seconds.isFinite && seconds > 0
            ? seconds.round()
            : 0);
  }

  bool matches(String term) => [title, artist, album]
      .any((s) => s.toLowerCase().contains(term.trim().toLowerCase()));
}

typedef SongPage = ({List<Song> items, int offset, bool more});
typedef _Service = ({String path, int version, bool json});

/// The capability map is local to this authenticated account.
class AudioStation {
  AudioStation(this._dio, this._server, this._sid);
  final Dio _dio;
  final String _server, _sid;
  static const _prefix = 'SYNO.AudioStation.';
  static const _limits = {'Song': 3, 'Stream': 2, 'Cover': 3};
  static const unavailable = '请检查 Audio Station 是否已安装、启用并支持当前版本';
  final _services = <String, _Service>{};
  final _cancel = CancelToken();

  final _pending = <String, Future<Uint8List?>>{};
  final _covers = <String, Uint8List>{};
  int _coverBytes = 0;

  void close() {
    _cancel.cancel();
    clearArtwork();
  }

  int get artworkBytes => _coverBytes;
  void clearArtwork() {
    if (_cancel.isCancelled) _pending.clear();
    _covers.clear();
    _coverBytes = 0;
  }

  Map _data(dynamic body) {
    if (body is! Map) throw const FormatException();
    if (body['success'] != true) {
      final error = body['error'];
      final code = error is Map ? int.tryParse('${error["code"]}') : null;
      if (const {102, 103, 104}.contains(code)) {
        throw const NasNotice(unavailable);
      }
      if (code == null) throw const FormatException();
      throw Exception('code: $code');
    }
    if (body['data'] is! Map) throw const FormatException();
    return body['data'] as Map;
  }

  Future<void>? _discovery;

  Future<void> ensureReady({bool refresh = false}) {
    if (_discovery != null) return _discovery!;
    if (!refresh && _services.isNotEmpty) return Future.value();
    return _discovery = _discover().whenComplete(() => _discovery = null);
  }

  Future<void> _discover() async {
    final reply = await _dio.get('$_server/webapi/query.cgi',
        queryParameters: {
          'api': 'SYNO.API.Info',
          'version': 1,
          'method': 'query',
          'query': _limits.keys.map((n) => '$_prefix$n').join(',')
        },
        cancelToken: _cancel,
        options: Options(followRedirects: false));
    final map = _data(reply.data);
    final found = <String, _Service>{};
    for (final name in _limits.keys) {
      final spec = map['$_prefix$name'];
      if (spec is! Map) continue;
      final path = spec['path'];
      if (path != 'AudioStation/${name.toLowerCase()}.cgi' &&
          path != 'entry.cgi') {
        continue;
      }
      final low = int.tryParse('${spec["minVersion"]}') ?? 1;
      final high = int.tryParse('${spec["maxVersion"]}') ?? 0;
      if (high < low || low < 1 || low > _limits[name]!) continue;
      found[name] = (
        path: path as String,
        version: high.clamp(low, _limits[name]!),
        json: spec['requestFormat'] == 'JSON'
      );
    }
    if (!found.containsKey('Song')) throw const NasNotice(unavailable);
    _services
      ..clear()
      ..addAll(found);
  }

  String _url(String name) => '$_server/webapi/${_services[name]!.path}';
  Map<String, String> _params(
      String name, String method, Map<String, Object> args) {
    final spec = _services[name];
    if (spec == null) throw const NasNotice(unavailable);
    return {
      'api': '$_prefix$name',
      'version': '${spec.version}',
      'method': method,
      '_sid': _sid,
      for (final e in args.entries)
        e.key: spec.json ? jsonEncode(e.value) : e.value.toString()
    };
  }

  Future<SongPage> songs(int offset, {int limit = 60}) async {
    await ensureReady(refresh: offset == 0);
    final args = _params('Song', 'list', {
      'limit': limit,
      'offset': offset,
      'library': 'all',
      'additional': 'song_tag,song_audio',
      'sort_by': 'title',
      'sort_direction': 'ASC'
    });
    final reply = await _dio.post(_url('Song'),
        data: args,
        cancelToken: _cancel,
        options: Options(
            contentType: Headers.formUrlEncodedContentType,
            followRedirects: false));
    final data = _data(reply.data);
    final raw = data['songs'] ?? data['items'] ?? data['list'];
    if (raw is! List) throw const FormatException();
    final items = raw.map(Song.parse).whereType<Song>().toList();
    if (raw.isNotEmpty && items.isEmpty) throw const FormatException();
    final next = offset + raw.length;
    final total = int.tryParse('${data["total"]}');
    return (
      items: items,
      offset: next,
      more:
          raw.isNotEmpty && (total != null ? next < total : raw.length >= limit)
    );
  }

  String stream(String id) {
    final args = _params('Stream', 'stream', {'id': id});
    return Uri.parse(_url('Stream')).replace(queryParameters: args).toString();
  }

  // One session owns the artwork cache. Coalesce album, row and player requests.
  Future<Uint8List?> cover(String id) {
    if (_cancel.isCancelled) {
      return Future.value();
    }
    final cached = _covers.remove(id);
    if (cached != null) {
      _covers[id] = cached;
      return Future.value(cached);
    }
    return _pending.putIfAbsent(
        id,
        () => _fetchCover(id).then((bytes) {
              if (bytes != null && !_cancel.isCancelled) {
                _covers[id] = bytes;
                _coverBytes += bytes.length;
                while (_coverBytes > 12 * 1024 * 1024 || _covers.length > 64) {
                  _coverBytes -= _covers.remove(_covers.keys.first)!.length;
                }
              }
              return bytes;
            }).whenComplete(() {
              _pending.remove(id);
            }));
  }

  Future<Uint8List?> _fetchCover(String id) async {
    try {
      await ensureReady();
      if (_cancel.isCancelled || !_services.containsKey('Cover')) return null;
      final reply = await _dio.get<List<int>>(_url('Cover'),
          queryParameters: _params('Cover', 'getsongcover', {'id': id}),
          cancelToken: _cancel,
          options: Options(
              headers: {'Accept': 'image/*'},
              responseType: ResponseType.bytes,
              followRedirects: false));
      final bytes = reply.data;
      if (bytes == null ||
          bytes.isEmpty ||
          bytes.length > 8 * 1024 * 1024 ||
          !(reply.headers.value('content-type') ?? '').startsWith('image/')) {
        return null;
      }
      return bytes is Uint8List ? bytes : Uint8List.fromList(bytes);
    } catch (_) {
      return null;
    }
  }
}
