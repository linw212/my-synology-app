part of 'synology_api.dart';

mixin _SynologyDownloadApiMixin on _SynologyApiBase {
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

}
