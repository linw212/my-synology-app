import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart' show kIsWeb;

import '../utils/safe_log.dart';
import '../utils/web_hostname.dart';
import 'json_transformer.dart';

/// 当群晖要求 OTP 验证时抛出这个异常
/// 携带 token 和 otpTypes，让上层切到 OTP 输入页
class OtpRequiredException implements Exception {
  final String token;
  final List<dynamic> otpTypes;
  OtpRequiredException({required this.token, required this.otpTypes});

  @override
  String toString() => 'OtpRequiredException(types: $otpTypes)';
}

class SynologyApi {
  final Dio _dio;

  /// CORS 代理地址
  /// - Web 端：使用当前页面的 hostname（自动适配电脑/手机访问）
  /// - 这样手机访问 http://100.112.3.44:8080 时，会自动请求 http://100.112.3.44:3001
  /// - 电脑访问 http://localhost:8080 时，自动请求 http://localhost:3001
  static String get _proxyUrl {
    if (kIsWeb) {
      // 浏览器中通过 window.location.hostname 自动获取当前访问的主机名
      // ignore: avoid_web_libraries_in_flutter
      return 'http://${_webHostname()}:3001';
    }
    return 'http://localhost:3001';
  }

  // 通过 package:web（条件导出）获取 web 端 hostname
  static String _webHostname() {
    try {
      return getBrowserHostname() ?? 'localhost';
    } catch (_) {
      return 'localhost';
    }
  }

  // 保存最近一次登录的账号密码，用于 OTP 验证
  String? _username;
  String? _password;

  SynologyApi(this._dio);

  // ===== 认证接口 =====

  Future<Map<String, dynamic>> login({
    required String server,
    required String username,
    required String password,
    required String session,
  }) async {
    // 保存账号密码，用于 OTP 验证
    _username = username;
    _password = password;

    // 规范化 server URL：补全协议
    final normalizedServer = _normalizeServer(server);

    // 构建完整的 API URL
    final baseUrl = '$normalizedServer/webapi';
    
    // 手动构建查询参数，避免自动编码
    final queryParams = {
      'api': 'SYNO.API.Auth',
      'version': '3',
      'method': 'login',
      'account': username,
      'passwd': password,
      'session': session,
      'format': 'sid',
    };

    Response response;

    if (kIsWeb) {
      // Web 平台使用 CORS 代理
      // 手动构建 URL，避免 Dart 的自动编码
      final queryString = queryParams.entries
          .map((e) => '${Uri.encodeComponent(e.key)}=${Uri.encodeComponent(e.value)}')
          .join('&');
      final fullUrl = '$baseUrl/auth.cgi?$queryString';
      
      SafeLog.debug('[CORS Proxy] $fullUrl');
      
      response = await _dio.get('$_proxyUrl/?url=${Uri.encodeComponent(fullUrl)}');
    } else {
      // 移动端直接请求
      _dio.options.baseUrl = baseUrl;
      response = await _dio.get('/auth.cgi', queryParameters: queryParams);
    }

    if (response.data['success'] == true) {
      return {
        'sid': response.data['data']['sid'],
      };
    }

    // 检查是否需要 OTP 验证
    final errorCode = response.data['error']?['code'];
    SafeLog.debug('[Login Response] errorCode: $errorCode, data: ${response.data}');
    
    if (errorCode == 403) {
      final errors = response.data['error']?['errors'];
      if (errors != null && errors['types'] != null) {
        // 需要 OTP 验证
        SafeLog.debug('[Login OTP Required] token: ${errors['token']}');
        return {
          'requiresOtp': true,
          'token': errors['token'],
          'otpTypes': errors['types'],
        };
      }
    }

    // 解析群晖 API 错误码
    throw Exception(_getLoginErrorMessage(errorCode));
  }

  /// 规范化 server URL：补全协议、添加默认端口
  /// 输入可能的形式：
  ///   - "linw5214.synology.me"        → "https://linw5214.synology.me:5001"
  ///   - "192.168.1.100"               → "https://192.168.1.100:5001"
  ///   - "192.168.1.100:5000"          → "https://192.168.1.100:5000"
  ///   - "https://xxx.com"              → "https://xxx.com:5001"
  ///   - "http://192.168.1.100"         → "http://192.168.1.100:5000"
  static String _normalizeServer(String server) {
    var s = server.trim();
    if (s.isEmpty) return s;

    // 补全协议头
    if (!s.startsWith('http://') && !s.startsWith('https://')) {
      s = 'https://$s';
    }

    final uri = Uri.parse(s);

    // 如果没端口，根据协议加默认端口
    if (!uri.hasPort) {
      final defaultPort = uri.scheme == 'https' ? '5001' : '5000';
      return '${uri.scheme}://${uri.host}:$defaultPort';
    }

    return s;
  }

  /// 公开给外部使用：补全协议头（不强制加端口）
  /// 用于"用户原始输入 → 展示用 URL"，保留用户输入的简洁形式
  /// 如 "linw5214" → "https://linw5214.synology.me"（QuickConnect 域名展开）
  /// 如 "192.168.1.12" → "https://192.168.1.12"
  /// 如 "192.168.1.12:8080" → "https://192.168.1.12:8080"
  static String normalizeForDisplay(String server) {
    var s = server.trim();
    if (s.isEmpty) return s;
    if (!s.startsWith('http://') && !s.startsWith('https://')) {
      s = 'https://$s';
    }
    return s;
  }

  /// 群晖登录错误码映射
  String _getLoginErrorMessage(dynamic errorCode) {
    switch (errorCode) {
      case 100:
        return '未知错误';
      case 101:
        return '账号或密码错误';
      case 102:
        return '账号或密码错误';
      case 103:
        return '账号已被禁用';
      case 104:
        return '账号已被锁定';
      case 105:
        return '账号已过期';
      case 400:
        return '账号或密码错误';
      case 401:
        return '账号或密码错误';
      case 402:
        return '账号已被禁用';
      case 403:
        return '需要双重验证';
      case 404:
        return '需要双重验证（OTP）';
      case 406:
        return '需要双重验证（OTP）';
      case 407:
        return '双重验证代码错误';
      case 408:
        return '双重验证代码已过期';
      case 409:
        return '账号或密码错误';
      case 410:
        return '登录失败，账号或密码错误';
      default:
        return '登录失败（错误码: $errorCode）';
    }
  }

