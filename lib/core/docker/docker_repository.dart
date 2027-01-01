import 'dart:async';
import 'dart:convert';
import 'package:dio/dio.dart';
import '../api/management_capabilities.dart';
import '../packages/package_repository.dart';
import '../utils/session_error_helper.dart';
import 'docker_models.dart';

part 'docker_reads.dart';
part 'docker_extras.dart';

typedef DockerDiscovery = ({
  DockerService service,
  String? packageId,
  String? volume
});
typedef DockerList = ({List<DockerContainer> items, bool complete});

String _text(Object? value) => value is String ? value.trim() : '';
String _cleanNetworkText(Object? value) {
  final trimmed = _text(value);
  if (trimmed.length > 128 || _ctrlCharsPattern.hasMatch(trimmed)) return '';
  return trimmed;
}

String _required(Object? value) {
  final text = _text(value);
  if (text.isEmpty) throw const FormatException();
  return text;
}

Map _map(Object? value) {
  if (value is! Map) throw const FormatException();
  return value;
}

List _array(Object? value) {
  if (value is! List) throw const FormatException();
  return value;
}

// Project.list can omit external Compose projects. Never keep label values.
bool _noComposeLabels(Map row) {
  final config = row['Config'];
  final sources = [
    if (row.containsKey('Labels')) row['Labels'],
    if (row.containsKey('labels')) row['labels'],
    if (config is Map && config.containsKey('Labels')) config['Labels'],
  ];
  return sources.isNotEmpty &&
      sources.every((labels) =>
          labels is Map &&
          labels.keys.every((key) =>
              key is String &&
              !key.toLowerCase().startsWith('com.docker.compose.')));
}

typedef DockerNetwork = ({
  String name,
  String driver,
  String subnet,
  String gateway,
  int? members,
});

class DockerNetworkSession {
  DockerNetworkSession._(this._repo);
  final DockerRepository _repo;
  static const _api = 'SYNO.Docker.Network';
  CancelToken? _active;
  bool _closed = false;

  void close() {
    _closed = true;
    _active?.cancel();
  }

  DockerStatus failure(Object error) => _readFailure(error);

  Future<List<DockerNetwork>> load() async {
    if (_closed || _repo._closed || _active != null) {
      throw StateError('inactive');
    }
    final token = _active = CancelToken();
    _repo._readTokens.add(token);
    try {
      final info = await _repo._info(token, query: _api);
      if (token.isCancelled) throw token.cancelError!;
      if (managementCapability(info[_api], const {1}) == null) {
        throw Exception('code: 104');
      }
      final response = await _repo._dio.post(
          '${_repo._server}/webapi/entry.cgi',
          data: {
            'api': _api,
            'version': '1',
            'method': 'list',
            '_sid': _repo._sid,
          },
          options: Options(
              contentType: Headers.formUrlEncodedContentType,
              followRedirects: false),
          cancelToken: token);
      if (token.isCancelled) throw token.cancelError!;
      final rows = _array(_repo._data(response.data)['network']);
      return rows.take(500).map((value) {
        final row = _map(value);
        final name = _cleanNetworkText(row['name']);
        if (name.isEmpty) throw const FormatException();
        final containers = row['containers'];
        return (
          name: name,
          driver: _cleanNetworkText(row['driver']),
          subnet: _cleanNetworkText(row['subnet']),
          gateway: _cleanNetworkText(row['gateway']),
          members: containers is List ? containers.length : null,
        );
      }).toList(growable: false);
    } finally {
      _repo._readTokens.remove(token);
      _active = null;
    }
  }
}

class DockerRepository {
  DockerRepository(this._dio, this._server, this._sid);
  final Dio _dio;
  final String _server, _sid;
  static const _container = 'SYNO.Docker.Container',
      _resource = '$_container.Resource',
      _project = 'SYNO.Docker.Project';
  static const _apis = [_container, _resource, _project];
  final _json = <String, bool>{};
  CancelToken _token = CancelToken();
  PackageRepository? _packages;
  bool _closed = false;
  CancelToken _sampling = CancelToken();
  void cancelResources() {
    _sampling.cancel();
    if (!_closed) _sampling = CancelToken();
  }

