part of 'synology_api.dart';

mixin _SynologyFileApiMixin on _SynologyApiBase {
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