  Future<void> logout({required String sid}) async {
    await _dio.get(
      '/auth.cgi',
      queryParameters: {
        'api': 'SYNO.API.Auth',
        'version': '1',
        'method': 'logout',
        'session': 'FileStation',
        '_sid': sid,
      },
    );
  }

  Future<Map<String, dynamic>> verifyOtp({
    required String server,
    required String token,
    required String otp,
    required String session,
    required String deviceName,
    bool enableDeviceToken = true,
  }) async {
    final normalizedServer = _normalizeServer(server);
    // 构建完整的 API URL
    final baseUrl = '$normalizedServer/webapi';
    // 群晖 OTP 验证 API：
    // 第二次请求需要带上：account + passwd + otp_code + session + format
    // 同时需要 X-SYNO-TOKEN 头
    // enable_device_token=yes 让群晖记住这个设备，下次免 OTP
    final queryParams = <String, String>{
      'api': 'SYNO.API.Auth',
      'version': '3',
      'method': 'login',
      'account': _username ?? '',  // 需要保存 username
      'passwd': _password ?? '',  // 需要保存 password
      'otp_code': otp,
      'session': session,
      'format': 'sid',
      if (enableDeviceToken) ...{
        'enable_device_token': 'yes',
        'device_name': deviceName,
      },
    };

    Response response;

    if (kIsWeb) {
      // Web 平台使用 CORS 代理
      // 手动构建 URL，避免 Dart 的自动编码
      final queryString = queryParams.entries
          .map((e) => '${Uri.encodeComponent(e.key)}=${Uri.encodeComponent(e.value)}')
          .join('&');
      final fullUrl = '$baseUrl/auth.cgi?$queryString';
      
      SafeLog.debug('[CORS Proxy OTP] $fullUrl');
      
      // 创建新的 Dio 实例，避免使用旧的 baseUrl
      final proxyDio = Dio(BaseOptions(
        connectTimeout: const Duration(seconds: 30),
        receiveTimeout: const Duration(seconds: 30),
        headers: {
          'Content-Type': 'application/json',
          'Accept': 'application/json',
        },
      ))..transformer = JsonTransformer();
      
      response = await proxyDio.get(
        '$_proxyUrl/?url=${Uri.encodeComponent(fullUrl)}',
        options: Options(
          headers: {
            'X-SYNO-TOKEN': token,
          },
        ),
      );
    } else {
      // 移动端直接请求
      _dio.options.baseUrl = baseUrl;
      response = await _dio.get(
        '/auth.cgi',
        queryParameters: queryParams,
        options: Options(
          headers: {
            'X-SYNO-TOKEN': token,
          },
        ),
      );
    }

    SafeLog.debug('[CORS Proxy OTP Response] ${response.data}');

    if (response.data['success'] == true) {
      final data = response.data['data'] ?? {};
      // 群晖 DSM 7 响应字段是 device_id；老版本 (DSM 6) 是 did
      // 两个都读，兼容所有版本
      final deviceId = (data['device_id'] ?? data['did']) as String?;
      return {
        'sid': data['sid'],
        // 群晖"信任设备"机制：用同一个 did 作为登录时的 device_id 参数
        // 群晖内部只用一个 device_id 字段同时承担"标识"和"令牌"两种作用
        'did': deviceId,
        'device_token': deviceId, // 内部统一字段
        'device_name': deviceName, // 人类可读设备名
      };
    }

    // 解析错误码
    final errorCode = response.data['error']?['code'];
    throw Exception(_getOtpErrorMessage(errorCode));
  }

  /// 使用已保存的 device_token 登录（跳过 OTP 验证）
  /// 群晖官方推荐：在同一个 login 接口里加 device_id 参数，
  /// 如果该 device_id 还有效就直接返回 sid；如果失效了会返回 403/406 要求重新 OTP。
  ///
  /// 重要：必须使用 version=3 + 不传 enable_syno_token。
  /// - version=6 配合 enable_syno_token=yes 会触发群晖的 synotoken (CSRF) 机制，
  ///   服务器会返回 synotoken 并要求后续所有 API 调用带 X-SYNO-TOKEN 头，
  ///   否则会返回 119/102 错误（"无权限"），让 SID 看起来权限不足。
  /// - version=3 是普通登录协议，行为和手动输入密码完全一致。
  /// - device_id 仍然保留，让 DSM 在设备已信任时跳过 OTP 验证。
  Future<Map<String, dynamic>> loginByDevice({
    required String server,
    required String account,
    required String password,
    required String deviceId,
    required String deviceToken,
    required String session,
  }) async {
    final normalizedServer = _normalizeServer(server);
    final baseUrl = '$normalizedServer/webapi';
    // 保存账号密码：万一 device_id 失效需要回退到 OTP 流程
    // verifyOtp() 内部会用到 _username / _password
    _username = account;
    _password = password;
    // 关键：device_id 字段让 DSM 把这次登录识别为"信任设备登录"
    // 群晖 API: 在 login 接口加 device_id，设备有效就直接 sid，否则报 OTP 错误
    // device_name 必须是人类可读字符串，不能跟 device_id 一样
    final queryParams = {
      'api': 'SYNO.API.Auth',
      'version': '3', // 和 login 保持一致，避免 enable_syno_token 触发的权限问题
      'method': 'login',
      'account': account,
      'passwd': password,
      'device_id': deviceId,
      'device_name': 'MySynologyApp', // 人类可读的设备名
      'session': session,
      'format': 'sid',
      // 注意：故意不传 enable_syno_token / enable_device_token
      // 这两个参数会触发 synotoken (CSRF) 机制，要求后续 API 带 X-SYNO-TOKEN 头
    };

    Response response;

    if (kIsWeb) {
      final queryString = queryParams.entries
          .map((e) => '${Uri.encodeComponent(e.key)}=${Uri.encodeComponent(e.value)}')
          .join('&');
      final fullUrl = '$baseUrl/auth.cgi?$queryString';
      SafeLog.debug('[CORS Proxy loginByDevice] $fullUrl');
      response = await _dio.get('$_proxyUrl/?url=${Uri.encodeComponent(fullUrl)}');
    } else {
      _dio.options.baseUrl = baseUrl;
      response = await _dio.get('/auth.cgi', queryParameters: queryParams);
    }

    SafeLog.debug('[CORS Proxy loginByDevice Response] ${response.data}');

    if (response.data['success'] == true) {
      return {
        'sid': response.data['data']['sid'],
      };
    }

    // device_id 失效 → 群晖会返回 403 要求重新 OTP
    // 关键：把 403 的 token 和 types 也带回去，让上层直接进入 OTP 输入页
    final errorCode = response.data['error']?['code'];
    final errors = response.data['error']?['errors'];
    if ((errorCode == 403 || errorCode == 406) && errors != null) {
      // 抛出"需要 OTP"信号，让 AuthBloc 切到 AuthRequiresOtp 状态
      throw OtpRequiredException(
        token: errors['token'] ?? '',
        otpTypes: (errors['types'] as List?)?.cast<dynamic>() ?? const [],
      );
    }
    // 其他错误码
    throw Exception('DEVICE_TOKEN_INVALID: $errorCode');
  }