  final _readTokens = <CancelToken>{};
  void cancel() {
    for (final token in _readTokens.toList()) {
      token.cancel();
    }
    _readTokens.clear();
    _packages?.close();
    _packages = null;
    _token.cancel();
    cancelResources();
    _json.clear();
    if (!_closed) _token = CancelToken();
  }

  void close() {
    _closed = true;
    cancel();
  }

  Map _data(Object? response) {
    final body = _map(response);
    if (body['success'] == true) return _map(body['data']);
    final code = int.tryParse('${_map(body["error"])["code"]}');
    if (code == null) throw const FormatException();
    throw Exception('code: $code');
  }

  Future<DockerDiscovery> discover() async {
    cancel();
    if (_closed) throw StateError('closed');
    final token = _token;
    bool listed = false;
    Future<NasPackage?> installed() async {
      try {
        final packages = _packages = PackageRepository(_dio, _server, _sid);
        final result = await packages.list();
        listed = result.complete;
        return result.find('ContainerManager') ?? result.find('Docker');
      } catch (e) {
        if (SynologyErrorHelper.isSessionExpired(e)) rethrow;
        return null;
      } finally {
        if (token == _token) {
          _packages?.close();
          _packages = null;
        }
      }
    }

    final Map info;
    final NasPackage? package;
    try {
      (package, info) = await (installed(), _info(token)).wait;
    } on ParallelWaitError<(NasPackage?, Map?),
        (AsyncError?, AsyncError?)> catch (e) {
      // installed() only propagates expired sessions. Never let an earlier
      // API.Info failure mask the authentication refresh.
      final failure = e.errors.$1 ?? e.errors.$2!;
      Error.throwWithStackTrace(failure.error, failure.stackTrace);
    }
    if (token.isCancelled) throw StateError('cancelled');
    for (final api in _apis) {
      final selected = managementCapability(info[api], const {1});
      if (selected != null) _json[api] = selected.json;
    }
    final service = switch (package?.status) {
      PackageStatus.running => DockerService.running,
      PackageStatus.stopped => DockerService.stopped,
      null when listed && !_apis.any(info.containsKey) => DockerService.missing,
      _ => DockerService.unknown
    };
    final volume = RegExp(r'^/?(volume\d+)(?:/|$)')
        .firstMatch(package?.location ?? '')?[1];
    return (
      service: service,
      packageId: package?.id,
      volume: volume == null ? null : '/$volume'
    );
  }

  DockerNetworkSession openNetworks() => DockerNetworkSession._(this);

  Future<Map> _info(CancelToken token, {String? query}) async {
    final response = await _dio.get('$_server/webapi/query.cgi',
        queryParameters: {
          'api': 'SYNO.API.Info',
          'version': 1,
          'method': 'query',
          'query': query ?? _apis.join(',')
        },
        options: Options(followRedirects: false),
        cancelToken: token);
    return _data(response.data);
  }

  Future<Map> _read(String api, {int offset = 0}) async {
    final json = _json[api];
    if (json == null) throw Exception('code: 104');
    final response = await _dio.post('$_server/webapi/entry.cgi',
        data: {
          'api': api,
          'version': '1',
          'method': api == _resource ? 'get' : 'list',
          '_sid': _sid,
          if (api == _container) ...{
            'offset': '$offset',
            'limit': '100',
            'type': json ? jsonEncode('all') : 'all'
          }
        },
        options: Options(
            contentType: Headers.formUrlEncodedContentType,
            followRedirects: false),
        cancelToken: api == _resource ? _sampling : _token);
    return _data(response.data);
  }

  Future<void> submit(DockerContainer item, DockerAction action) async {
    final json = _json[_container];
    if (json == null || _closed) throw StateError('unavailable');
    final response = await _dio.post('$_server/webapi/entry.cgi',
        data: {
          'api': _container,
          'version': '1',
          'method': action.name,
          'name': json ? jsonEncode(item.name) : item.name,
          '_sid': _sid,
        },
        options: Options(
            contentType: Headers.formUrlEncodedContentType,
            followRedirects: false),
        cancelToken: _token);
    if (_map(response.data)['success'] != true) _data(response.data);
  }

