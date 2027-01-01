part of 'docker_repository.dart';

typedef DockerReadRow = ({String id, String title, String detail, int? bytes});
typedef DockerReadPage = ({List<DockerReadRow> rows, bool more, bool first});

extension DockerReads on DockerRepository {
  DockerReadSession openRead({DockerContainer? container}) =>
      DockerReadSession._(this, container);
  DockerDetailSession openDetail(DockerContainer container) =>
      DockerDetailSession._(this, container);
}

DockerStatus _readFailure(Object error) {
  if (SynologyErrorHelper.isSessionExpired(error)) {
    return DockerStatus.expired;
  }
  if (SynologyErrorHelper.isPermissionDenied(error)) {
    return DockerStatus.denied;
  }
  if (const {102, 103, 104}
      .contains(SynologyErrorHelper.parseErrorCode(error))) {
    return DockerStatus.unsupported;
  }
  return DockerStatus.failed;
}

final _portKeyPattern =
    RegExp(r'^(\d{1,5})(?:/(tcp|udp|sctp))?$', caseSensitive: false);
final _hostPortPattern = RegExp(r'^\d{1,5}$');
final _hostIpPattern = RegExp(r'^[0-9a-fA-F.:]{0,45}$');
final _netNamePattern = RegExp(r'^[a-zA-Z0-9_.:-]{1,64}$');
final _ctrlCharsPattern = RegExp(r'[\x00-\x1f\x7f]');
const _validRestartPolicies = {
  'no',
  'always',
  'on-failure',
  'unless-stopped',
};

String _sanitizeDest(Object? raw) {
  if (raw is! String) return '';
  final path = raw.trim();
  if (path.isEmpty ||
      !path.startsWith('/') ||
      path.length > 256 ||
      path.contains('..') ||
      path.contains('://') ||
      _ctrlCharsPattern.hasMatch(path)) {
    return '';
  }
  return path;
}

String _sanitizePortNum(Object? raw) {
  final text = raw is int ? '$raw' : (raw is String ? raw.trim() : '');
  return _hostPortPattern.hasMatch(text) ? text : '';
}

