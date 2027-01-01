part of 'docker_repository.dart';

extension DockerExtras on DockerRepository {
  DockerImageDetailSession openImageDetail(String identity) =>
      DockerImageDetailSession._(this, identity);

  DockerEventLogSession openEventLogs(
          {String level = '', String keyword = ''}) =>
      DockerEventLogSession._(this, level: level, keyword: keyword);

  DockerRegistrySession openRegistry() => DockerRegistrySession._(this);

  DockerGpuSession openGpuInfo() => DockerGpuSession._(this);
}

typedef DockerImageDetail = ({
  List<String> ports,
  List<String> volumes,
  int? size,
  int? virtualSize,
});

typedef DockerEventLog = ({
  String event,
  String level,
  String logType,
  String timeText,
  DateTime? timestamp,
});

typedef DockerEventLogPage = ({
  List<DockerEventLog> rows,
  int? infoCount,
  int? warnCount,
  int? errorCount,
  bool more,
  bool first,
});

class DockerRegistryRemoteException implements Exception {
  const DockerRegistryRemoteException();
}

typedef DockerRegistry = ({String name, String url, bool using});

typedef DockerRegistrySnapshot = ({
  List<DockerRegistry> registries,
  String using,
});

typedef DockerRegistryResult = ({
  String name,
  String description,
  int? stars,
  bool official,
});

typedef DockerGpuInfo = ({
  bool? modelSupported,
  bool? detected,
  bool? compatible,
  String driverVersion,
  String cudaVersion,
});

final _imageIdentityPattern = RegExp(r'^[a-zA-Z0-9:._/@+-]{1,256}$');
final _eventTimeIsoPattern = RegExp(
    r'^\d{4}-\d\d-\d\d[T ]\d\d:\d\d:\d\d(?:\.\d+)?(?:Z|[+-]\d\d:\d\d)?$');
final _eventEpochPattern = RegExp(r'^\d{1,10}$');
final _gpuVersionPattern = RegExp(r'^[a-zA-Z0-9._-]{1,32}$');

int? _nonNegInt(Object? value) => value is int && value >= 0 ? value : null;

String _cleanEventType(Object? value) {
  final trimmed = _text(value);
  if (trimmed.isEmpty ||
      trimmed.length > 64 ||
      trimmed.contains('://') ||
      _ctrlCharsPattern.hasMatch(trimmed)) {
    return '';
  }
  return trimmed;
}

String _cleanGpuVersion(Object? value) {
  final trimmed = _text(value);
  return _gpuVersionPattern.hasMatch(trimmed) ? trimmed : '';
}

String _sanitizeRegistryUrl(Object? value) {
  final trimmed = _text(value);
  if (trimmed.isEmpty ||
      trimmed.length > 256 ||
      _ctrlCharsPattern.hasMatch(trimmed)) {
    return '';
  }
  final uri = Uri.tryParse(trimmed);
  if (uri == null ||
      !const {'http', 'https'}.contains(uri.scheme) ||
      uri.host.isEmpty ||
      uri.userInfo.isNotEmpty) {
    return '';
  }
  return '${uri.scheme}://${uri.host}${uri.hasPort ? ':${uri.port}' : ''}';
}

DockerImageDetail _parseImageDetail(Map data) {
  // Never read or retain environment variables, startup commands, or entrypoints.
  final ports = <String>{};
  void addPort(String value) {
    if (ports.length >= 50) return;
    final match = _portKeyPattern.firstMatch(value.trim());
    if (match == null) return;
    final proto = (match.group(2) ?? 'tcp').toLowerCase();
    ports.add('${match.group(1)!}/$proto');
  }

  final rawPorts = data['ports'];
  if (rawPorts is List) {
    for (final item in rawPorts) {
      if (ports.length >= 50) break;
      if (item is String) {
        addPort(item);
      } else if (item is int && _hostPortPattern.hasMatch('$item')) {
        ports.add('$item/tcp');
      }
    }
  } else if (rawPorts is Map) {
    for (final key in rawPorts.keys) {
      if (ports.length >= 50) break;
      if (key is String) addPort(key);
    }
  }

  final volumes = <String>{};
  final rawVolumes = data['volumes'];
  if (rawVolumes is List) {
    for (final item in rawVolumes) {
      if (volumes.length >= 50) break;
      final dest = _sanitizeDest(item);
      if (dest.isNotEmpty) volumes.add(dest);
    }
  } else if (rawVolumes is Map) {
    for (final key in rawVolumes.keys) {
      if (volumes.length >= 50) break;
      final dest = _sanitizeDest(key);
      if (dest.isNotEmpty) volumes.add(dest);
    }
  }

  return (
    ports: List<String>.unmodifiable(ports),
    volumes: List<String>.unmodifiable(volumes),
    size: _nonNegInt(data['size']),
    virtualSize: _nonNegInt(data['virtual_size']),
  );
}

