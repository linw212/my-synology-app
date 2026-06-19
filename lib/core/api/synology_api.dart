import 'package:dio/dio.dart';
import 'package:injectable/injectable.dart';

@injectable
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
    String? additional,
  }) async {
    final queryParams = {
      'api': 'SYNO.FileStation.List',
      'version': '2',
      'method': 'list_share',
      '_sid': sid,
      'offset': offset.toString(),
      'limit': limit.toString(),
    };

    if (additional != null) {
      queryParams['additional'] = additional;
    }

    final response = await _dio.get(
      '/entry.cgi',
      queryParameters: queryParams,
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
    String? additional,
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
    if (additional != null) queryParams['additional'] = additional;

    final response = await _dio.get(
      '/entry.cgi',
      queryParameters: queryParams,
    );

    if (response.data['success'] == true) {
      return response.data['data'];
    }

    throw Exception('获取文件列表失败');
  }

  Future<Map<String, dynamic>> searchFiles({
    required String sid,
    required String folderPath,
    String? pattern,
    String? extension,
  }) async {
    final queryParams = {
      'api': 'SYNO.FileStation.Search',
      'version': '2',
      'method': 'start',
      '_sid': sid,
      'folder_path': folderPath,
    };

    if (pattern != null) queryParams['pattern'] = pattern;
    if (extension != null) queryParams['extension'] = extension;

    final response = await _dio.get(
      '/entry.cgi',
      queryParameters: queryParams,
    );

    if (response.data['success'] == true) {
      return response.data['data'];
    }

    throw Exception('搜索文件失败');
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

  Future<void> rename({
    required String sid,
    required String path,
    required String name,
  }) async {
    final response = await _dio.get(
      '/entry.cgi',
      queryParameters: {
        'api': 'SYNO.FileStation.Rename',
        'version': '2',
        'method': 'rename',
        '_sid': sid,
        'path': path,
        'name': name,
      },
    );

    if (response.data['success'] != true) {
      throw Exception('重命名失败');
    }
  }

  Future<void> delete({
    required String sid,
    required String paths,
    bool recursive = false,
  }) async {
    final response = await _dio.get(
      '/entry.cgi',
      queryParameters: {
        'api': 'SYNO.FileStation.Delete',
        'version': '2',
        'method': 'start',
        '_sid': sid,
        'path': paths,
        'recursive': recursive.toString(),
      },
    );

    if (response.data['success'] != true) {
      throw Exception('删除失败');
    }
  }

  Future<Map<String, dynamic>> createSharingLink({
    required String sid,
    required String path,
  }) async {
    final response = await _dio.get(
      '/entry.cgi',
      queryParameters: {
        'api': 'SYNO.FileStation.Sharing',
        'version': '2',
        'method': 'create',
        '_sid': sid,
        'path': path,
      },
    );

    if (response.data['success'] == true) {
      return response.data['data'];
    }

    throw Exception('创建共享链接失败');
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
    String? additional,
  }) async {
    final queryParams = {
      'api': 'SYNO.DownloadStation.Task',
      'version': '1',
      'method': 'list',
      '_sid': sid,
      'offset': offset.toString(),
      'limit': limit.toString(),
    };

    if (additional != null) queryParams['additional'] = additional;

    final response = await _dio.get(
      '/DownloadStation/task.cgi',
      queryParameters: queryParams,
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

  Future<void> deleteDownloadTask({
    required String sid,
    required String id,
    bool forceComplete = false,
  }) async {
    final response = await _dio.get(
      '/DownloadStation/task.cgi',
      queryParameters: {
        'api': 'SYNO.DownloadStation.Task',
        'version': '1',
        'method': 'delete',
        '_sid': sid,
        'id': id,
        'force_complete': forceComplete.toString(),
      },
    );

    if (response.data['success'] != true) {
      throw Exception('删除下载任务失败');
    }
  }

  Future<void> pauseDownloadTask({
    required String sid,
    required String id,
  }) async {
    final response = await _dio.get(
      '/DownloadStation/task.cgi',
      queryParameters: {
        'api': 'SYNO.DownloadStation.Task',
        'version': '1',
        'method': 'pause',
        '_sid': sid,
        'id': id,
      },
    );

    if (response.data['success'] != true) {
      throw Exception('暂停下载任务失败');
    }
  }

  Future<void> resumeDownloadTask({
    required String sid,
    required String id,
  }) async {
    final response = await _dio.get(
      '/DownloadStation/task.cgi',
      queryParameters: {
        'api': 'SYNO.DownloadStation.Task',
        'version': '1',
        'method': 'resume',
        '_sid': sid,
        'id': id,
      },
    );

    if (response.data['success'] != true) {
      throw Exception('继续下载任务失败');
    }
  }

  Future<Map<String, dynamic>> getDownloadStatistic({
    required String sid,
  }) async {
    final response = await _dio.get(
      '/DownloadStation/statistic.cgi',
      queryParameters: {
        'api': 'SYNO.DownloadStation.Statistic',
        'version': '1',
        'method': 'getinfo',
        '_sid': sid,
      },
    );

    if (response.data['success'] == true) {
      return response.data['data'];
    }

    throw Exception('获取下载统计失败');
  }

  // ===== 系统监控接口 =====

  Future<Map<String, dynamic>> getSystemInfo({
    required String sid,
  }) async {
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

  Future<Map<String, dynamic>> getSystemUtilization({
    required String sid,
  }) async {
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

  Future<Map<String, dynamic>> getStorageInfo({
    required String sid,
  }) async {
    final response = await _dio.get(
      '/entry.cgi',
      queryParameters: {
        'api': 'SYNO.Storage.CGI.Storage',
        'version': '1',
        'method': 'load',
        '_sid': sid,
      },
    );

    if (response.data['success'] == true) {
      return response.data['data'];
    }

    throw Exception('获取存储信息失败');
  }
}
