part of 'package_repository.dart';

enum PackageInstallBlocker {
  dependencyConflict,
  insufficientSpace,
  requiresDsmWizard,
}

class PackageInstallBlockException implements Exception {
  const PackageInstallBlockException(this.blocker);
  final PackageInstallBlocker blocker;
}

class PackageInstallTaskStatus {
  const PackageInstallTaskStatus({
    required this.finished,
    this.installing = false,
    this.progress,
    this.success,
    this.blocker,
  });
  final bool finished;
  final bool installing;
  final double? progress;
  final bool? success;
  final PackageInstallBlocker? blocker;
}

final installVolumePattern = RegExp(r'^/volume\d+$');
final _taskIdPattern = RegExp(r'^[a-zA-Z0-9._:@-]{1,128}$');

bool _flagOn(Object? value) =>
    enabledFlag(value) || value == 'yes' || value == '1';

bool _nonEmptyList(Object? value) => value is List && value.isNotEmpty;

PackageInstallBlocker? _blockerInMap(Map map) {
  if (_flagOn(map['dep_conflict']) ||
      _flagOn(map['has_dep_conflict']) ||
      _flagOn(map['conflict']) ||
      _nonEmptyList(map['conflict_packages']) ||
      _nonEmptyList(map['missing_dep'])) {
    return PackageInstallBlocker.dependencyConflict;
  }
  if (_flagOn(map['insufficient_space']) ||
      _flagOn(map['no_space']) ||
      _flagOn(map['space_not_enough'])) {
    return PackageInstallBlocker.insufficientSpace;
  }
  if (_flagOn(map['need_wizard']) ||
      _flagOn(map['has_wizard']) ||
      _flagOn(map['need_license']) ||
      _flagOn(map['license_required']) ||
      _flagOn(map['wizard_required'])) {
    return PackageInstallBlocker.requiresDsmWizard;
  }
  return null;
}

PackageInstallBlocker? _detectBlocker(Object? body) {
  if (body is! Map) return null;
  final error = body['error'];
  if (error is Map) {
    final code = int.tryParse('${error["code"]}');
    if (code == 4301 || code == 4302) {
      return PackageInstallBlocker.dependencyConflict;
    }
    if (code == 4305 || code == 4306) {
      return PackageInstallBlocker.insufficientSpace;
    }
    if (code == 4308 || code == 4309) {
      return PackageInstallBlocker.requiresDsmWizard;
    }
    final fromErr = _blockerInMap(error);
    if (fromErr != null) return fromErr;
    final errors = error['errors'];
    if (errors is Map) {
      final fromNested = _blockerInMap(errors);
      if (fromNested != null) return fromNested;
    } else if (errors is List) {
      for (final item in errors.take(10)) {
        if (item is Map) {
          final fromItem = _blockerInMap(item);
          if (fromItem != null) return fromItem;
        }
      }
    }
  }
  final data = body['data'];
  if (data is Map) {
    return _blockerInMap(data);
  }
  return null;
}

String _extractTaskId(Object? data) {
  if (data is! Map) throw const FormatException();
  final raw = data['taskid'];
  if (raw is! String || !_taskIdPattern.hasMatch(raw)) {
    throw const FormatException();
  }
  return raw;
}

extension PackageInstallation on PackageRepository {
  static const _installation = 'SYNO.Core.Package.Installation';

  Future<Object?> _postRaw(Map<String, String> fields) async {
    final response = await _dio.post('$_server/webapi/entry.cgi',
        data: {...fields, '_sid': _sid},
        options: Options(
            followRedirects: false,
            contentType: Headers.formUrlEncodedContentType),
        cancelToken: _cancel);
    return response.data;
  }

  Future<({int version, bool json})?> discoverInstallation() async {
    final response = await _dio.get('$_server/webapi/query.cgi',
        queryParameters: {
          'api': 'SYNO.API.Info',
          'version': 1,
          'method': 'query',
          'query': _installation,
        },
        options: Options(followRedirects: false),
        cancelToken: _cancel);
    final info = _data(response.data);
    return managementCapability(
        info is Map ? info[_installation] : null, const {1, 2});
  }

  Future<String> startInstall({
    required ({int version, bool json}) cap,
    required String id,
    required String volumePath,
    bool isOfficial = true,
    bool runAfter = false,
  }) async {
    if (!packageIdentifier.hasMatch(id) ||
        !installVolumePattern.hasMatch(volumePath)) {
      throw const FormatException();
    }
    String enc(String value) => cap.json ? jsonEncode(value) : value;
    final body = await _postRaw({
      'api': _installation,
      'method': 'install',
      'version': '${cap.version}',
      'name': enc(id),
      'volume_path': enc(volumePath),
      'blqinst': 'true',
      'is_syno': '$isOfficial',
      'installrunpackage': '$runAfter',
    });
    if (body is Map && body['success'] != true) {
      final blocker = _detectBlocker(body);
      if (blocker != null) throw PackageInstallBlockException(blocker);
    }
    final data = _data(body);
    final blocker = _detectBlocker(body);
    if (blocker != null) throw PackageInstallBlockException(blocker);
    return _extractTaskId(data);
  }

  Future<String> startUpgrade({
    required ({int version, bool json}) cap,
    required String id,
    String? volumePath,
  }) async {
    if (!packageIdentifier.hasMatch(id) ||
        (volumePath != null && !installVolumePattern.hasMatch(volumePath))) {
      throw const FormatException();
    }
    String enc(String value) => cap.json ? jsonEncode(value) : value;
    final body = await _postRaw({
      'api': _installation,
      'method': 'upgrade',
      'version': '${cap.version}',
      'name': enc(id),
      if (volumePath != null) 'volume_path': enc(volumePath),
      'blqinst': 'true',
      'beta': 'false',
    });
    if (body is Map && body['success'] != true) {
      final blocker = _detectBlocker(body);
      if (blocker != null) throw PackageInstallBlockException(blocker);
    }
    final data = _data(body);
    final blocker = _detectBlocker(body);
    if (blocker != null) throw PackageInstallBlockException(blocker);
    return _extractTaskId(data);
  }

  Future<PackageInstallTaskStatus> installationStatus({
    required ({int version, bool json}) cap,
    required String taskId,
  }) async {
    if (!_taskIdPattern.hasMatch(taskId)) throw const FormatException();
    String enc(String value) => cap.json ? jsonEncode(value) : value;
    // Note: DSM returns "taskid" on start and expects "task_id" on status.
    final body = await _postRaw({
      'api': _installation,
      'method': 'status',
      'version': '${cap.version}',
      'task_id': enc(taskId),
    });
    if (body is Map && body['success'] != true) {
      final blocker = _detectBlocker(body);
      if (blocker != null) throw PackageInstallBlockException(blocker);
    }
    final data = _data(body);
    if (data is! Map) throw const FormatException();
    final blocker = _detectBlocker(body);
    final rawProgress = data['progress'];
    final progress = rawProgress is num &&
            rawProgress.isFinite &&
            rawProgress >= 0 &&
            rawProgress <= 1
        ? rawProgress.toDouble()
        : null;
    final rawSuccess = data['success'];
    final success = rawSuccess is bool ? rawSuccess : null;
    return PackageInstallTaskStatus(
      finished: enabledFlag(data['finished']),
      installing: enabledFlag(data['installing']),
      progress: progress,
      success: success,
      blocker: blocker,
    );
  }
}