DockerGpuInfo _parseGpuInfo(Map data) => (
      modelSupported: data['is_model_support_gpu'] is bool
          ? data['is_model_support_gpu'] as bool
          : null,
      detected: data['is_gpu_detected'] is bool
          ? data['is_gpu_detected'] as bool
          : null,
      compatible: data['is_gpu_compatible'] is bool
          ? data['is_gpu_compatible'] as bool
          : null,
      driverVersion: _cleanGpuVersion(data['driver_version']),
      cudaVersion: _cleanGpuVersion(data['cuda_version']),
    );

/// On-demand sanitized reader for `SYNO.Docker.Image · get`.
class DockerImageDetailSession {
  DockerImageDetailSession._(this._repo, this._identity);
  final DockerRepository _repo;
  final String _identity;
  static const _api = 'SYNO.Docker.Image';
  CancelToken? _active;
  bool _closed = false;

  static bool canRead(String identity) {
    final id = identity.trim();
    return id.isNotEmpty &&
        !id.contains('..') &&
        !id.startsWith('/') &&
        !id.startsWith('-') &&
        _imageIdentityPattern.hasMatch(id);
  }

  void close() {
    _closed = true;
    _active?.cancel();
  }

  DockerStatus failure(Object error) => _readFailure(error);

  Future<DockerImageDetail> load() async {
    final id = _identity.trim();
    if (!canRead(id)) throw StateError('invalid identity');
    final repo = _repo;
    if (_closed || repo._closed || _active != null) {
      throw StateError('inactive');
    }
    final token = _active = CancelToken();
    repo._readTokens.add(token);
    try {
      final info = await repo._info(token, query: _api);
      if (token.isCancelled) throw token.cancelError ?? StateError('cancelled');
      final cap = managementCapability(info[_api], const {1});
      if (cap == null) throw Exception('code: 104');
      final response = await repo._dio.post(
        '${repo._server}/webapi/entry.cgi',
        data: {
          'api': _api,
          'version': '1',
          'method': 'get',
          'identity': cap.json ? jsonEncode(id) : id,
          '_sid': repo._sid,
        },
        options: Options(
          contentType: Headers.formUrlEncodedContentType,
          followRedirects: false,
        ),
        cancelToken: token,
      );
      if (token.isCancelled) throw token.cancelError ?? StateError('cancelled');
      return _parseImageDetail(repo._data(response.data));
    } finally {
      repo._readTokens.remove(token);
      _active = null;
    }
  }
}

/// On-demand paginated reader for `SYNO.Docker.Log · list`.
class DockerEventLogSession {
  DockerEventLogSession._(this._repo, {String level = '', String keyword = ''})
      : _level = const {'', 'info', 'warn', 'error'}
                .contains(level.trim().toLowerCase())
            ? level.trim().toLowerCase()
            : '',
        _keyword = _cleanKeyword(keyword);

  final DockerRepository _repo;
  final String _level;
  final String _keyword;
  static const _api = 'SYNO.Docker.Log';
  int _offset = 0;
  CancelToken? _active;
  bool _closed = false;

  static String _cleanKeyword(String value) {
    final cleaned = value.trim().replaceAll(_ctrlCharsPattern, '');
    return cleaned.length > 100 ? cleaned.substring(0, 100) : cleaned;
  }

  void close() {
    _closed = true;
    _active?.cancel();
  }

  DockerStatus failure(Object error) => _readFailure(error);

