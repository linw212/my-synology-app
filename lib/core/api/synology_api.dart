import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart' show kIsWeb;

class SynologyApi {
  final Dio _dio;
  static const String _proxyUrl = 'http://localhost:3001';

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

    // 构建完整的 API URL
    final baseUrl = '$server/webapi';
    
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
      
      print('[CORS Proxy] $fullUrl');
      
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
    if (errorCode == 403) {
      final errors = response.data['error']?['errors'];
      if (errors != null && errors['types'] != null) {
        // 需要 OTP 验证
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
  }) async {
    // 构建完整的 API URL
    final baseUrl = '$server/webapi';
    // 群晖 OTP 验证 API：
    // 第二次请求需要带上：account + passwd + otp_code + session + format
    // 同时需要 X-SYNO-TOKEN 头
    final queryParams = {
      'api': 'SYNO.API.Auth',
      'version': '3',
      'method': 'login',
      'account': _username ?? '',  // 需要保存 username
      'passwd': _password ?? '',  // 需要保存 password
      'otp_code': otp,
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
      
      print('[CORS Proxy OTP] $fullUrl');
      
      // 创建新的 Dio 实例，避免使用旧的 baseUrl
      final proxyDio = Dio(BaseOptions(
        connectTimeout: const Duration(seconds: 30),
        receiveTimeout: const Duration(seconds: 30),
        headers: {
          'Content-Type': 'application/json',
          'Accept': 'application/json',
        },
      ));
      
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

    print('[CORS Proxy OTP Response] ${response.data}');

    if (response.data['success'] == true) {
      return {
        'sid': response.data['data']['sid'],
      };
    }

    // 解析错误码
    final errorCode = response.data['error']?['code'];
    throw Exception(_getOtpErrorMessage(errorCode));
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
      
      final proxyDio = Dio();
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

  Future<Map<String, dynamic>> listSharedFolders({
    required String sid,
    int offset = 0,
    int limit = 50,
  }) async {
    final response = await _dio.get(
      '/entry.cgi',
      queryParameters: {
        'api': 'SYNO.FileStation.List',
        'version': '2',
        'method': 'list_share',
        '_sid': sid,
        'offset': offset.toString(),
        'limit': limit.toString(),
      },
    );

    if (response.data['success'] == true) {
      return response.data['data'];
    }

    throw Exception('获取共享文件夹列表失败');
  }

  Future<Map<String, dynamic>> listFiles({
    required String sid,
    required String folderPath,
    int offset = 0,
    int limit = 50,
    String? sortBy,
    String? sortDirection,
  }) async {
    final queryParams = {
      'api': 'SYNO.FileStation.List',
      'version': '2',
      'method': 'list',
      '_sid': sid,
      'folder_path': folderPath,
      'offset': offset.toString(),
      'limit': limit.toString(),
    };

    if (sortBy != null) queryParams['sort_by'] = sortBy;
    if (sortDirection != null) queryParams['sort_direction'] = sortDirection;

    final response = await _dio.get(
      '/entry.cgi',
      queryParameters: queryParams,
    );

    if (response.data['success'] == true) {
      return response.data['data'];
    }

    throw Exception('获取文件列表失败');
  }

  Future<void> createFolder({
    required String sid,
    required String folderPath,
    required String name,
  }) async {
    final response = await _dio.get(
      '/entry.cgi',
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

  Future<void> delete({
    required String sid,
    required String paths,
  }) async {
    final response = await _dio.get(
      '/entry.cgi',
      queryParameters: {
        'api': 'SYNO.FileStation.Delete',
        'version': '2',
        'method': 'start',
        '_sid': sid,
        'path': paths,
      },
    );

    if (response.data['success'] != true) {
      throw Exception('删除失败');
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
    return '$server/webapi/entry.cgi?api=SYNO.FileStation.Download&version=2&method=download&_sid=$sid&path=$path';
  }

  // ===== Download Station 接口 =====

  Future<Map<String, dynamic>> listDownloadTasks({
    required String sid,
    int offset = 0,
    int limit = -1,
  }) async {
    final response = await _dio.get(
      '/DownloadStation/task.cgi',
      queryParameters: {
        'api': 'SYNO.DownloadStation.Task',
        'version': '1',
        'method': 'list',
        '_sid': sid,
        'offset': offset.toString(),
        'limit': limit.toString(),
      },
    );

    if (response.data['success'] == true) {
      return response.data['data'];
    }

    throw Exception('获取下载任务列表失败');
  }

  Future<void> createDownloadTask({
    required String sid,
    required String uri,
    String? destination,
  }) async {
    final queryParams = {
      'api': 'SYNO.DownloadStation.Task',
      'version': '3',
      'method': 'create',
      '_sid': sid,
      'uri': uri,
    };

    if (destination != null) queryParams['destination'] = destination;

    final response = await _dio.get(
      '/DownloadStation/task.cgi',
      queryParameters: queryParams,
    );

    if (response.data['success'] != true) {
      throw Exception('创建下载任务失败');
    }
  }

  // ===== 系统监控接口 =====

  Future<Map<String, dynamic>> getSystemInfo({required String sid}) async {
    final response = await _dio.get(
      '/entry.cgi',
      queryParameters: {
        'api': 'SYNO.Core.System',
        'version': '1',
        'method': 'sys_info',
        '_sid': sid,
      },
    );

    if (response.data['success'] == true) {
      return response.data['data'];
    }

    throw Exception('获取系统信息失败');
  }

  Future<Map<String, dynamic>> getSystemUtilization({required String sid}) async {
    final response = await _dio.get(
      '/entry.cgi',
      queryParameters: {
        'api': 'SYNO.Core.System.Utilization',
        'version': '1',
        'method': 'get',
        '_sid': sid,
      },
    );

    if (response.data['success'] == true) {
      return response.data['data'];
    }

    throw Exception('获取系统性能数据失败');
  }
}
