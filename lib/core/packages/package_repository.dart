import 'dart:convert';
import 'dart:typed_data';
import 'package:dio/dio.dart';
import '../api/nas_connection.dart';
import '../api/management_capabilities.dart';
import 'package_catalog.dart';
import 'package_icon.dart';
import '../utils/session_error_helper.dart';

part 'package_installation.dart';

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
  final String? iconPath;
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
      this.iconPath,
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
    final location = clean(info('install_path') ??
        info('install_volume') ??
        info('volume') ??
        info('path'));
    final deps = info('install_dep_packages') ?? info('dependent_packages');
    final names = <String>{};
    final Iterable<Object?> depEntries = deps is Map
        ? deps.keys
        : deps is List
            ? deps
            : clean(deps).split(RegExp(r'[:;,\s]+'));
    for (final dep in depEntries) {
      final rawName = clean(dep is Map ? dep['id'] ?? dep['name'] : dep);
      final name = rawName.replaceFirst(RegExp(r'[<>=!].*$'), '').trim();
      if (packageIdentifier.hasMatch(name)) names.add(name);
    }
    final ops = field('available_operation');
    final upgradeMap =
        ops is Map && ops['upgrade'] is Map ? ops['upgrade'] as Map : null;
    final available = enabledFlag(field('has_update')) ||
        upgradeMap != null ||
        (ops is Map && enabledFlag(ops['upgrade'])) ||
        (ops is List && ops.contains('upgrade')) ||
        ops == 'upgrade';
    final offered = text('update_version').isNotEmpty
        ? text('update_version')
        : clean(upgradeMap?['version']);
    final directNotes = packageText(field('release_notes'));
    final changelogNotes =
        directNotes.isNotEmpty ? directNotes : packageText(field('changelog'));
    final releaseNotes = changelogNotes.isNotEmpty
        ? changelogNotes
        : upgradeMap != null
            ? packageText(
                upgradeMap['changelog'] ?? upgradeMap['release_notes'])
            : '';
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
    final image = parsePackageIcon(field);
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
        image.bytes,
        image.path,
        newer,
        available,
        offered,
        text('source_id'),
        releaseNotes);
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
          iconPath,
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
  final Map<String, NasPackage> _byId;
  PackageList(Iterable<NasPackage> items, this.control, {this.complete = true})
      : items = List.unmodifiable(items),
        _byId = {} {
    for (final item in this.items) {
      _byId.putIfAbsent(item.id, () => item);
    }
  }
  PackageList._indexed(this.items, this.control, this.complete, this._byId);

  NasPackage? find(String id) => _byId[id];
}

class PackageRepository {
  PackageRepository(this._dio, this._server, this._sid);
  final Dio _dio;
  final String _server, _sid;
  final _cancel = CancelToken();
  static const _list = 'SYNO.Core.Package';
  static const _control = 'SYNO.Core.Package.Control';
  static const _thumb = 'SYNO.Core.Package.Thumb';
  static const _thumbServer = 'SYNO.Core.Package.Thumb.Server';
  static const unavailable = '当前 DSM 未提供兼容的套件管理接口';
  int? _version;
  ({int version, bool json})? _thumbCap, _thumbServerCap;
  bool _canControl = false, _jsonId = false;
  PackageList? _snapshot;

  late final _icons = PackageIconCache(_dio, _server, _cancel, sid: _sid);
  Uint8List? cachedIcon(String path) => _icons.peek(path);
  Future<Uint8List?>? loadIcon(String path) => _icons.load(path);
  Uint8List? cachedInstalledThumb(NasPackage item) =>
      _icons.peekInstalledThumb(item.id, item.version);
  Future<Uint8List?>? loadInstalledThumb(NasPackage item) =>
      _icons.loadInstalledThumb(item.id, item.version, _thumbCap);
  Uint8List? cachedCatalogThumb(CatalogEntry entry) => entry.thumbLink == null
      ? null
      : _icons.peekCatalogThumb(entry.id, entry.version, entry.thumbLink!);
  Future<Uint8List?>? loadCatalogThumb(CatalogEntry entry) =>
      entry.thumbLink == null
          ? null
          : _icons.loadCatalogThumb(
              entry.id, entry.version, entry.thumbLink!, _thumbServerCap);
  void close() {
    _cancel.cancel();
    _icons.clear();
  }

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
          'query': '$_list,$_control,$_thumb,$_thumbServer'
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
    _thumbCap = managementCapability(info[_thumb], const {1});
    _thumbServerCap = managementCapability(info[_thumbServer], const {1});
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

  PackageRepository communityRepository() =>
      PackageRepository(_dio, _server, _sid);

  Future<CatalogSnapshot?> readCatalog() => _catalog(false);
  Future<CatalogSnapshot?> readCommunity() => _catalog(true);

  Future<CatalogSnapshot?> _catalog(bool community) async {
    _icons.clearFailures();
    const name = 'SYNO.Core.Package.Server';
    final response = await _dio.get('$_server/webapi/query.cgi',
        queryParameters: {
          'api': 'SYNO.API.Info',
          'version': 1,
          'method': 'query',
          'query': '$name,$_thumbServer'
        },
        options: Options(followRedirects: false),
        cancelToken: _cancel);
    final info = _data(response.data);
    _thumbServerCap = managementCapability(
            info is Map ? info[_thumbServer] : null, const {1}) ??
        _thumbServerCap;
    final version =
        managementCapability(info is Map ? info[name] : null, const {1, 2})
            ?.version;
    if (version == null) return null;
    final data = await _post({
      'api': name,
      'method': 'list',
      'version': '$version',
      'blforcereload': 'false',
      'blloadothers': '$community'
    });
    return CatalogSnapshot.parse(data);
  }

  Future<PackageList> list(
      {bool discover = false, Map<String, String>? catalog}) async {
    _snapshot = null;
    if (discover) _icons.clearFailures();
    if (discover || _version == null) await _discover();
    Future<Object?> fetch({bool extended = true}) => _post({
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
            ],
          ])
        });
    Object? data;
    var extended = true;
    try {
      data = await fetch();
    } catch (e) {
      if (!const {101, 120}.contains(SynologyErrorHelper.parseErrorCode(e))) {
        rethrow;
      }
      // Basic fields can omit installed_info.ctl_stop restrictions.
      extended = false;
      data = await fetch(extended: false);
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
    return _snapshot = PackageList._indexed(
        List.unmodifiable(items), _canControl && extended, complete, byId);
  }

  Future<void> control(NasPackage target) async {
    final method = target.action;
    if (_snapshot?.control != true ||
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