  /// OTP 错误码映射
  String _getOtpErrorMessage(dynamic errorCode) {
    switch (errorCode) {
      case 100:
        return '未知错误';
      case 101:
        return '账号或密码错误';
      case 102:
        return '账号或密码错误';
      case 103:
        return '账号已被禁用';
      case 104:
        return '账号已被锁定';
      case 105:
        return '账号已过期';
      case 400:
        return '参数错误';
      case 401:
        return 'Token 无效';
      case 402:
        return '验证码错误';
      case 403:
        return '验证码已过期';
      case 404:
        return '验证码错误';
      case 405:
        return '验证码已过期';
      case 406:
        return '验证码错误';
      default:
        return '验证失败（错误码: $errorCode）';
    }
  }

  // ===== 系统信息接口 =====

  /// 获取系统信息（型号、DSM 版本、温度、运行时间等）
  /// API: SYNO.Core.System, method=info, version=3
  Future<Map<String, dynamic>> getSystemInfo({
    required String server,
    required String sid,
  }) async {
    final normalizedServer = _normalizeServer(server);
    final baseUrl = '$normalizedServer/webapi';
    final queryParams = {
      'api': 'SYNO.Core.System',
      'version': '3',
      'method': 'info',
      '_sid': sid,
    };

    Response response;
    if (kIsWeb) {
      final queryString = queryParams.entries
          .map((e) => '${Uri.encodeComponent(e.key)}=${Uri.encodeComponent(e.value)}')
          .join('&');
      final fullUrl = '$baseUrl/entry.cgi?$queryString';
      response = await _dio.get('$_proxyUrl/?url=${Uri.encodeComponent(fullUrl)}');
    } else {
      _dio.options.baseUrl = baseUrl;
      response = await _dio.get('/entry.cgi', queryParameters: queryParams);
    }

    if (response.data['success'] == true) {
      return response.data['data'] ?? {};
    }
    throw Exception('获取系统信息失败: ${response.data['error']?['code']}');
  }

  /// 获取实时性能数据（CPU、内存、网络、磁盘）
  /// API: SYNO.Core.System.Utilization, method=get, version=1
  /// 需要 resource 参数：cpu,memory,network,disk
  Future<Map<String, dynamic>> getSystemUtilization({
    required String server,
    required String sid,
  }) async {
    final normalizedServer = _normalizeServer(server);
    final baseUrl = '$normalizedServer/webapi';
    final queryParams = {
      'api': 'SYNO.Core.System.Utilization',
      'version': '1',
      'method': 'get',
      'resource': 'cpu,memory,network,disk',
      '_sid': sid,
    };

    Response response;
    if (kIsWeb) {
      final queryString = queryParams.entries
          .map((e) => '${Uri.encodeComponent(e.key)}=${Uri.encodeComponent(e.value)}')
          .join('&');
      final fullUrl = '$baseUrl/entry.cgi?$queryString';
      response = await _dio.get('$_proxyUrl/?url=${Uri.encodeComponent(fullUrl)}');
    } else {
      _dio.options.baseUrl = baseUrl;
      response = await _dio.get('/entry.cgi', queryParameters: queryParams);
    }

    if (response.data['success'] == true) {
      return response.data['data'] ?? {};
    }
    // 抛出带 error code 的异常，system_bloc 可据此判断权限
    final errorCode = response.data['error']?['code'];
    throw Exception('获取性能数据失败: $errorCode');
  }

  // ===== File Station 接口 =====

  Future<Map<String, dynamic>> getFileInfo({
    required String sid,
    String? server,
  }) async {
    // 构建 URL
    String fullUrl;
    if (kIsWeb) {
      // Web 平台使用 CORS 代理
      final queryString = {
        'api': 'SYNO.FileStation.Info',
        'version': '2',
        'method': 'get',
        '_sid': sid,
      }.entries.map((e) => '${e.key}=${Uri.encodeComponent(e.value)}').join('&');
      fullUrl = '$_proxyUrl/?url=${Uri.encodeComponent('${server ?? ''}/webapi/entry.cgi?$queryString')}';
      
      final proxyDio = Dio()..transformer = JsonTransformer();
      final response = await proxyDio.get(fullUrl);
      
      if (response.data['success'] == true) {
        return response.data['data'];
      }
      throw Exception('获取文件信息失败');
    } else {
      // 移动端直接请求
      _dio.options.baseUrl = '$server/webapi';
      final response = await _dio.get(
        '/entry.cgi',
        queryParameters: {
          'api': 'SYNO.FileStation.Info',
          'version': '2',
          'method': 'get',
          '_sid': sid,
        },
      );

      if (response.data['success'] == true) {
        return response.data['data'];
      }

      throw Exception('获取文件信息失败');
    }
  }