DockerContainerDetail _parseContainerDetail(Map data) {
  final details = data['details'] is Map ? data['details'] as Map : data;
  final profile = data['profile'] is Map ? data['profile'] as Map : const {};
  final hostConfig =
      details['HostConfig'] is Map ? details['HostConfig'] as Map : const {};

  // Ports (max 50)
  final ports = <DockerPortBinding>[];
  final portBindings = hostConfig['PortBindings'];
  if (portBindings is Map) {
    for (final entry in portBindings.entries) {
      if (ports.length >= 50) break;
      final key = entry.key is String ? (entry.key as String).trim() : '';
      final match = _portKeyPattern.firstMatch(key);
      if (match == null) continue;
      final cPort = match.group(1)!;
      final proto = (match.group(2) ?? 'tcp').toLowerCase();
      final value = entry.value;
      if (value is List && value.isNotEmpty) {
        for (final item in value) {
          if (ports.length >= 50) break;
          if (item is! Map) continue;
          final hostPort = _sanitizePortNum(item['HostPort']);
          final rawIp = item['HostIp'];
          final hostIp =
              rawIp is String && _hostIpPattern.hasMatch(rawIp.trim())
                  ? rawIp.trim()
                  : '';
          ports.add(DockerPortBinding(
            containerPort: cPort,
            protocol: proto,
            hostPort: hostPort,
            hostIp: hostIp,
          ));
        }
      } else {
        ports.add(DockerPortBinding(containerPort: cPort, protocol: proto));
      }
    }
  } else if (profile['port_bindings'] is List) {
    for (final item in profile['port_bindings'] as List) {
      if (ports.length >= 50) break;
      if (item is! Map) continue;
      final cPort = _sanitizePortNum(item['container_port']);
      if (cPort.isEmpty) continue;
      final rawType = item['type'];
      final proto = rawType is String &&
              const {'tcp', 'udp', 'sctp'}.contains(rawType.toLowerCase())
          ? rawType.toLowerCase()
          : 'tcp';
      final hostPort = _sanitizePortNum(item['local_port']);
      ports.add(DockerPortBinding(
        containerPort: cPort,
        protocol: proto,
        hostPort: hostPort,
      ));
    }
  }

  // Mounts (max 50) - NEVER read Source, source, host_volume_file, or host paths.
  final mounts = <DockerMountSummary>[];
  final rawMounts = details['Mounts'];
  if (rawMounts is List) {
    for (final item in rawMounts) {
      if (mounts.length >= 50) break;
      if (item is! Map) continue;
      final rawType =
          item['Type'] is String ? (item['Type'] as String).toLowerCase() : '';
      final type = const {'bind', 'volume', 'tmpfs'}.contains(rawType)
          ? rawType
          : 'other';
      final dest = _sanitizeDest(item['Destination']);
      if (dest.isEmpty && type == 'other') continue;
      final rw = item['RW'];
      final mode = item['Mode'];
      final readOnly =
          rw == false || (mode is String && mode.trim().toLowerCase() == 'ro');
      mounts.add(DockerMountSummary(
        type: type,
        destination: dest,
        readOnly: readOnly,
      ));
    }
  } else if (profile['volume_bindings'] is List) {
    for (final item in profile['volume_bindings'] as List) {
      if (mounts.length >= 50) break;
      if (item is! Map) continue;
      final dest = _sanitizeDest(item['mount_point']);
      if (dest.isEmpty) continue;
      final mode = item['type'];
      mounts.add(DockerMountSummary(
        type: 'bind',
        destination: dest,
        readOnly: mode is String && mode.trim().toLowerCase() == 'ro',
      ));
    }
  }

  // Network & restart policy
  final rawMode = hostConfig['NetworkMode'];
  final networkMode =
      rawMode is String && _netNamePattern.hasMatch(rawMode.trim())
          ? rawMode.trim()
          : '';
  final networks = <String>[];
  final netSettings = details['NetworkSettings'];
  if (netSettings is Map && netSettings['Networks'] is Map) {
    for (final key in (netSettings['Networks'] as Map).keys) {
      if (networks.length >= 20) break;
      if (key is String && _netNamePattern.hasMatch(key.trim())) {
        networks.add(key.trim());
      }
    }
  }
  final restartCfg = hostConfig['RestartPolicy'];
  final rawPolicy = restartCfg is Map && restartCfg['Name'] is String
      ? (restartCfg['Name'] as String).trim().toLowerCase()
      : '';
  final restartPolicy = _validRestartPolicies.contains(rawPolicy)
      ? rawPolicy
      : profile['enable_restart_policy'] == true
          ? 'always'
          : '';

  return DockerContainerDetail(
    ports: List.unmodifiable(ports),
    mounts: List.unmodifiable(mounts),
    networkMode: networkMode,
    networks: List.unmodifiable(networks),
    restartPolicy: restartPolicy,
  );
}

typedef DockerProcess = ({int pid, num? cpu, num? memory, num? memoryPercent});

final _containerName = RegExp(r'^[a-zA-Z0-9][a-zA-Z0-9_.-]{0,127}$');
final _decimal = RegExp(r'^\d+(?:\.\d+)?$');

num? _processMetric(Object? value) {
  if (value is String && value.length <= 32 && _decimal.hasMatch(value)) {
    value = num.tryParse(value);
  }
  return value is num && value.isFinite && value >= 0 ? value : null;
}

List<DockerProcess> _parseProcesses(Map data) {
  final source = _array(data['processes']);
  final rows = <DockerProcess>[];
  final seen = <int>{};
  // Never retain command lines, start strings or the original maps.
  for (final row in source.take(2000)) {
    if (row is! Map) continue;
    final pid = _processMetric(row['pid']);
    if (pid is! int || pid == 0 || !seen.add(pid)) continue;
    rows.add((
      pid: pid,
      cpu: _processMetric(row['cpu']),
      memory: _processMetric(row['memory']),
      memoryPercent: _processMetric(row['memoryPercent'])
    ));
  }
  if (rows.isEmpty &&
      (source.isNotEmpty || (_processMetric(data['total']) ?? 0) > 0)) {
    throw const FormatException();
  }
  return List.unmodifiable(rows);
}

/// Owned by one open container config or process sheet.
class DockerDetailSession {
  DockerDetailSession._(this._repo, this._item);
  final DockerRepository _repo;
  final DockerContainer _item;
  CancelToken? _active;
  bool _closed = false;

  void close() {
    _closed = true;
    _active?.cancel();
  }

  DockerStatus failure(Object error) => _readFailure(error);

