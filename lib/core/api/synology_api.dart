import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart' show kIsWeb;

import '../utils/safe_log.dart';
import 'json_transformer.dart';
import 'web_proxy_helper.dart';

part 'synology_auth_api.dart';
part 'synology_system_api.dart';
part 'synology_file_api.dart';
part 'synology_download_api.dart';

/// 当群晖要求 OTP 验证时抛出这个异常
/// 携带 token 和 otpTypes，让上层切到 OTP 输入页
class OtpRequiredException implements Exception {
  final String token;
  final List<dynamic> otpTypes;
  OtpRequiredException({required this.token, required this.otpTypes});

  @override
  String toString() => 'OtpRequiredException(types: $otpTypes)';
}

/// 群晖 API 基类，供各业务域 Mixin 共享底层 Dio 与基础工具
abstract class _SynologyApiBase {
  final Dio _dio;

  // 保存最近一次登录的账号密码，用于 OTP 验证
  String? _username;
  String? _password;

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

  /// 规范化 server URL：补全协议、添加默认端口
  static String normalizeServer(String server) {
    var s = server.trim();
    if (s.isEmpty) return s;

    if (!s.startsWith('http://') && !s.startsWith('https://')) {
      s = 'https://$s';
    }

    final uri = Uri.parse(s);
    if (!uri.hasPort) {
      final defaultPort = uri.scheme == 'https' ? '5001' : '5000';
      return '${uri.scheme}://${uri.host}:$defaultPort';
    }

    return s;
  }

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
