import 'dart:convert';
import 'dart:typed_data';
import 'package:dio/dio.dart';
import '../api/nas_connection.dart';
import '../utils/session_error_helper.dart';

enum PackageStatus {
  running('运行中'),
  stopped('已停止'),
  pending('状态变更中'),
  unknown('状态未知');

  const PackageStatus(this.label);
  final String label;
}

class NasPackage {
  final String id, name, version, publisher, description;
  final String location, updateVersion;
  final bool hasUpdate;
  final List<String> dependencies;
  final Uint8List? icon;
  final PackageStatus status;
  final bool startable;
  const NasPackage._(
      this.id,
      this.name,
      this.version,
      this.publisher,
      this.description,
      this.status,
      this.startable,
      this.location,
      this.dependencies,
      this.icon,
      this.updateVersion,
      this.hasUpdate);

  static final _identifier = RegExp(r'^[a-zA-Z0-9][a-zA-Z0-9._+-]{0,127}$');
  static bool enabledFlag(Object? flag) =>
      flag == true || flag == 'true' || flag == 1;
  static Uint8List? _icon(Object? value) {
    if (value is! String || value.length > 350000) return null;
    final match =
        RegExp(r'^data:image/(?:png|jpeg|webp);base64,').firstMatch(value);
    if (match == null) return null;
    try {
      return base64Decode(value.substring(match.end));
    } on FormatException {
      return null;
    }
  }

  static bool _newer(String candidate, String installed) {
    // Compare the release first. The dash suffix is a DSM build number.
    final numeric =
        RegExp(r'^([0-9]{1,10}(?:\.[0-9]{1,10}){0,7})(?:-([0-9]{1,10}))?$');
    final next = numeric.firstMatch(candidate);
    final current = numeric.firstMatch(installed);
    if (next == null || current == null) return false;
    List<int> parts(RegExpMatch match) =>
        match[1]!.split('.').map(int.parse).toList();
    final a = parts(next), b = parts(current);
    for (int i = 0; i < a.length || i < b.length; i++) {
      final difference = (i < a.length ? a[i] : 0) - (i < b.length ? b[i] : 0);
      if (difference != 0) return difference > 0;
    }
    if (next[2] != null && current[2] != null) {
      return int.parse(next[2]!) > int.parse(current[2]!);
    }
    return false;
  }

  static NasPackage? parse(Object? raw, {String? candidate}) {
    if (raw is! Map) return null;
    final id = raw['id'];
    if (id is! String || !_identifier.hasMatch(id)) return null;
    final extra = raw['additional'];
    Object? field(String key) => (extra is Map ? extra[key] : null) ?? raw[key];
    String clean(Object? value) {
      if (value is! String ||
          RegExp(r'://|_sid\s*=|synotoken\s*=', caseSensitive: false)
              .hasMatch(value)) {
        return '';
      }
      return value.trim();
    }

    String text(String key) => clean(field(key));
    final installed = field('installed_info');
    Object? info(String key) =>
        field(key) ?? (installed is Map ? installed[key] : null);
    final location =
        clean(info('install_path') ?? info('install_volume') ?? info('volume'));
    final deps = info('install_dep_packages') ?? info('dependent_packages');
    final names = <String>{};
    for (final dep
        in deps is List ? deps : clean(deps).split(RegExp(r'[:;,\s]+'))) {
      final name = clean(dep is Map ? dep['id'] ?? dep['name'] : dep);
      if (_identifier.hasMatch(name)) names.add(name);
    }
    final ops = field('available_operation');
    final available = enabledFlag(field('has_update')) ||
        (ops is Map && enabledFlag(ops['upgrade'])) ||
        (ops is List && ops.contains('upgrade')) ||
        ops == 'upgrade';
    final offered = text('update_version');
    final version = text('version');
    final newer = _newer(offered, version)
        ? offered
        : candidate != null && _newer(candidate, version)
            ? candidate
            : '';
    final value = field('status');
    final code = value is Map ? value['status'] : value;
    final status = switch (code) {
      'running' || 'run' => PackageStatus.running,
      'stopped' || 'stop' => PackageStatus.stopped,
      'starting' ||
      'stopping' ||
      'installing' ||
      'upgrading' =>
        PackageStatus.pending,
      _ => PackageStatus.unknown
    };

    final stop = field('stoppable');
    final canControl = enabledFlag(field('startable')) &&
        (status != PackageStatus.running || stop == null || enabledFlag(stop));
    return NasPackage._(
        id,
        text('name').isEmpty ? id : text('name'),
        text('version'),
        text('maintainer').isEmpty ? text('distributor') : text('maintainer'),
        text('description'),
        status,
        canControl,
        location,
        List.unmodifiable(names),
        _icon(field('icon')),
        newer,
        available || newer.isNotEmpty);
  }

  bool matches(String query) => [id, name, publisher]
      .any((value) => value.toLowerCase().contains(query.trim().toLowerCase()));

  String? get action {
    if (!startable) return null;
    return switch (status) {
      PackageStatus.running => 'stop',
      PackageStatus.stopped => 'start',
      _ => null
    };
  }
}

class PackageList {
  final List<NasPackage> items;
  final bool control;
  const PackageList(this.items, this.control);
  NasPackage? find(String id) =>
      items.where((item) => item.id == id).firstOrNull;
}