  Future<void> submitProject(
      DockerProject project, DockerProjectAction action) async {
    final json = _json[_project];
    if (json == null || _closed) throw StateError('unavailable');
    final response = await _dio.post('$_server/webapi/entry.cgi',
        data: {
          'api': _project,
          'version': '1',
          'method': action.name,
          'id': json ? jsonEncode(project.id) : project.id,
          '_sid': _sid,
        },
        options: Options(
            contentType: Headers.formUrlEncodedContentType,
            followRedirects: false),
        cancelToken: _token);
    // Non-JSON stream output must never be treated as confirmed success.
    if (response.data is! Map) throw const FormatException();
    if (_map(response.data)['success'] != true) _data(response.data);
  }

  Future<DockerList> containers() async {
    final token = _token;
    final items = <String, DockerContainer>{};
    int offset = 0;
    int? total;
    bool complete = false;
    // Bound even a server ignoring offset or reporting an unbounded collection.
    const maxRows = 2000;
    for (int page = 0; page < 20; page++) {
      if (token.isCancelled) throw StateError('cancelled');
      final data = await _read(_container, offset: offset);
      if (token.isCancelled) throw StateError('cancelled');
      final raw = _array(data['containers']);
      final previous = items.length;
      final remaining = maxRows - offset;
      for (final value in raw.take(remaining)) {
        final row = _map(value);
        final id = _required(row['id']);
        final name = _required(row['name']);
        final state = row['State'] is Map ? row['State'] as Map : const {};
        final health = state['Health'];
        final status = _text(state['Status']);
        items[id] = items.containsKey(id)
            ? DockerContainer(
                id: id,
                name: items[id]!.name,
                status: 'unknown',
                conflict: true)
            : DockerContainer(
                id: id,
                name: name,
                noComposeLabels: _noComposeLabels(row),
                isPackage: row['is_package'] is bool
                    ? row['is_package'] as bool
                    : null,
                startedAt: DateTime.tryParse(_text(state['StartedAt'])),
                image: _text(row['image']),
                status: (status.isEmpty ? _text(row['status']) : status)
                    .toLowerCase(),
                health:
                    health is Map ? _text(health['Status']).toLowerCase() : '',
                exitCode: int.tryParse('${state["ExitCode"]}'));
      }
      if (raw.length > remaining) break;
      offset += raw.length;
      final count = data['total'];
      if (count is int && count >= 0) {
        if (total != null && count != total) break;
        total = count;
      }
      final more = data['has_more'];
      if (offset == 0 && (more == true || (total ?? 0) > 0)) {
        throw const FormatException();
      }
      if (more != true && (total == null || offset >= total)) {
        complete = offset == items.length &&
            (total == null ? more == false : offset == total);
        break;
      }
      if (previous == items.length || more == false || offset >= maxRows) break;
    }
    return (
      items: List<DockerContainer>.unmodifiable(items.values),
      complete: complete
    );
  }

  Future<List<DockerProject>> projects() async {
    final data = await _read(_project);
    return List.unmodifiable(data.entries.map((entry) {
      final row = _map(entry.value);
      final id = _required(row['id'] ?? entry.key);
      if (id != entry.key) throw const FormatException();
      return DockerProject(
          id: id,
          name: _required(row['name']),
          status: _text(row['status']).toUpperCase(),
          containerIds: List.unmodifiable(
              _array(row['containerIds']).map(_required).toSet()));
    }));
  }

  Future<List<DockerResource>> resources() async {
    final data = await _read(_resource);
    num? number(Object? value) =>
        value is num && value.isFinite && value >= 0 ? value : null;
    return List.unmodifiable(_array(data['resources']).map((value) {
      final row = _map(value);
      return DockerResource(
          name: _required(row['name']),
          cpu: number(row['cpu'])?.toDouble(),
          memory: number(row['memory'])?.toInt());
    }));
  }
}