  /// 获取存储空间使用情况（卷容量）
  /// 实测可用 API: SYNO.Storage.CGI.Storage，method=load_info
  /// 返回 data.volumes[]，每个元素含 size.total/size.used/...（注意 size 是字符串！）
  /// 之前用 SYNO.CMS.Storage.Volume list 会返回 VMM 集群内其他机器（如 nas-vm）的数据，不是本机 DS220+
  Future<List<Map<String, dynamic>>> getStorageUsage({
    required String server,
    required String sid,
  }) async {
    final normalizedServer = _normalizeServer(server);
    final baseUrl = '$normalizedServer/webapi';
    final queryParams = {
      'api': 'SYNO.Storage.CGI.Storage',
      'version': '1',
      'method': 'load_info',
      '_sid': sid,
    };

    Response response;
    if (kIsWeb) {
      final queryString = queryParams.entries
          .map((e) => '${Uri.encodeComponent(e.key)}=${Uri.encodeComponent(e.value)}')
          .join('&');
      final fullUrl = '$baseUrl/entry.cgi?$queryString';
      response = await _dio.get('$_proxyUrl/?url=${Uri.encodeComponent(fullUrl)}');
    } else {
      _dio.options.baseUrl = baseUrl;
      response = await _dio.get('/entry.cgi', queryParameters: queryParams);
    }

    if (response.data['success'] == true) {
      final data = response.data['data'] as Map<String, dynamic>? ?? {};
      final volumes = (data['volumes'] as List?) ?? const [];
      return volumes.cast<Map<String, dynamic>>();
    }
    final errorCode = response.data['error']?['code'];
    throw Exception('获取存储空间失败: $errorCode');
  }

  /// 获取共享文件夹及其所在卷的容量状态
  /// API: SYNO.FileStation.List, method=list_share, additional=["volume_status"]
  ///
  /// 非管理员账号可用（经真机验证），作为 SYNO.Storage.CGI.Storage
  /// load_info 无权限时的兜底数据源。返回 shares 原始列表，
  /// 每项的 additional.volume_status 含 totalspace / freespace（字节）。
  Future<List<Map<String, dynamic>>> listSharesWithVolumeStatus({
    required String server,
    required String sid,
  }) async {
    final normalizedServer = _normalizeServer(server);
    final baseUrl = '$normalizedServer/webapi';
    final queryParams = {
      'api': 'SYNO.FileStation.List',
      'version': '2',
      'method': 'list_share',
      'additional': '["volume_status"]',
      '_sid': sid,
    };

    Response response;
    if (kIsWeb) {
      final queryString = queryParams.entries
          .map((e) => '${Uri.encodeComponent(e.key)}=${Uri.encodeComponent(e.value)}')
          .join('&');
      final fullUrl = '$baseUrl/entry.cgi?$queryString';
      response = await _dio.get('$_proxyUrl/?url=${Uri.encodeComponent(fullUrl)}');
    } else {
      _dio.options.baseUrl = baseUrl;
      response = await _dio.get('/entry.cgi', queryParameters: queryParams);
    }

    if (response.data['success'] == true) {
      final data = response.data['data'] as Map<String, dynamic>? ?? {};
      final shares = (data['shares'] as List?) ?? const [];
      return shares.cast<Map<String, dynamic>>();
    }
    final errorCode = response.data['error']?['code'];
    throw Exception('获取共享文件夹卷状态失败: $errorCode');
  }

  /// 获取硬盘信息（温度、健康状态等）
  /// API: SYNO.Storage.CGI.Storage, method=load_info
  Future<List<Map<String, dynamic>>> getDiskInfo({
    required String server,
    required String sid,
  }) async {
    final normalizedServer = _normalizeServer(server);
    final baseUrl = '$normalizedServer/webapi';
    final queryParams = {
      'api': 'SYNO.Storage.CGI.Storage',
      'version': '1',
      'method': 'load_info',
      '_sid': sid,
    };

    Response response;
    if (kIsWeb) {
      final queryString = queryParams.entries
          .map((e) => '${Uri.encodeComponent(e.key)}=${Uri.encodeComponent(e.value)}')
          .join('&');
      final fullUrl = '$baseUrl/entry.cgi?$queryString';
      response = await _dio.get('$_proxyUrl/?url=${Uri.encodeComponent(fullUrl)}');
    } else {
      _dio.options.baseUrl = baseUrl;
      response = await _dio.get('/entry.cgi', queryParameters: queryParams);
    }

    if (response.data['success'] == true) {
      final data = response.data['data'] as Map<String, dynamic>? ?? {};
      final disks = (data['disks'] as List?) ?? const [];
      return disks.cast<Map<String, dynamic>>();
    }
    return [];
  }

  /// 获取网络接口信息
  /// API: SYNO.Core.Network, method=report, version=1
  Future<List<Map<String, dynamic>>> getNetworkInterfaces({
    required String server,
    required String sid,
  }) async {
    final normalizedServer = _normalizeServer(server);
    final baseUrl = '$normalizedServer/webapi';
    final queryParams = {
      'api': 'SYNO.Core.Network',
      'version': '1',
      'method': 'report',
      '_sid': sid,
      'type': 'all',
    };

    Response response;
    if (kIsWeb) {
      final queryString = queryParams.entries
          .map((e) => '${Uri.encodeComponent(e.key)}=${Uri.encodeComponent(e.value)}')
          .join('&');
      final fullUrl = '$baseUrl/entry.cgi?$queryString';
      response = await _dio.get('$_proxyUrl/?url=${Uri.encodeComponent(fullUrl)}');
    } else {
      _dio.options.baseUrl = baseUrl;
      response = await _dio.get('/entry.cgi', queryParameters: queryParams);
    }

    if (response.data['success'] == true) {
      final data = response.data['data'] as Map<String, dynamic>? ?? {};
      final interfaces = (data['interface'] as List?) ?? const [];
      return interfaces.cast<Map<String, dynamic>>();
    }
    return [];
  }

  Future<Map<String, dynamic>> listSharedFolders({
    required String server,
    required String sid,
    int offset = 0,
    int limit = 50,
  }) async {
    final normalizedServer = _normalizeServer(server);
    final baseUrl = '$normalizedServer/webapi';
    final queryParams = {
      'api': 'SYNO.FileStation.List',
      'version': '2',
      'method': 'list_share',
      '_sid': sid,
      'offset': offset.toString(),
      'limit': limit.toString(),
      'additional': 'real_path,owner,time,perm',
    };

    Response response;
    if (kIsWeb) {
      final queryString = queryParams.entries
          .map((e) => '${Uri.encodeComponent(e.key)}=${Uri.encodeComponent(e.value)}')
          .join('&');
      final fullUrl = '$baseUrl/entry.cgi?$queryString';
      response = await _dio.get('$_proxyUrl/?url=${Uri.encodeComponent(fullUrl)}');
    } else {
      _dio.options.baseUrl = baseUrl;
      response = await _dio.get('/entry.cgi', queryParameters: queryParams);
    }

    if (response.data['success'] == true) {
      return response.data['data'];
    }
    final errorCode = response.data['error']?['code'];
    throw Exception('获取共享文件夹列表失败: $errorCode');
  }

