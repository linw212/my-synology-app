import 'package:dio/dio.dart';

class SynologyApi {
  final Dio _dio;

  SynologyApi(this._dio);

  // ===== 认证接口 =====

  Future<Map<String, dynamic>> login({
    required String server,
    required String username,
    required String password,
    required String session,
  }) async {
    _dio.options.baseUrl = '$server/webapi';

    final response = await _dio.get(
      '/auth.cgi',
      queryParameters: {
        'api': 'SYNO.API.Auth',
        'version': '3',
        'method': 'login',
        'account': username,
        'passwd': password,
        'session': session,
        'format': 'sid',
      },
    );

    if (response.data['success'] == true) {
      return {
        'sid': response.data['data']['sid'],
      };
    }

    throw Exception('登录失败: ${response.data['error']}');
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
    required String sessionId,
    required String otp,
  }) async {
    // OTP 验证逻辑
    throw UnimplementedError('OTP 验证待实现');
  }

  // ===== File Station 接口 =====

  Future<Map<String, dynamic>> getFileInfo({required String sid}) async {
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
