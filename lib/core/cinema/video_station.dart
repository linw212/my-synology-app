import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';

typedef VideoRow = Map<String, dynamic>;
typedef VideoPage = ({List<VideoRow> rows, int next, int total, bool more});

enum VideoKind {
  movie('Movie', 'movies', 'movie'),
  show('TVShow', 'tvshows', 'tvshow'),
  home('HomeVideo', 'videos', 'home_video'),
  recording('TVRecording', 'recordings', 'tv_record'),
  episode('TVShowEpisode', 'episodes', 'tvshow_episode');

  const VideoKind(this.api, this.key, this.type);
  final String api, key, type;
}

class VideoStationError implements Exception {
  const VideoStationError(this.operation, [this.code]);
  final String operation;
  final int? code;
  @override
  String toString() =>
      'Video Station $operation${code == null ? '' : ' code: $code'}';
}

enum VideoQuality {
  raw('raw'),
  high('high'),
  medium('medium'),
  low('low');

  const VideoQuality(this.api);
  final String api;
}

/// Keep the authenticated URL in memory and pass it only to StreamSource.
class VideoStream {
  VideoStream._(this.url, this._release, {this.hls = false});
  VideoStream.direct(String url) : this._(url, _noop, hls: false);
  static Future<void> _noop() async {}
  final String url;
  final bool hls;
  final Future<void> Function() _release;
  Future<void>? _closing;
  Future<void> close() => _closing ??= _release();
}

/// Capabilities and stream sessions are scoped to one DSM login.
class VideoStation {
  VideoStation(this._dio, this._server, this._sid);
  final Dio _dio;
  final String _server, _sid;
  static const _prefix = 'SYNO.VideoStation.';
  static const _services = {
    'Info': ('info', 1),
    'Library': ('library', 2),
    'Movie': ('movie', 4),
    'TVShow': ('tvshow', 3),
    'TVShowEpisode': ('tvshow_episode', 4),
    'HomeVideo': ('homevideo', 4),
    'TVRecording': ('tvrecord', 3),
    'Video': ('video', 3),
    'Poster': ('poster', 3),
    'AudioTrack': ('audiotrack', 1),
    'Subtitle': ('subtitle', 4),
    'Streaming': ('vtestreaming', 3),
    'Collection': ('collection', 3),
    'WatchStatus': ('watchstatus', 1),
  };
  static const _controllerDeviceApi = 'SYNO.VideoStation2.Controller.Device';
  Future<Set<String>>? _available;
  Future<bool> supports(String name) async =>
      (await (_available ??= _discover())).contains(name);
  Future<Set<String>> _discover() async {
    try {
      final response = await _dio.get('$_server/webapi/query.cgi',
          queryParameters: {
            'api': 'SYNO.API.Info',
            'method': 'query',
            'version': '1',
            'query': [
              ..._services.keys.map((s) => '$_prefix$s'),
              _controllerDeviceApi,
            ].join(',')
          },
          options: Options(followRedirects: false));
      final data = _map(_unwrap(response.data, 'query'));
      final result = <String>{};
      for (final entry in _services.entries) {
        final spec = data['$_prefix${entry.key}'];
        final (path, version) = entry.value;
        if (spec is Map &&
            spec['path'] == 'VideoStation/$path.cgi' &&
            (_int(spec['minVersion']) ?? 999) <= version &&
            (_int(spec['maxVersion']) ?? 0) >= version) {
          result.add(entry.key);
        }
      }
      final deviceSpec = data[_controllerDeviceApi];
      if (deviceSpec is Map &&
          deviceSpec['path'] == 'entry.cgi' &&
          (_int(deviceSpec['minVersion']) ?? 999) <= 1 &&
          (_int(deviceSpec['maxVersion']) ?? 0) >= 1) {
        result.add('ControllerDevice');
      }
      return result;
    } catch (e) {
      _available = null;
      if (e is VideoStationError) rethrow;
      throw const VideoStationError('query');
    }
  }

  static int? _int(Object? v) => int.tryParse('$v');
  static VideoRow _map(dynamic v) {
    if (v is! Map<String, dynamic>) {
      throw const VideoStationError('invalid response');
    }
    return v;
  }

  static dynamic _unwrap(dynamic body, String op) {
    final json = _map(body);
    if (json['success'] != true) {
      final error = json['error'];
      throw VideoStationError(op, error is Map ? _int(error['code']) : null);
    }
    return json['data'];
  }

  String _url(String name) =>
      '$_server/webapi/VideoStation/${_services[name]!.$1}.cgi';
  Future<Map<String, String>> _params(
      String name, String method, Map<String, Object> args) async {
    if (!await supports(name)) throw VideoStationError('$name unavailable');
    return {
      'api': '$_prefix$name',
      'method': method,
      'version': '${_services[name]!.$2}',
      '_sid': _sid,
      for (final e in args.entries) e.key: e.value.toString()
    };
  }