  Future<Map<String, dynamic>> listFiles({
    required String server,
    required String sid,
    required String folderPath,
    int offset = 0,
    int limit = 50,
    String? sortBy,
    String? sortDirection,
  }) async {
    final normalizedServer = _normalizeServer(server);
    final baseUrl = '$normalizedServer/webapi';
    final queryParams = <String, String>{
      'api': 'SYNO.FileStation.List',
      'version': '2',
      'method': 'list',
      '_sid': sid,
      'folder_path': folderPath,
      'offset': offset.toString(),
      'limit': limit.toString(),
      'additional': 'size,time,perm,real_path',
    };

    if (sortBy != null) queryParams['sort_by'] = sortBy;
    if (sortDirection != null) queryParams['sort_direction'] = sortDirection;

    Response response;
    if (kIsWeb) {
      final queryString = queryParams.entries
          .map((e) => '${Uri.encodeComponent(e.key)}=${Uri.encodeComponent(e.value)}')
          .join('&');
      final fullUrl = '$baseUrl/entry.cgi?$queryString';
      response = await _dio.get('$_proxyUrl/?url=${Uri.encodeComponent(fullUrl)}');
    } else {
      _dio.options.baseUrl = baseUrl;
      response = await _dio.get('/entry.cgi', queryParameters: queryParams);
    }

    if (response.data['success'] == true) {
      return response.data['data'];
    }
    final errorCode = response.data['error']?['code'];
    throw Exception('获取文件列表失败: $errorCode');
  }

  Future<void> createFolder({
    required String server,
    required String sid,
    required String folderPath,
    required String name,
  }) async {
    final response = await _dio.get(
      '${_normalizeServer(server)}/webapi/entry.cgi',
      queryParameters: {
        'api': 'SYNO.FileStation.CreateFolder',
        'version': '2',
        'method': 'create',
        '_sid': sid,
        'folder_path': folderPath,
        'name': name,
      },
    );

    if (response.data['success'] != true) {
      throw Exception('创建文件夹失败');
    }
  }

  /// 删除文件/文件夹
  /// API: SYNO.FileStation.Delete, method=start
  Future<void> delete({
    required String server,
    required String sid,
    required String paths,
    bool recursive = false,
  }) async {
    final response = await _dio.get(
      '${_normalizeServer(server)}/webapi/entry.cgi',
      queryParameters: {
        'api': 'SYNO.FileStation.Delete',
        'version': '2',
        'method': 'start',
        '_sid': sid,
        'path': paths,
        if (recursive) 'recursive': 'true',
      },
    );

    if (response.data['success'] != true) {
      throw Exception('删除失败: ${response.data['error']?['code']}');
    }
  }

  /// 重命名文件或文件夹
  Future<void> rename({
    required String server,
    required String sid,
    required String path,
    required String newName,
    bool searchTaskId = false,
  }) async {
    final queryParams = <String, String>{
      'api': 'SYNO.FileStation.Rename',
      'version': '2',
      'method': 'rename',
      '_sid': sid,
      'path': path,
      'name': newName,
      'search_taskid': searchTaskId.toString(),
    };

    final response = await _dio.get(
      '${_normalizeServer(server)}/webapi/entry.cgi',
      queryParameters: queryParams,
    );

    if (response.data['success'] != true) {
      throw Exception('重命名失败: ${response.data['error']?['code']}');
    }
  }

  String getThumbnailUrl({
    required String server,
    required String sid,
    required String path,
    String size = 'medium',
  }) {
    return '$server/webapi/entry.cgi?api=SYNO.FileStation.Thumb&version=2&method=get&_sid=$sid&path=$path&size=$size';
  }

  String getDownloadUrl({
    required String server,
    required String sid,
    required String path,
  }) {
    // path 需 URL 编码，否则含空格/中文等特殊字符的路径会破坏请求
    return '$server/webapi/entry.cgi?api=SYNO.FileStation.Download&version=2&method=download&_sid=$sid&path=${Uri.encodeComponent(path)}';
  }

  /// 上传文件到 NAS
  /// API: SYNO.FileStation.Upload, method=upload
  ///
  /// 认证/接口参数必须放 query string（_sid 在 multipart 表单里会被
  /// NAS 忽略并返回 119）。multipart 体手工构造（dio FormData 的
  /// boundary 形态在该 NAS 上返回 407，手工格式经真机验证可用）。
  /// FileStation 的 path 值需要字面双引号包裹（DSM 解析约定）。
  Future<void> upload({
    required String server,
    required String sid,
    required String destFolderPath,
    required String fileName,
    required List<int> fileBytes,
    bool overwrite = false,
  }) async {
    final normalizedServer = _normalizeServer(server);
    final baseUrl = '$normalizedServer/webapi';
    final targetUrl =
        '$baseUrl/entry.cgi?api=SYNO.FileStation.Upload&version=2&method=upload&_sid=$sid';

    final boundary =
        '----dsmsyn${DateTime.now().microsecondsSinceEpoch.toRadixString(36)}';
    final body = BytesBuilder();
    void field(String name, String value) {
      body.add(utf8.encode('--$boundary\r\n'
          'Content-Disposition: form-data; name="$name"\r\n'
          '\r\n'
          '$value\r\n'));
    }

    field('path', destFolderPath);
    field('overwrite', overwrite.toString());
    body.add(utf8.encode('--$boundary\r\n'
        'Content-Disposition: form-data; name="file"; filename="$fileName"\r\n'
        'Content-Type: application/octet-stream\r\n'
        '\r\n'));
    body.add(fileBytes);
    body.add(utf8.encode('\r\n--$boundary--\r\n'));

    Response response;
    if (kIsWeb) {
      // Web 平台经 CORS 代理上传：代理对请求体是字节级管道透传
      response = await _dio.post(
        '$_proxyUrl/?url=${Uri.encodeComponent(targetUrl)}',
        data: body.toBytes(),
        options: Options(headers: {
          'Content-Type': 'multipart/form-data; boundary=$boundary',
        }),
      );
    } else {
      response = await _dio.post(
        targetUrl,
        data: body.toBytes(),
        options: Options(headers: {
          'Content-Type': 'multipart/form-data; boundary=$boundary',
        }),
      );
    }

    if (response.data is String) {
      // 某些 NAS 返回 text/plain，需要手动解析
      try {
        response.data = jsonDecode(response.data as String);
      } catch (_) {}
    }
    if (response.data['success'] != true) {
      throw Exception('上传失败: ${response.data['error']?['code']}');
    }
  }