  Future<DockerContainerDetail> load() => _load('get', _parseContainerDetail);

  static bool canReadProcesses(DockerContainer item) =>
      !item.conflict && _containerName.hasMatch(item.name);

  Future<List<DockerProcess>> loadProcesses() async {
    if (!canReadProcesses(_item)) throw StateError('invalid target');
    return _load('get_process', _parseProcesses);
  }

  Future<T> _load<T>(String method, T Function(Map) parse) async {
    final repo = _repo;
    if (_closed || repo._closed || _active != null) {
      throw StateError('inactive');
    }
    final token = _active = CancelToken();
    repo._readTokens.add(token);
    try {
      final info = await repo._dio.get('${repo._server}/webapi/query.cgi',
          queryParameters: {
            'api': 'SYNO.API.Info',
            'version': 1,
            'method': 'query',
            'query': DockerRepository._container
          },
          options: Options(followRedirects: false),
          cancelToken: token);
      if (token.isCancelled) throw StateError('cancelled');
      final cap = managementCapability(
          repo._data(info.data)[DockerRepository._container], const {1});
      if (cap == null || (method == 'get_process' && !cap.json)) {
        throw Exception('code: 104');
      }
      final response = await repo._dio.post('${repo._server}/webapi/entry.cgi',
          data: {
            'api': DockerRepository._container,
            'version': '1',
            'method': method,
            'name': cap.json ? jsonEncode(_item.name) : _item.name,
            '_sid': repo._sid,
          },
          options: Options(
              contentType: Headers.formUrlEncodedContentType,
              followRedirects: false),
          cancelToken: token);
      if (token.isCancelled) throw StateError('cancelled');
      return parse(repo._data(response.data));
    } finally {
      repo._readTokens.remove(token);
      _active = null;
    }
  }
}

final _ansiEscapePattern = RegExp(r'\x1b\[[0-9;?]*[ -/]*[@-~]');
final _logCtrlCharsPattern = RegExp(r'[\x00-\x08\x0b-\x1f\x7f]');
final _logQuerySecretPattern = RegExp(
    r'([?&](?:_sid|sid|synotoken|password|passwd|token|api_key|apikey|secret)=)[^&#\s]+',
    caseSensitive: false);
const _logSecretKeys =
    r'password|passwd|pwd|secret|api[-_]?key|access_token|refresh_token|auth_token|token|synotoken|_sid';
final _logQuotedSecretPattern = RegExp(
    '((?:$_logSecretKeys|authorization|cookie)'
    r"""["']?\s*[:=]\s*)(["'])((?:\\.|(?!\2)[^\\\r\n])*)\2""",
    caseSensitive: false);
final _logCookiePattern = RegExp(
    r"""(\bcookie["']?\s*[:=][ \t]*)[^\s"'][^\r\n]*""",
    caseSensitive: false);
final _logKvSecretPattern = RegExp(
    '((?:$_logSecretKeys)'
    r"""["'\s]*[:=]["'\s]*)[^\s,"';&}\]]+""",
    caseSensitive: false);
final _logAuthHeaderPattern = RegExp(
    r"""(authorization["'\s]*:\s*(?:bearer|basic)\s+)[^\s,"';&}\]]+""",
    caseSensitive: false);

// Strip terminal escape sequences/control chars, mask common credentials,
// and bound displayed line length while keeping real diagnostic context.
String _sanitizeLogText(Object? raw) {
  if (raw is! String) return '';
  var text = raw
      .replaceAll(_ansiEscapePattern, '')
      .replaceAll(_logCtrlCharsPattern, '');
  text = text
      .replaceAllMapped(_logQuotedSecretPattern, (m) {
        final prefix = m[1]!;
        final scheme = prefix.toLowerCase().startsWith('authorization')
            ? RegExp(r'^(?:bearer|basic)\s+', caseSensitive: false)
                .firstMatch(m[3]!)
                ?.group(0)
            : null;
        return '$prefix${m[2]}${scheme ?? ''}***${m[2]}';
      })
      .replaceAllMapped(_logCookiePattern, (m) => '${m[1]}***')
      .replaceAllMapped(_logQuerySecretPattern, (m) => '${m[1]}***')
      .replaceAllMapped(_logAuthHeaderPattern, (m) => '${m[1]}***')
      .replaceAllMapped(_logKvSecretPattern, (m) => '${m[1]}***')
      .trim();
  if (text.isEmpty) return '';
  return text.length > 1000 ? '${text.substring(0, 1000)}…' : text;
}

