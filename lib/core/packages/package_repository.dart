import 'dart:convert';
import 'dart:typed_data';
import 'package:dio/dio.dart';
import '../api/nas_connection.dart';
import '../api/management_capabilities.dart';
import 'package_catalog.dart';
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
  final bool dsmUpgrade;
  final String offeredVersion, sourceId, releaseNotes;
  bool get hasUpdate => dsmUpgrade || updateVersion.isNotEmpty;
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
      this.dsmUpgrade,
      this.offeredVersion,
      this.sourceId,
      this.releaseNotes);

  static NasPackage? parse(Object? raw, {String? candidate}) {
    if (raw is! Map) return null;
    final id = raw['id'];
    if (id is! String || !packageIdentifier.hasMatch(id)) return null;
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
      if (packageIdentifier.hasMatch(name)) names.add(name);
    }
    final ops = field('available_operation');
    final available = enabledFlag(field('has_update')) ||
        (ops is Map && enabledFlag(ops['upgrade'])) ||
        (ops is List && ops.contains('upgrade')) ||
        ops == 'upgrade';
    final offered = text('update_version');
    final version = text('version');
    final newer = comparePackageVersion(offered, version) == true
        ? offered
        : candidate != null && comparePackageVersion(candidate, version) == true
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

    final stop = info('stoppable');
    // A package may still expose legacy startable=true while forbidding control.
    final controls = [
      raw['ctl_stop'],
      if (extra is Map) extra['ctl_stop'],
      if (installed is Map) installed['ctl_stop']
    ].whereType<Object>();
    final canControl = enabledFlag(field('startable')) &&
        controls.every(
            (value) => enabledFlag(value) || value == 'yes' || value == '1') &&
        (status != PackageStatus.running || stop == null || enabledFlag(stop));
    return NasPackage._(
        id,
        text('name').isEmpty ? id : text('name'),
        text('version'),
        text('maintainer').isEmpty ? text('distributor') : text('maintainer'),
        packageText(field('description')),
        status,
        canControl,
        location,
        List.unmodifiable(names),
        packageIcon(field('icon')),
        newer,
        available,
        offered,
        text('source_id'),
        packageText(field('release_notes')));
  }

  // Keep the legacy list projection aligned with independent catalog refreshes.
  NasPackage withUpdateVersion(String value) => value == updateVersion
      ? this
      : NasPackage._(
          id,
          name,
          version,
          publisher,
          description,
          status,
          startable,
          location,
          dependencies,
          icon,
          value,
          dsmUpgrade,
          offeredVersion,
          sourceId,
          releaseNotes);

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
  final bool complete;
  const PackageList(this.items, this.control, {this.complete = true});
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
    _version = managementCapability(info[_list], const {1, 2})?.version;
    if (_version == null) throw const NasNotice(unavailable);
    final control = managementCapability(info[_control], const {1});
    _canControl = control != null;
    _jsonId = control?.json ?? false;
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
  Future<Map<String, String>?> catalog() async =>
      (await readCatalog())?.versions;

  Future<CatalogSnapshot?> readCatalog() async {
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
    final version =
        managementCapability(info is Map ? info[name] : null, const {1, 2})
            ?.version;
    if (version == null) return null;
    final data = await _post({
      'api': name,
      'method': 'list',
      'version': '$version',
      'blforcereload': 'false',
      'blloadothers': 'false'
    });
    return CatalogSnapshot.parse(data);
  }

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

    for (final row in raw) {
      final item = NasPackage.parse(row,
          candidate: row is Map && catalog != null ? catalog[row['id']] : null);
      if (item == null) continue;
      if (byId.containsKey(item.id)) throw const FormatException();
      byId[item.id] = item;
    }
    if (raw.isNotEmpty && byId.isEmpty) throw const FormatException();
    final items = byId.values.toList()
      ..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
    final complete = raw.length == items.length &&
        data['complete'] != false &&
        data['has_more'] != true &&
        (data['total'] == null || data['total'] == items.length);
    return _snapshot =
        PackageList(List.unmodifiable(items), _canControl, complete: complete);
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