  Future<dynamic> _post(String name, String method,
      [Map<String, Object> args = const {}]) async {
    final fields = await _params(name, method, args);
    final op = '$name.$method';
    try {
      final r = await _dio.post(_url(name),
          data: fields,
          options: Options(
              contentType: Headers.formUrlEncodedContentType,
              followRedirects: false));
      return _unwrap(r.data, op);
    } on DioException {
      throw VideoStationError(op);
    }
  }

  static List<VideoRow> _rows(dynamic values, {bool ids = false}) {
    if (values is! List) throw const VideoStationError('invalid list');
    return values.map<VideoRow>((v) {
      final row = _map(v);
      if (!ids) return row;
      final id = _int(row['id']);
      if (id == null) throw const VideoStationError('invalid id');
      return {...row, 'id': id};
    }).toList();
  }

  Future<VideoRow> info() async => _map(await _post('Info', 'getinfo'));
  Future<VideoPage> _page(String name, String method, String key, int offset,
      int limit, Map<String, Object> args) async {
    if (offset < 0 || limit < 1 || limit > 200) {
      throw ArgumentError('offset/limit');
    }
    final data = _map(
        await _post(name, method, {'offset': offset, 'limit': limit, ...args}));
    final rows = _rows(data[key], ids: true);
    final total = _int(data['total']) ?? (offset + rows.length);
    // Search can return the next cursor, list echoes the requested offset.
    final cursor = _int(data['offset']);
    if ((cursor != null &&
            cursor != offset &&
            !(method == 'search' && cursor == offset + rows.length)) ||
        (rows.isEmpty && offset < total)) {
      throw VideoStationError('$name pagination');
    }
    final next = offset + rows.length;
    return (rows: rows, next: next, total: total, more: next < total);
  }

  Future<List<VideoRow>> libraries() async {
    final visible = <(String, int), VideoRow>{};
    int offset = 0;
    while (true) {
      final page = await _page('Library', 'list', 'libraries', offset, 100, {});
      for (final row in page.rows) {
        final type = row['type'];
        if (row['visible'] == true &&
            type is String &&
            VideoKind.values
                .any((k) => k != VideoKind.episode && k.type == type)) {
          visible[(type, row['id'])] = row;
        }
      }
      if (!page.more) return visible.values.toList();
      offset = page.next;
    }
  }

  Future<VideoPage> list(VideoKind kind,
      {required int library, int offset = 0, int limit = 40}) async {
    if (kind == VideoKind.episode) throw ArgumentError('Use episodes');
    final page = await _page(kind.api, 'list', kind.key, offset, limit,
        {'library_id': library, 'additional': '["file"]'});
    if (page.rows.any((r) => _int(r['library_id']) != library)) {
      throw const VideoStationError('library mismatch');
    }
    return page;
  }

  /// Search is account-wide. Resolve each hit via detail before grouping by library.
  Future<VideoPage> search(VideoKind kind, String title,
      {int offset = 0, int limit = 40}) async {
    if (title.trim().isEmpty ||
        kind == VideoKind.episode ||
        kind == VideoKind.recording) {
      throw ArgumentError('search');
    }
    return _page(
        kind.api, 'search', kind.key, offset, limit, {'title': title.trim()});
  }

  Future<VideoRow> detail(VideoKind kind, int id) async {
    if (kind == VideoKind.recording) throw ArgumentError('recording');
    final response = _map(await _post(
        kind.api, 'getinfo', {'id': '[$id]', 'additional': '["file"]'}));
    final rows = _rows(response[kind.key], ids: true);
    if (rows.length != 1 || rows.single['id'] != id) {
      throw const VideoStationError('detail mismatch');
    }
    return rows.single;
  }

  Future<List<VideoRow>> episodes(int show) async {
    final rows = <VideoRow>[];
    final ids = <int>{};
    int? total;
    while (true) {
      final page = await _page('TVShowEpisode', 'list', 'episodes', rows.length,
          100, {'tvshow_id': show, 'additional': '["file"]'});
      total ??= page.total;
      if (page.total != total ||
          page.next > total ||
          page.rows
              .any((r) => _int(r['tvshow_id']) != show || !ids.add(r['id']))) {
        throw const VideoStationError('episode mismatch');
      }
      rows.addAll(page.rows);
      if (!page.more) break;
    }
    int number(VideoRow row, String key) => _int(row[key]) ?? 0;
    return rows
      ..sort((a, b) {
        final season = number(a, 'season').compareTo(number(b, 'season'));
        return season != 0
            ? season
            : number(a, 'episode').compareTo(number(b, 'episode'));
      });
  }

  static List<VideoRow> files(VideoRow item) {
    final extra = item['additional'];
    if (extra is! Map || extra['file'] == null) return [];
    return _rows(extra['file'], ids: true);
  }

  Future<VideoRow> fileInfo(int file) async {
    final data = _map(await _post(
        'Video', 'getinfo', {'id': file, 'additional': '["file"]'}));
    final videos = _rows(data['filevideos']);
    if (videos.length != 1) throw const VideoStationError('file info');
    final media = _rows(_map(videos.single['additional'])['file']);
    if (media.length != 1) throw const VideoStationError('file info');
    return {...media.single, 'id': file};
  }