String _logMetadata(Map row) {
  final created = row['created'];
  final stream = row['stream'];
  return [
    if (created is String &&
        created.length <= 35 &&
        RegExp(r'^\d{4}-\d\d-\d\d[T ]\d\d:\d\d:\d\d(?:\.\d+)?(?:Z|[+-]\d\d:\d\d)?$')
            .hasMatch(created))
      created,
    if (stream == 'stdout' || stream == 'stderr') stream,
  ].join(' · ');
}

DockerReadRow _imageRow(String id, Map row) {
  final size = row['size'];
  final tags = row['tags'];
  return (
    id: id,
    title: _text(row['repository']),
    detail: tags is List
        ? tags.take(20).map(_text).where((s) => s.isNotEmpty).join(', ')
        : '',
    bytes: size is int && size >= 0 ? size : null
  );
}

/// Owned by one open sheet. Keep only bounded identifiers across pages.
class DockerReadSession {
  DockerReadSession._(this._repo, this._item);
  final DockerRepository _repo;
  final DockerContainer? _item;
  final _seen = <String>{};
  int _offset = 0;
  CancelToken? _active;
  bool _closed = false;

  void close() {
    _closed = true;
    _active?.cancel();
    _seen.clear();
  }

  DockerStatus failure(Object error) => _readFailure(error);

  Future<DockerReadPage> next() async {
    final repo = _repo;
    if (_closed || repo._closed || _active != null) {
      throw StateError('inactive');
    }
    final token = _active = CancelToken();
    repo._readTokens.add(token);
    try {
      final logs = _item != null;
      final api = logs ? 'SYNO.Docker.Container.Log' : 'SYNO.Docker.Image';
      final info = await repo._dio.get('${repo._server}/webapi/query.cgi',
          queryParameters: {
            'api': 'SYNO.API.Info',
            'version': 1,
            'method': 'query',
            'query': api
          },
          options: Options(followRedirects: false),
          cancelToken: token);
      if (token.isCancelled) throw StateError('cancelled');
      final cap = managementCapability(repo._data(info.data)[api], const {1});
      if (cap == null) throw Exception('code: 104');
      String encode(String v) => cap.json ? jsonEncode(v) : v;
      final response = await repo._dio.post('${repo._server}/webapi/entry.cgi',
          data: {
            'api': api,
            'version': '1',
            'method': logs ? 'get' : 'list',
            '_sid': repo._sid,
            'offset': '$_offset',
            'limit': '50',
            if (logs) ...{
              'name': encode(_item!.name),
              'sort_dir': encode('DESC'),
              for (final key in ['from', 'to', 'level', 'keyword'])
                key: encode(''),
            } else
              'show_dsm': 'false'
          },
          options: Options(
              contentType: Headers.formUrlEncodedContentType,
              followRedirects: false),
          cancelToken: token);
      if (token.isCancelled) throw StateError('cancelled');
      final data = repo._data(response.data);
      final source = _array(data[logs ? 'logs' : 'images']);
      final total = data['total'];
      if (source.isEmpty &&
          (data['has_more'] == true || (total is int && total > _offset))) {
        throw const FormatException();
      }
      final rows = <DockerReadRow>[];
      final ids = <String>{};
      for (final value in source.take(50)) {
        final row = _map(value);
        final raw = row[logs ? 'docid' : 'id'];
        final id = logs && raw is int ? '$raw' : _required(raw);
        if (id.length > 256) throw const FormatException();
        if (_seen.contains(id) || !ids.add(id)) continue;
        rows.add(logs
            ? (
                id: id,
                title: _sanitizeLogText(row['text']),
                detail: _logMetadata(row),
                bytes: null
              )
            : _imageRow(id, row));
      }
      final first = _offset == 0;
      _seen.addAll(ids);
      _offset += source.length.clamp(0, 50);
      final more = source.length > 50 ||
          data['has_more'] == true ||
          (data['has_more'] != false &&
              (total is int ? total > _offset : source.length == 50));
      return (
        first: first,
        rows: List<DockerReadRow>.unmodifiable(rows),
        more: more && rows.isNotEmpty && _offset < 2000
      );
    } finally {
      repo._readTokens.remove(token);
      _active = null;
    }
  }
}
