import '../cinema/video_station.dart';
import '../notes/notes_repository.dart';
import '../docker/docker_repository.dart';
import '../packages/package_repository.dart';
import '../music/audio_station.dart';
import '../utils/session_error_helper.dart';
import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart' show kIsWeb;

import 'web_proxy_helper.dart';
import 'nas_address.dart';
import 'nas_connection.dart';

part 'synology_auth_api.dart';
part 'synology_system_api.dart';
part 'synology_file_api.dart';
part 'synology_download_api.dart';

/// 群晖 API 基类，供各业务域 Mixin 共享底层 Dio 与基础工具
abstract class _SynologyApiBase {
  final Dio _dio;
  final Map<String, String> _authPaths = {};
  final Map<String, int> _authVersions = {};
  Future<String> prepareConnection(String source,
      {bool discover = true}) async {
    final id = NasAddress.quickId(source);
    final connection = NasConnection(_dio);
    final target =
        id == null ? _normalizeServer(source) : await connection.resolve(id);
    if (id != null || discover) {
      final info = await connection.discoverAuth(target);
      _authPaths[target] = info.path;
      _authVersions[target] = info.maxVersion;
    }
    return target;
  }

  _SynologyApiBase(this._dio);

  String get _proxyUrl => WebProxyHelper.proxyBaseUrl;

  String _normalizeServer(String server) => SynologyApi.normalizeServer(server);
}

/// 群晖 WebAPI 统一客户端，按业务域拆分为 Auth / System / File / Download 四个 Mixin
class SynologyApi extends _SynologyApiBase
    with
        _SynologyAuthApiMixin,
        _SynologySystemApiMixin,
        _SynologyFileApiMixin,
        _SynologyDownloadApiMixin {
  SynologyApi(super.dio);
  String? authPathFor(String server) => _authPaths[_normalizeServer(server)];
  int? authVersionFor(String server) => _authVersions[_normalizeServer(server)];
  void restoreAuthMeta(String server, {String? path, int? version}) {
    final base = _normalizeServer(server);
    if (path == 'entry.cgi' || path == 'auth.cgi') {
      _authPaths[base] = path!;
    }
    if (version != null && version >= 1) {
      _authVersions[base] = version;
    }
  }

  Dio get cinemaTransport => _dio;
  NotesRepository noteStation(String server, String sid) =>
      NotesRepository(_dio, _normalizeServer(server), sid);
  DockerRepository docker(String server, String sid) =>
      DockerRepository(_dio, _normalizeServer(server), sid);
  PackageRepository packages(String server, String sid) =>
      PackageRepository(_dio, _normalizeServer(server), sid);
  VideoStation videoStation(String server, String sid) =>
      VideoStation(_dio, _normalizeServer(server), sid);
  AudioStation audioStation(String server, String sid) =>
      AudioStation(_dio, _normalizeServer(server), sid);
  void setTimeout(int seconds) {
    final timeout = Duration(seconds: seconds);
    _dio.options
      ..connectTimeout = timeout
      ..receiveTimeout = timeout;
  }

  /// 规范化 server URL：补全协议、添加默认端口
  static String normalizeServer(String server) => NasAddress.normalize(server);

  /// 公开给外部使用：补全协议头（不强制加端口）
  static String normalizeForDisplay(String server) {
    var s = server.trim();
    if (s.isEmpty) return s;
    if (!s.startsWith('http://') && !s.startsWith('https://')) {
      s = 'https://$s';
    }
    return s;
  }
}