  // ===== 文件共享链接 =====

  /// 创建文件共享链接
  /// API: SYNO.FileStation.Sharing, method=create
  Future<Map<String, dynamic>> createSharingLink({
    required String server,
    required String sid,
    required String path,
    String? password,
    int validDays = 0,
    bool expiredDate = false,
    String? date,
  }) async {
    final queryParams = <String, String>{
      'api': 'SYNO.FileStation.Sharing',
      'version': '3',
      'method': 'create',
      '_sid': sid,
      'path': path,
    };

    if (password != null && password.isNotEmpty) {
      queryParams['password'] = password;
    }
    if (validDays > 0) {
      queryParams['valid_days'] = validDays.toString();
    }
    if (expiredDate && date != null) {
      queryParams['expired_date'] = 'true';
      queryParams['date'] = date;
    }

    final response = await _dio.get(
      '${_normalizeServer(server)}/webapi/entry.cgi',
      queryParameters: queryParams,
    );

    if (response.data['success'] == true) {
      return response.data['data'] ?? {};
    }
    throw Exception('创建共享链接失败: ${response.data['error']?['code']}');
  }

  /// 获取文件共享链接列表
  /// API: SYNO.FileStation.Sharing, method=list
  Future<Map<String, dynamic>> listSharingLinks({
    required String sid,
    int offset = 0,
    int limit = -1,
  }) async {
    final queryParams = <String, String>{
      'api': 'SYNO.FileStation.Sharing',
      'version': '3',
      'method': 'list',
      '_sid': sid,
      'offset': offset.toString(),
      'limit': limit.toString(),
    };

    final response = await _dio.get(
      '/entry.cgi',
      queryParameters: queryParams,
    );

    if (response.data['success'] == true) {
      return response.data['data'] ?? {};
    }
    throw Exception('获取共享链接列表失败: ${response.data['error']?['code']}');
  }

  /// 删除文件共享链接
  /// API: SYNO.FileStation.Sharing, method=delete
  Future<void> deleteSharingLink({
    required String server,
    required String sid,
    required String linkId,
  }) async {
    final queryParams = <String, String>{
      'api': 'SYNO.FileStation.Sharing',
      'version': '3',
      'method': 'delete',
      '_sid': sid,
      'id': linkId,
    };

    final response = await _dio.get(
      '${_normalizeServer(server)}/webapi/entry.cgi',
      queryParameters: queryParams,
    );

    if (response.data['success'] != true) {
      throw Exception('删除共享链接失败: ${response.data['error']?['code']}');
    }
  }

  /// 清除所有过期共享链接
  /// API: SYNO.FileStation.Sharing, method=clear_invalid
  Future<void> clearExpiredSharingLinks({
    required String sid,
  }) async {
    final queryParams = <String, String>{
      'api': 'SYNO.FileStation.Sharing',
      'version': '3',
      'method': 'clear_invalid',
      '_sid': sid,
    };

    final response = await _dio.get(
      '/entry.cgi',
      queryParameters: queryParams,
    );

    if (response.data['success'] != true) {
      throw Exception('清除过期链接失败: ${response.data['error']?['code']}');
    }
  }

  /// 编辑共享链接
  /// API: SYNO.FileStation.Sharing, method=edit
  Future<void> editSharingLink({
    required String sid,
    required String linkId,
    String? password,
    int? validDays,
    bool? expiredDate,
    String? date,
  }) async {
    final queryParams = <String, String>{
      'api': 'SYNO.FileStation.Sharing',
      'version': '3',
      'method': 'edit',
      '_sid': sid,
      'id': linkId,
    };

    if (password != null) {
      queryParams['password'] = password;
    }
    if (validDays != null) {
      queryParams['valid_days'] = validDays.toString();
    }
    if (expiredDate != null) {
      queryParams['expired_date'] = expiredDate.toString();
    }
    if (date != null) {
      queryParams['date'] = date;
    }

    final response = await _dio.get(
      '/entry.cgi',
      queryParameters: queryParams,
    );

    if (response.data['success'] != true) {
      throw Exception('编辑共享链接失败: ${response.data['error']?['code']}');
    }
  }

  // ===== Download Station 接口 =====

  Future<Map<String, dynamic>> listDownloadTasks({
    required String server,
    required String sid,
    int offset = 0,
    int limit = -1,
  }) async {
    final normalizedServer = _normalizeServer(server);
    final baseUrl = '$normalizedServer/webapi';
    final queryParams = {
      'api': 'SYNO.DownloadStation.Task',
      'version': '1',
      'method': 'list',
      '_sid': sid,
      'offset': offset.toString(),
      'limit': limit.toString(),
    };

    Response response;
    if (kIsWeb) {
      final queryString = queryParams.entries
          .map((e) => '${Uri.encodeComponent(e.key)}=${Uri.encodeComponent(e.value)}')
          .join('&');
      final fullUrl = '$baseUrl/DownloadStation/task.cgi?$queryString';
      response = await _dio.get('$_proxyUrl/?url=${Uri.encodeComponent(fullUrl)}');
    } else {
      _dio.options.baseUrl = baseUrl;
      response = await _dio.get('/DownloadStation/task.cgi', queryParameters: queryParams);
    }

    if (response.data['success'] == true) {
      return response.data['data'];
    }

    throw Exception('获取下载任务列表失败');
  }

  Future<void> createDownloadTask({
    required String server,
    required String sid,
    required String uri,
    String? destination,
    String? username,
    String? password,
    String? unzipPassword,
  }) async {
    final normalizedServer = _normalizeServer(server);
    final baseUrl = '$normalizedServer/webapi';
    final queryParams = {
      'api': 'SYNO.DownloadStation.Task',
      'version': '3',
      'method': 'create',
      '_sid': sid,
      'uri': uri,
    };

    if (destination != null && destination.isNotEmpty) {
      queryParams['destination'] = destination;
    }
    if (username != null && username.isNotEmpty) {
      queryParams['username'] = username;
    }
    if (password != null && password.isNotEmpty) {
      queryParams['password'] = password;
    }
    if (unzipPassword != null && unzipPassword.isNotEmpty) {
      queryParams['unzip_password'] = unzipPassword;
    }

    Response response;
    if (kIsWeb) {
      final queryString = queryParams.entries
          .map((e) => '${Uri.encodeComponent(e.key)}=${Uri.encodeComponent(e.value)}')
          .join('&');
      final fullUrl = '$baseUrl/DownloadStation/task.cgi?$queryString';
      response = await _dio.get('$_proxyUrl/?url=${Uri.encodeComponent(fullUrl)}');
    } else {
      _dio.options.baseUrl = baseUrl;
      response = await _dio.get('/DownloadStation/task.cgi', queryParameters: queryParams);
    }

    if (response.data['success'] != true) {
      throw Exception('创建下载任务失败');
    }
  }