  Future<DockerEventLogPage> next() async {
    final repo = _repo;
    if (_closed || repo._closed || _active != null) {
      throw StateError('inactive');
    }
    final token = _active = CancelToken();
    repo._readTokens.add(token);
    try {
      final info = await repo._info(token, query: _api);
      if (token.isCancelled) throw token.cancelError ?? StateError('cancelled');
      final cap = managementCapability(info[_api], const {1});
      if (cap == null) throw Exception('code: 104');
      String encode(String v) => cap.json ? jsonEncode(v) : v;
      final response = await repo._dio.post(
        '${repo._server}/webapi/entry.cgi',
        data: {
          'api': _api,
          'version': '1',
          'method': 'list',
          'action': encode('load'),
          'offset': '$_offset',
          'limit': '50',
          'sort_by': encode('time'),
          'sort_dir': encode('DESC'),
          'loglevel': encode(_level),
          'filter_content': encode(_keyword),
          'datefrom': encode(''),
          'dateto': encode(''),
          '_sid': repo._sid,
        },
        options: Options(
          contentType: Headers.formUrlEncodedContentType,
          followRedirects: false,
        ),
        cancelToken: token,
      );
      if (token.isCancelled) throw token.cancelError ?? StateError('cancelled');
      final data = repo._data(response.data);
      final source = _array(data['logs']);
      final total = data['total'];
      if (source.isEmpty &&
          (data['has_more'] == true || (total is int && total > _offset))) {
        throw const FormatException();
      }
      final rows = <DockerEventLog>[];
      // Never retain account/user fields or raw log maps.
      for (final value in source.take(50)) {
        final row = _map(value);
        final rawLevel = _text(row['level']).toLowerCase();
        final level = switch (rawLevel) {
          'warning' => 'warn',
          'err' => 'error',
          'info' || 'warn' || 'error' => rawLevel,
          _ => '',
        };
        final rawTime = row['time'];
        String timeText = '';
        DateTime? timestamp;
        if (rawTime is String) {
          final trimmed = rawTime.trim();
          if (trimmed.length <= 35 && _eventTimeIsoPattern.hasMatch(trimmed)) {
            timeText = trimmed;
          } else if (_eventEpochPattern.hasMatch(trimmed)) {
            final sec = int.tryParse(trimmed);
            if (sec != null && sec >= 1 && sec <= 4102444800) {
              timestamp = DateTime.fromMillisecondsSinceEpoch(sec * 1000);
            }
          }
        } else if (rawTime is int && rawTime >= 1 && rawTime <= 4102444800) {
          timestamp = DateTime.fromMillisecondsSinceEpoch(rawTime * 1000);
        }
        rows.add((
          event: _sanitizeLogText(row['event']),
          level: level,
          logType: _cleanEventType(row['log_type']),
          timeText: timeText,
          timestamp: timestamp,
        ));
      }
      final first = _offset == 0;
      _offset += source.length.clamp(0, 50);
      final more = (source.length > 50 ||
              data['has_more'] == true ||
              (data['has_more'] != false &&
                  (total is int ? total > _offset : source.length == 50))) &&
          rows.isNotEmpty &&
          _offset < 2000;
      return (
        rows: List<DockerEventLog>.unmodifiable(rows),
        infoCount: _nonNegInt(data['info_count']),
        warnCount: _nonNegInt(data['warn_count']),
        errorCount: _nonNegInt(data['error_count']),
        more: more,
        first: first,
      );
    } finally {
      repo._readTokens.remove(token);
      _active = null;
    }
  }
}

/// On-demand read-only reader for `SYNO.Docker.Registry · get / search`.
class DockerRegistrySession {
  DockerRegistrySession._(this._repo);
  final DockerRepository _repo;
  static const _api = 'SYNO.Docker.Registry';
  CancelToken? _listActive;
  CancelToken? _searchActive;
  bool _closed = false;

  void cancelSearch() {
    _searchActive?.cancel();
  }

  void close() {
    _closed = true;
    _listActive?.cancel();
    _searchActive?.cancel();
  }

  DockerStatus failure(Object error) => _readFailure(error);

  Future<({int version, bool json})> _discover(CancelToken token) async {
    final info = await _repo._info(token, query: _api);
    if (token.isCancelled) throw token.cancelError ?? StateError('cancelled');
    final cap = managementCapability(info[_api], const {1, 2});
    if (cap == null) throw Exception('code: 104');
    return cap;
  }

  Future<DockerRegistrySnapshot> loadRegistries() async {
    final repo = _repo;
    if (_closed || repo._closed) throw StateError('inactive');
    _listActive?.cancel();
    final token = _listActive = CancelToken();
    repo._readTokens.add(token);
    try {
      final cap = await _discover(token);
      final response = await repo._dio.post(
        '${repo._server}/webapi/entry.cgi',
        data: {
          'api': _api,
          'version': '${cap.version}',
          'method': 'get',
          'offset': '0',
          'limit': '50',
          '_sid': repo._sid,
        },
        options: Options(
          contentType: Headers.formUrlEncodedContentType,
          followRedirects: false,
        ),
        cancelToken: token,
      );
      if (token.isCancelled) throw token.cancelError ?? StateError('cancelled');
      final data = repo._data(response.data);
      final usingName = _cleanNetworkText(data['using']);
      final source = _array(data['registries']);
      // Never read or retain credentials, account names, tokens, or emails.
      final registries = source.take(100).map((value) {
        final row = _map(value);
        final name = _cleanNetworkText(row['name']);
        if (name.isEmpty) throw const FormatException();
        return (
          name: name,
          url: _sanitizeRegistryUrl(row['url']),
          using: usingName.isNotEmpty && name == usingName,
        );
      }).toList(growable: false);
      return (
        registries: List<DockerRegistry>.unmodifiable(registries),
        using: usingName,
      );
    } finally {
      repo._readTokens.remove(token);
      if (identical(_listActive, token)) _listActive = null;
    }
  }