class PackageRepository {
  PackageRepository(this._dio, this._server, this._sid);
  final Dio _dio;
  final String _server, _sid;
  final _cancel = CancelToken();
  static const _list = 'SYNO.Core.Package';
  static const _control = 'SYNO.Core.Package.Control';
  static const unavailable = '当前 DSM 未提供兼容的套件管理接口';
  int? _version;
  bool _canControl = false, _jsonId = false;
  PackageList? _snapshot;

  void close() => _cancel.cancel();

  Object? _data(dynamic body) {
    if (body is! Map) throw const FormatException();
    if (body['success'] == true) return body['data'];
    final error = body['error'];
    final code = error is Map ? int.tryParse('${error["code"]}') : null;
    if (code == null) throw const FormatException();
    if (const {102, 103, 104}.contains(code)) {
      throw const NasNotice(unavailable);
    }
    throw Exception('code: $code');
  }

  static int? _compatible(dynamic spec, int cap) {
    if (spec is! Map || spec['path'] != 'entry.cgi') return null;
    final min = int.tryParse('${spec["minVersion"] ?? 1}');
    final max = int.tryParse('${spec["maxVersion"]}');
    if (min == null || max == null || min < 1 || min > cap || max < min) {
      return null;
    }
    return max.clamp(min, cap);
  }

  Future<void> _discover() async {
    final response = await _dio.get('$_server/webapi/query.cgi',
        queryParameters: {
          'api': 'SYNO.API.Info',
          'version': 1,
          'method': 'query',
          'query': '$_list,$_control'
        },
        options: Options(followRedirects: false),
        cancelToken: _cancel);
    final info = _data(response.data);
    if (info is! Map) throw const FormatException();
    _version = _compatible(info[_list], 2);
    if (_version == null) throw const NasNotice(unavailable);
    final control = info[_control];
    _canControl = _compatible(control, 1) != null;
    _jsonId = _canControl && control['requestFormat'] == 'JSON';
  }

  Future<Object?> _post(Map<String, String> fields) async {
    final response = await _dio.post('$_server/webapi/entry.cgi',
        data: {...fields, '_sid': _sid},
        options: Options(
            followRedirects: false,
            contentType: Headers.formUrlEncodedContentType),
        cancelToken: _cancel);
    return _data(response.data);
  }

  // Only query the catalog on explicit request. Never submit install actions.
  Future<Map<String, String>?> catalog() async {
    const name = 'SYNO.Core.Package.Server';
    final response = await _dio.get('$_server/webapi/query.cgi',
        queryParameters: {
          'api': 'SYNO.API.Info',
          'version': 1,
          'method': 'query',
          'query': name
        },
        options: Options(followRedirects: false),
        cancelToken: _cancel);
    final info = _data(response.data);
    final version = _compatible(info is Map ? info[name] : null, 2);
    if (version == null) return null;
    final data = await _post({
      'api': name,
      'method': 'list',
      'version': '$version',
      'blforcereload': 'false',
      'blloadothers': 'false'
    });
    if (data is! Map || data['packages'] is! List) {
      throw const FormatException();
    }
    return {
      for (final row in data['packages'] as List)
        if (row is Map && row['id'] is String && row['version'] is String)
          row['id'] as String: row['version'] as String
    };
  }

  Map<String, String> _catalog = const {};
  Future<PackageList> list(
      {bool discover = false, Map<String, String>? catalog}) async {
    _snapshot = null;
    if (discover || _version == null) await _discover();
    Future<Object?> fetch(bool extended) => _post({
          'api': _list,
          'version': '$_version',
          'method': 'list',
          'ignore_hidden': 'true',
          'additional': jsonEncode([
            'status',
            'startable',
            'description',
            'maintainer',
            'distributor',
            if (extended) ...[
              'installed_info',
              'dependent_packages',
              'available_operation'
            ]
          ])
        });
    Object? data;
    try {
      data = await fetch(true);
    } catch (e) {
      if (SynologyErrorHelper.parseErrorCode(e) != 101) rethrow;
      data = await fetch(false);
    }
    if (data is! Map || data['packages'] is! List) {
      throw const FormatException();
    }
    final raw = data['packages'] as List;
    final byId = <String, NasPackage>{};
    final versions = catalog ?? _catalog;
    for (final row in raw) {
      final item = NasPackage.parse(row,
          candidate: row is Map ? versions[row['id']] : null);
      if (item == null) continue;
      if (byId.containsKey(item.id)) throw const FormatException();
      byId[item.id] = item;
    }
    if (raw.isNotEmpty && byId.isEmpty) throw const FormatException();
    final items = byId.values.toList()
      ..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
    _catalog = versions;
    return _snapshot = PackageList(List.unmodifiable(items), _canControl);
  }

  Future<void> control(NasPackage target) async {
    final method = target.action;
    if (!_canControl ||
        method == null ||
        !identical(_snapshot?.find(target.id), target)) {
      throw const NasNotice('套件状态已变化，请重新查看');
    }
    _snapshot = null;
    final data = await _post({
      'api': _control,
      'method': method,
      'version': '1',
      'id': _jsonId ? jsonEncode(target.id) : target.id
    });
    if (data is Map && (data['success'] == false || data['has_fail'] == true)) {
      throw const NasNotice('DSM 未完成操作，请刷新确认套件状态');
    }
  }
}