  /// 暂停下载任务
  /// API: SYNO.DownloadStation.Task, method=pause
  Future<void> pauseDownloadTask({
    required String server,
    required String sid,
    required String taskId,
  }) async {
    final normalizedServer = _normalizeServer(server);
    final baseUrl = '$normalizedServer/webapi';
    final queryParams = {
      'api': 'SYNO.DownloadStation.Task',
      'version': '1',
      'method': 'pause',
      '_sid': sid,
      'id': taskId,
    };

    Response response;
    if (kIsWeb) {
      final queryString = queryParams.entries
          .map((e) => '${Uri.encodeComponent(e.key)}=${Uri.encodeComponent(e.value)}')
          .join('&');
      final fullUrl = '$baseUrl/DownloadStation/task.cgi?$queryString';
      response = await _dio.get('$_proxyUrl/?url=${Uri.encodeComponent(fullUrl)}');
    } else {
      _dio.options.baseUrl = baseUrl;
      response = await _dio.get('/DownloadStation/task.cgi', queryParameters: queryParams);
    }

    if (response.data['success'] != true) {
      throw Exception('暂停下载任务失败');
    }
  }

  /// 继续下载任务
  /// API: SYNO.DownloadStation.Task, method=resume
  Future<void> resumeDownloadTask({
    required String server,
    required String sid,
    required String taskId,
  }) async {
    final normalizedServer = _normalizeServer(server);
    final baseUrl = '$normalizedServer/webapi';
    final queryParams = {
      'api': 'SYNO.DownloadStation.Task',
      'version': '1',
      'method': 'resume',
      '_sid': sid,
      'id': taskId,
    };

    Response response;
    if (kIsWeb) {
      final queryString = queryParams.entries
          .map((e) => '${Uri.encodeComponent(e.key)}=${Uri.encodeComponent(e.value)}')
          .join('&');
      final fullUrl = '$baseUrl/DownloadStation/task.cgi?$queryString';
      response = await _dio.get('$_proxyUrl/?url=${Uri.encodeComponent(fullUrl)}');
    } else {
      _dio.options.baseUrl = baseUrl;
      response = await _dio.get('/DownloadStation/task.cgi', queryParameters: queryParams);
    }

    if (response.data['success'] != true) {
      throw Exception('继续下载任务失败');
    }
  }

  /// 删除下载任务
  /// API: SYNO.DownloadStation.Task, method=delete
  Future<void> deleteDownloadTask({
    required String server,
    required String sid,
    required String taskId,
    bool deleteFile = false,
  }) async {
    final normalizedServer = _normalizeServer(server);
    final baseUrl = '$normalizedServer/webapi';
    final queryParams = {
      'api': 'SYNO.DownloadStation.Task',
      'version': '1',
      'method': 'delete',
      '_sid': sid,
      'id': taskId,
      'delete': deleteFile.toString(),
    };

    Response response;
    if (kIsWeb) {
      final queryString = queryParams.entries
          .map((e) => '${Uri.encodeComponent(e.key)}=${Uri.encodeComponent(e.value)}')
          .join('&');
      final fullUrl = '$baseUrl/DownloadStation/task.cgi?$queryString';
      response = await _dio.get('$_proxyUrl/?url=${Uri.encodeComponent(fullUrl)}');
    } else {
      _dio.options.baseUrl = baseUrl;
      response = await _dio.get('/DownloadStation/task.cgi', queryParameters: queryParams);
    }

    if (response.data['success'] != true) {
      throw Exception('删除下载任务失败');
    }
  }

  /// 重试下载任务
  /// API: SYNO.DownloadStation.Task, method=resume (重试)
  Future<void> retryDownloadTask({
    required String server,
    required String sid,
    required String taskId,
  }) async {
    final normalizedServer = _normalizeServer(server);
    final baseUrl = '$normalizedServer/webapi';
    final queryParams = {
      'api': 'SYNO.DownloadStation.Task',
      'version': '1',
      'method': 'resume',
      '_sid': sid,
      'id': taskId,
    };

    Response response;
    if (kIsWeb) {
      final queryString = queryParams.entries
          .map((e) => '${Uri.encodeComponent(e.key)}=${Uri.encodeComponent(e.value)}')
          .join('&');
      final fullUrl = '$baseUrl/DownloadStation/task.cgi?$queryString';
      response = await _dio.get('$_proxyUrl/?url=${Uri.encodeComponent(fullUrl)}');
    } else {
      _dio.options.baseUrl = baseUrl;
      response = await _dio.get('/DownloadStation/task.cgi', queryParameters: queryParams);
    }

    if (response.data['success'] != true) {
      throw Exception('重试下载任务失败');
    }
  }

  /// 获取下载任务详细信息
  /// API: SYNO.DownloadStation.Task, method=getinfo
  Future<Map<String, dynamic>> getDownloadTaskInfo({
    required String server,
    required String sid,
    required String taskId,
  }) async {
    final normalizedServer = _normalizeServer(server);
    final baseUrl = '$normalizedServer/webapi';
    final queryParams = {
      'api': 'SYNO.DownloadStation.Task',
      'version': '1',
      'method': 'getinfo',
      '_sid': sid,
      'id': taskId,
    };

    Response response;
    if (kIsWeb) {
      final queryString = queryParams.entries
          .map((e) => '${Uri.encodeComponent(e.key)}=${Uri.encodeComponent(e.value)}')
          .join('&');
      final fullUrl = '$baseUrl/DownloadStation/task.cgi?$queryString';
      response = await _dio.get('$_proxyUrl/?url=${Uri.encodeComponent(fullUrl)}');
    } else {
      _dio.options.baseUrl = baseUrl;
      response = await _dio.get('/DownloadStation/task.cgi', queryParameters: queryParams);
    }

    if (response.data['success'] == true) {
      return response.data['data'] ?? {};
    }
    throw Exception('获取下载任务详情失败');
  }