  Future<List<DockerRegistryResult>> search(String query) async {
    final cleaned = query.trim().replaceAll(_ctrlCharsPattern, '');
    final q = cleaned.length > 100 ? cleaned.substring(0, 100) : cleaned;
    if (q.isEmpty) throw ArgumentError('empty query');
    final repo = _repo;
    if (_closed || repo._closed) throw StateError('inactive');
    _searchActive?.cancel();
    final token = _searchActive = CancelToken();
    repo._readTokens.add(token);
    try {
      final cap = await _discover(token);
      String encode(String v) => cap.json ? jsonEncode(v) : v;
      final response = await repo._dio.post(
        '${repo._server}/webapi/entry.cgi',
        data: {
          'api': _api,
          'version': '${cap.version}',
          'method': 'search',
          'q': encode(q),
          'offset': '0',
          'limit': '50',
          'page_size': '50',
          '_sid': repo._sid,
        },
        options: Options(
          contentType: Headers.formUrlEncodedContentType,
          followRedirects: false,
        ),
        cancelToken: token,
      );
      if (token.isCancelled) throw token.cancelError ?? StateError('cancelled');
      final body = response.data;
      if (body is Map && body['success'] != true && body['error'] is Map) {
        final code = int.tryParse('${(body['error'] as Map)['code']}');
        if (code == 1052) throw const DockerRegistryRemoteException();
      }
      final data = repo._data(body);
      final source = _array(
        data['data'] ?? data['results'] ?? data['repositories'],
      );
      final rows = <DockerRegistryResult>[];
      for (final value in source.take(50)) {
        if (value is! Map) continue;
        final name = _cleanNetworkText(value['name']);
        if (name.isEmpty || name.contains('://')) continue;
        final rawDesc = _sanitizeLogText(value['description']);
        final description =
            rawDesc.length > 240 ? '${rawDesc.substring(0, 240)}…' : rawDesc;
        final rawStars = value['star_count'] ?? value['stars'];
        rows.add((
          name: name,
          description: description,
          stars: rawStars is int && rawStars >= 0 ? rawStars : null,
          official: value['is_official'] == true,
        ));
      }
      if (source.isNotEmpty && rows.isEmpty) throw const FormatException();
      return List<DockerRegistryResult>.unmodifiable(rows);
    } finally {
      repo._readTokens.remove(token);
      if (identical(_searchActive, token)) _searchActive = null;
    }
  }
}

/// On-demand read-only reader for `SYNO.Docker.Utils · get_gpu_info`.
class DockerGpuSession {
  DockerGpuSession._(this._repo);
  final DockerRepository _repo;
  static const _api = 'SYNO.Docker.Utils';
  CancelToken? _active;
  bool _closed = false;

  void close() {
    _closed = true;
    _active?.cancel();
  }

  DockerStatus failure(Object error) => _readFailure(error);

  Future<DockerGpuInfo> load() async {
    final repo = _repo;
    if (_closed || repo._closed || _active != null) {
      throw StateError('inactive');
    }
    final token = _active = CancelToken();
    repo._readTokens.add(token);
    try {
      final info = await repo._info(token, query: _api);
      if (token.isCancelled) throw token.cancelError ?? StateError('cancelled');
      final cap = managementCapability(info[_api], const {1});
      if (cap == null) throw Exception('code: 104');
      final response = await repo._dio.post(
        '${repo._server}/webapi/entry.cgi',
        data: {
          'api': _api,
          'version': '1',
          'method': 'get_gpu_info',
          '_sid': repo._sid,
        },
        options: Options(
          contentType: Headers.formUrlEncodedContentType,
          followRedirects: false,
        ),
        cancelToken: token,
      );
      if (token.isCancelled) throw token.cancelError ?? StateError('cancelled');
      return _parseGpuInfo(repo._data(response.data));
    } finally {
      repo._readTokens.remove(token);
      _active = null;
    }
  }
}