  Future<List<VideoRow>> tracks(int file) async =>
      _rows(_map(await _post('AudioTrack', 'list', {'id': file}))['trackinfo']);
  Future<List<VideoRow>> subtitles(int file) async =>
      _rows(await _post('Subtitle', 'list', {'id': file}), ids: true);

  Future<Uint8List> _bytes(
      String name, String method, Map<String, Object> args, int limit) async {
    final fields = await _params(name, method, args);
    try {
      final r = await _dio.get<ResponseBody>(_url(name),
          queryParameters: fields,
          options: Options(
              responseType: ResponseType.stream, followRedirects: false));
      final bytes = BytesBuilder(copy: false);
      await for (final chunk in r.data!.stream) {
        if (bytes.length + chunk.length > limit) {
          throw VideoStationError('$name size');
        }
        bytes.add(chunk);
      }
      final b = bytes.takeBytes();
      if (b.isEmpty) throw VideoStationError('$name empty');
      if (b.first == 123) {
        try {
          _unwrap(jsonDecode(utf8.decode(b)), name);
        } on FormatException {
          throw VideoStationError(name);
        }
      }
      return b;
    } on DioException {
      throw VideoStationError(name);
    }
  }

  Future<Uint8List> poster(VideoKind kind, int id) async {
    if (kind == VideoKind.recording || kind == VideoKind.episode) {
      throw ArgumentError('poster');
    }
    final bytes = await _bytes(
        'Poster', 'getimage', {'id': id, 'type': kind.type}, 8388608);
    if (bytes.length < 8 ||
        !(bytes[0] == 137 &&
                bytes[1] == 80 &&
                bytes[2] == 78 &&
                bytes[3] == 71 ||
            bytes[0] == 255 && bytes[1] == 216 && bytes[2] == 255)) {
      throw const VideoStationError('poster format');
    }
    return bytes;
  }

  Future<Uint8List> subtitle(int file, int track) async {
    final bytes = await _bytes(
        'Subtitle', 'get', {'id': file, 'subtitle_id': track}, 2097152);
    if (!utf8.decode(bytes, allowMalformed: true).contains('-->')) {
      throw const VideoStationError('subtitle format');
    }
    return bytes;
  }

  Future<List<VideoRow>> collections() async {
    final rows = <VideoRow>[];
    int offset = 0;
    while (true) {
      final page =
          await _page('Collection', 'list', 'collections', offset, 100, {});
      rows.addAll(page.rows);
      if (!page.more) return rows;
      offset = page.next;
    }
  }

  Future<VideoPage> collectionVideos(int collectionId,
          {int offset = 0, int limit = 40}) =>
      _page('Collection', 'video_list', 'videos', offset, limit,
          {'id': collectionId, 'additional': '["file"]'});

  /// Read-only status lookup. Does not mutate NAS watch records.
  Future<VideoRow?> watchStatus(VideoKind kind, int id) async {
    if (kind == VideoKind.recording) throw ArgumentError('recording');
    final data =
        await _post('WatchStatus', 'getinfo', {'id': id, 'type': kind.type});
    if (data == null) return null;
    return _map(data);
  }

  Future<List<VideoRow>> castDevices() async {
    if (!await supports('ControllerDevice')) {
      throw const VideoStationError('ControllerDevice unavailable');
    }
    try {
      final r = await _dio.post('$_server/webapi/entry.cgi',
          data: {
            'api': _controllerDeviceApi,
            'method': 'list',
            'version': '1',
            'offset': '0',
            'limit': '50',
            '_sid': _sid,
          },
          options: Options(
              contentType: Headers.formUrlEncodedContentType,
              followRedirects: false));
      final data = _map(_unwrap(r.data, 'ControllerDevice.list'));
      return _rows(data['device'] ?? const []);
    } on DioException {
      throw const VideoStationError('ControllerDevice.list');
    }
  }

  Future<VideoStream> open(int file,
      {VideoQuality quality = VideoQuality.raw}) async {
    final isHls = quality != VideoQuality.raw;
    final expectedFormat = isHls ? 'hls' : 'raw';
    final data = _map(await _post('Streaming', 'open', {
      'id': file,
      'format': expectedFormat,
      'accept_format': expectedFormat,
      if (isHls) 'quality': quality.api,
    }));
    final id = data['stream_id'];
    if (id is! String || id.isEmpty) throw const VideoStationError('stream id');
    final args = {'id': id, 'format': expectedFormat};
    Future<void> release() async {
      await _post('Streaming', 'close', args);
    }

    if (data['format'] != expectedFormat) {
      await release();
      throw const VideoStationError('stream format');
    }
    final fields = await _params('Streaming', 'stream', args);
    return VideoStream._(
        Uri.parse(_url('Streaming'))
            .replace(queryParameters: fields)
            .toString(),
        release,
        hls: isHls);
  }
}