  // ===== 文件搜索接口 =====

  /// 开始搜索文件
  Future<Map<String, dynamic>> startSearch({
    required String server,
    required String sid,
    required String folderPath,
    required String pattern,
    bool recursive = true,
  }) async {
    final baseUrl = '${_normalizeServer(server)}/webapi';
    final queryParams = <String, String>{
      'api': 'SYNO.FileStation.Search',
      'version': '2',
      'method': 'start',
      '_sid': sid,
      'folder_path': folderPath,
      'pattern': pattern,
      'recursive': recursive.toString(),
    };

    Response response;
    if (kIsWeb) {
      final query = queryParams.entries
          .map((e) => '${Uri.encodeComponent(e.key)}=${Uri.encodeComponent(e.value)}')
          .join('&');
      response = await _dio.get('$_proxyUrl/?url=${Uri.encodeComponent('$baseUrl/entry.cgi?$query')}');
    } else {
      _dio.options.baseUrl = baseUrl;
      response = await _dio.get('/entry.cgi', queryParameters: queryParams);
    }

    if (response.data['success'] == true) {
      return response.data['data'];
    }
    throw Exception('开始搜索失败: ${response.data['error']?['code']}');
  }

  /// 获取搜索结果
  Future<Map<String, dynamic>> getSearchResults({
    required String server,
    required String sid,
    required String taskId,
    int offset = 0,
    int limit = 50,
  }) async {
    final baseUrl = '${_normalizeServer(server)}/webapi';
    final queryParams = <String, String>{
      'api': 'SYNO.FileStation.Search',
      'version': '2',
      'method': 'list',
      '_sid': sid,
      'taskid': taskId,
      'offset': offset.toString(),
      'limit': limit.toString(),
      'additional': 'size,time,perm,real_path',
    };

    Response response;
    if (kIsWeb) {
      final query = queryParams.entries
          .map((e) => '${Uri.encodeComponent(e.key)}=${Uri.encodeComponent(e.value)}')
          .join('&');
      response = await _dio.get('$_proxyUrl/?url=${Uri.encodeComponent('$baseUrl/entry.cgi?$query')}');
    } else {
      _dio.options.baseUrl = baseUrl;
      response = await _dio.get('/entry.cgi', queryParameters: queryParams);
    }

    if (response.data['success'] == true) {
      return response.data['data'];
    }
    throw Exception('获取搜索结果失败: ${response.data['error']?['code']}');
  }

  /// 复制文件/文件夹
  /// API: SYNO.FileStation.Copy, method=start
  Future<String> copy({
    required String sid,
    required List<String> paths,
    required String destFolder,
    bool overwrite = false,
    bool skip = false,
  }) async {
    final queryParams = <String, String>{
      'api': 'SYNO.FileStation.Copy',
      'version': '2',
      'method': 'start',
      '_sid': sid,
      'path': paths.join(','),
      'dest_folder': destFolder,
      'overwrite': overwrite.toString(),
      'skip': skip.toString(),
    };

    final response = await _dio.get(
      '/entry.cgi',
      queryParameters: queryParams,
    );

    if (response.data['success'] == true) {
      return response.data['data']?['task_id'] as String? ?? '';
    }
    throw Exception('复制失败: ${response.data['error']?['code']}');
  }

  /// 移动文件/文件夹
  /// API: SYNO.FileStation.Move, method=start
  Future<String> move({
    required String sid,
    required List<String> paths,
    required String destFolder,
    bool overwrite = false,
    bool skip = false,
  }) async {
    final queryParams = <String, String>{
      'api': 'SYNO.FileStation.Move',
      'version': '2',
      'method': 'start',
      '_sid': sid,
      'path': paths.join(','),
      'dest_folder': destFolder,
      'overwrite': overwrite.toString(),
      'skip': skip.toString(),
    };

    final response = await _dio.get(
      '/entry.cgi',
      queryParameters: queryParams,
    );

    if (response.data['success'] == true) {
      return response.data['data']?['task_id'] as String? ?? '';
    }
    throw Exception('移动失败: ${response.data['error']?['code']}');
  }

  /// 获取后台任务状态
  /// API: SYNO.FileStation.BackgroundTask, method=list
  Future<List<Map<String, dynamic>>> getBackgroundTasks({
    required String sid,
  }) async {
    final response = await _dio.get(
      '/entry.cgi',
      queryParameters: {
        'api': 'SYNO.FileStation.BackgroundTask',
        'version': '1',
        'method': 'list',
        '_sid': sid,
      },
    );

    if (response.data['success'] == true) {
      final tasks = response.data['data']?['tasks'] as List? ?? const [];
      return tasks.cast<Map<String, dynamic>>();
    }
    return [];
  }

  /// 停止后台任务
  Future<void> stopBackgroundTask({
    required String sid,
    required String taskId,
  }) async {
    await _dio.get(
      '/entry.cgi',
      queryParameters: {
        'api': 'SYNO.FileStation.BackgroundTask',
        'version': '1',
        'method': 'stop',
        '_sid': sid,
        'taskid': taskId,
      },
    );
  }

  /// 停止搜索任务
  Future<void> stopSearch({
    required String server,
    required String sid,
    required String taskId,
  }) async {
    final baseUrl = '${_normalizeServer(server)}/webapi';
    final queryParams = <String, String>{
      'api': 'SYNO.FileStation.Search',
      'version': '2',
      'method': 'stop',
      '_sid': sid,
      'taskid': taskId,
    };

    Response response;
    if (kIsWeb) {
      final query = queryParams.entries
          .map((e) => '${Uri.encodeComponent(e.key)}=${Uri.encodeComponent(e.value)}')
          .join('&');
      response = await _dio.get('$_proxyUrl/?url=${Uri.encodeComponent('$baseUrl/entry.cgi?$query')}');
    } else {
      _dio.options.baseUrl = baseUrl;
      response = await _dio.get('/entry.cgi', queryParameters: queryParams);
    }

    if (response.data['success'] != true) {
      throw Exception('停止搜索失败: ${response.data['error']?['code']}');
    }
  }
}
