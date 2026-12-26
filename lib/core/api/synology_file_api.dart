part of 'synology_api.dart';

mixin _SynologyFileApiMixin on _SynologyApiBase {
  // ===== File Station 接口 =====

  Future<Map<String, dynamic>> getFileInfo(
      {required String sid, required String server}) async {
    final response = await _dio
        .get('${_normalizeServer(server)}/webapi/entry.cgi', queryParameters: {
      'api': 'SYNO.FileStation.Info',
      'version': '2',
      'method': 'get',
      '_sid': sid
    });
    if (response.data['success'] == true) return response.data['data'];
    throw Exception('获取文件信息失败: ${response.data["error"]?["code"]}');
  }

  /// 获取存储空间使用情况（卷容量）
  /// 实测可用 API: SYNO.Storage.CGI.Storage，method=load_info
  /// 返回 data.volumes[]，每个元素含 size.total/size.used/...（注意 size 是字符串！）
  /// 之前用 SYNO.CMS.Storage.Volume list 会返回 VMM 集群内其他机器（如 nas-vm）的数据，不是本机 DS220+
  Future<Map<String, dynamic>> getStorageInfo({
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
          .map((e) =>
              '${Uri.encodeComponent(e.key)}=${Uri.encodeComponent(e.value)}')
          .join('&');
      final fullUrl = '$baseUrl/entry.cgi?$queryString';
      response =
          await _dio.get('$_proxyUrl/?url=${Uri.encodeComponent(fullUrl)}');
    } else {
      response =
          await _dio.get('$baseUrl/entry.cgi', queryParameters: queryParams);
    }

    if (response.data['success'] == true) {
      final data = response.data['data'] as Map<String, dynamic>? ?? {};
      return data;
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
      'additional': '["real_path","volume_status"]',
      '_sid': sid,
    };

    Response response;
    if (kIsWeb) {
      final queryString = queryParams.entries
          .map((e) =>
              '${Uri.encodeComponent(e.key)}=${Uri.encodeComponent(e.value)}')
          .join('&');
      final fullUrl = '$baseUrl/entry.cgi?$queryString';
      response =
          await _dio.get('$_proxyUrl/?url=${Uri.encodeComponent(fullUrl)}');
    } else {
      response =
          await _dio.get('$baseUrl/entry.cgi', queryParameters: queryParams);
    }

    if (response.data['success'] == true) {
      final data = response.data['data'] as Map<String, dynamic>? ?? {};
      final shares = (data['shares'] as List?) ?? const [];
      return shares.cast<Map<String, dynamic>>();
    }
    final errorCode = response.data['error']?['code'];
    throw Exception('获取共享文件夹卷状态失败: $errorCode');
  }

  Future<List<Map<String, dynamic>>> getStorageUsage({
    required String server,
    required String sid,
  }) async =>
      ((await getStorageInfo(server: server, sid: sid))['volumes'] as List? ??
              const [])
          .cast<Map<String, dynamic>>();

  Future<List<Map<String, dynamic>>> getDiskInfo({
    required String server,
    required String sid,
  }) async =>
      ((await getStorageInfo(server: server, sid: sid))['disks'] as List? ??
              const [])
          .cast<Map<String, dynamic>>();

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
          .map((e) =>
              '${Uri.encodeComponent(e.key)}=${Uri.encodeComponent(e.value)}')
          .join('&');
      final fullUrl = '$baseUrl/entry.cgi?$queryString';
      response =
          await _dio.get('$_proxyUrl/?url=${Uri.encodeComponent(fullUrl)}');
    } else {
      response =
          await _dio.get('$baseUrl/entry.cgi', queryParameters: queryParams);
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
          .map((e) =>
              '${Uri.encodeComponent(e.key)}=${Uri.encodeComponent(e.value)}')
          .join('&');
      final fullUrl = '$baseUrl/entry.cgi?$queryString';
      response =
          await _dio.get('$_proxyUrl/?url=${Uri.encodeComponent(fullUrl)}');
    } else {
      response =
          await _dio.get('$baseUrl/entry.cgi', queryParameters: queryParams);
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
      throw Exception('创建文件夹失败: ${response.data['error']?['code']}');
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
    return '$server/webapi/entry.cgi?api=SYNO.FileStation.Thumb&version=2&method=get&_sid=$sid&path=${Uri.encodeComponent(path)}&size=$size';
  }

  String getDownloadUrl({
    required String server,
    required String sid,
    required String path,
    List<String>? paths,
  }) {
    final target = Uri.parse('${_normalizeServer(server)}/webapi/entry.cgi')
        .replace(queryParameters: {
      'api': 'SYNO.FileStation.Download',
      'version': '2',
      'method': 'download',
      '_sid': sid,
      'path': jsonEncode(paths ?? [path]),
      'mode': 'download',
    });
    return WebProxyHelper.wrapIfWeb(target.toString());
  }

  /// 上传文件到 NAS
  /// API: SYNO.FileStation.Upload, method=upload
  ///
  /// 认证/接口参数必须放 query string（_sid 在 multipart 表单里会被
  /// NAS 忽略并返回 119）。multipart 体手工构造（dio FormData 的
  /// boundary 形态在该 NAS 上返回 407，手工格式经真机验证可用）。
  /// multipart 的 path 字段直接传入目录路径。
  Future<void> upload({
    required String server,
    required String sid,
    required String destFolderPath,
    required String fileName,
    required List<int> fileBytes,
    ProgressCallback? onProgress,
    CancelToken? cancelToken,
    bool overwrite = false,
  }) async {
    final normalizedServer = _normalizeServer(server);
    final baseUrl = '$normalizedServer/webapi';
    final targetUrl =
        '$baseUrl/entry.cgi?api=SYNO.FileStation.Upload&version=2&method=upload&_sid=$sid';

    if (fileName.isEmpty ||
        fileName == '.' ||
        fileName == '..' ||
        RegExp(r'[\\/\r\n\x00]').hasMatch(fileName)) {
      throw const FormatException('无效文件名');
    }
    final encodedName = fileName.replaceAll('"', '%22');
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
        'Content-Disposition: form-data; name="file"; filename="$encodedName"\r\n'
        'Content-Type: application/octet-stream\r\n'
        '\r\n'));
    body.add(fileBytes);
    body.add(utf8.encode('\r\n--$boundary--\r\n'));

    final response = await _dio.post(WebProxyHelper.wrapIfWeb(targetUrl),
        data: body.takeBytes(),
        onSendProgress: onProgress,
        cancelToken: cancelToken,
        options:
            Options(contentType: 'multipart/form-data; boundary=$boundary'));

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

  String _expiry(int days) {
    if (days <= 0) return '0';
    final now = DateTime.now();
    return jsonEncode(DateTime(now.year, now.month, now.day + days)
        .toIso8601String()
        .split('T')
        .first);
  }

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
      'path': jsonEncode(path),
    };

    if (password != null && password.isNotEmpty) {
      queryParams['password'] = password;
    }
    if (validDays > 0) queryParams['date_expired'] = _expiry(validDays);
    if (expiredDate && date != null) {
      queryParams['date_expired'] = jsonEncode(date);
    }

    final response = await _dio.post(
      WebProxyHelper.wrapIfWeb('${_normalizeServer(server)}/webapi/entry.cgi'),
      data: queryParams,
      options: Options(contentType: Headers.formUrlEncodedContentType),
    );
    if (response.data['success'] == true) {
      final data = response.data['data'];
      final links = data?['links'];
      final link = links is List && links.isNotEmpty ? links.first : data;
      if (link is Map<String, dynamic> &&
          link['url'] is String &&
          (link['url'] as String).isNotEmpty) {
        final url = link['url'] as String;
        final uri = Uri.tryParse(url);
        if (uri == null ||
            !['https', 'http'].contains(uri.scheme) ||
            uri.host.isEmpty ||
            uri.userInfo.isNotEmpty ||
            uri.queryParameters.containsKey('_sid') ||
            (sid.isNotEmpty && url.contains(sid))) {
          throw Exception('共享链接无效，请检查 NAS 返回信息');
        }
        return link;
      }
      throw Exception('未返回共享链接，请检查共享权限');
    }
    throw Exception('创建共享链接失败: ${response.data['error']?['code']}');
  }

  /// 获取文件共享链接列表
  /// API: SYNO.FileStation.Sharing, method=list
  Future<Map<String, dynamic>> listSharingLinks({
    required String server,
    required String sid,
    int offset = 0,
    int limit = 0,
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
      '${_normalizeServer(server)}/webapi/entry.cgi',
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
    required String server,
    required String sid,
  }) async {
    final queryParams = <String, String>{
      'api': 'SYNO.FileStation.Sharing',
      'version': '3',
      'method': 'clear_invalid',
      '_sid': sid,
    };

    final response = await _dio.get(
      '${_normalizeServer(server)}/webapi/entry.cgi',
      queryParameters: queryParams,
    );

    if (response.data['success'] != true) {
      throw Exception('清除过期链接失败: ${response.data['error']?['code']}');
    }
  }

  /// 编辑共享链接
  /// API: SYNO.FileStation.Sharing, method=edit
  Future<void> editSharingLink({
    required String server,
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
    if (validDays != null) queryParams['date_expired'] = _expiry(validDays);
    if (expiredDate == false) queryParams['date_expired'] = '0';
    if (date != null) queryParams['date_expired'] = jsonEncode(date);
    final response = await _dio.post(
        WebProxyHelper.wrapIfWeb(
            '${_normalizeServer(server)}/webapi/entry.cgi'),
        data: queryParams,
        options: Options(contentType: Headers.formUrlEncodedContentType));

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
          .map((e) =>
              '${Uri.encodeComponent(e.key)}=${Uri.encodeComponent(e.value)}')
          .join('&');
      response = await _dio.get(
          '$_proxyUrl/?url=${Uri.encodeComponent('$baseUrl/entry.cgi?$query')}');
    } else {
      response =
          await _dio.get('$baseUrl/entry.cgi', queryParameters: queryParams);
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
          .map((e) =>
              '${Uri.encodeComponent(e.key)}=${Uri.encodeComponent(e.value)}')
          .join('&');
      response = await _dio.get(
          '$_proxyUrl/?url=${Uri.encodeComponent('$baseUrl/entry.cgi?$query')}');
    } else {
      response =
          await _dio.get('$baseUrl/entry.cgi', queryParameters: queryParams);
    }

    if (response.data['success'] == true) {
      return response.data['data'];
    }
    throw Exception('获取搜索结果失败: ${response.data['error']?['code']}');
  }

  /// 复制文件/文件夹
  Future<String> copyMove({
    required String server,
    required String sid,
    required List<String> paths,
    required String destFolder,
    required bool move,
  }) async {
    if (paths.isEmpty ||
        paths.any((p) => destFolder == p || destFolder.startsWith('$p/'))) {
      throw const FormatException('不能将文件夹放入其自身或子目录');
    }
    final response = await _dio.post(
        WebProxyHelper.wrapIfWeb(
            '${_normalizeServer(server)}/webapi/entry.cgi'),
        options: Options(contentType: Headers.formUrlEncodedContentType),
        data: {
          'api': 'SYNO.FileStation.CopyMove',
          'version': '3',
          'method': 'start',
          '_sid': sid,
          'path': jsonEncode(paths),
          'dest_folder_path': jsonEncode(destFolder),
          'remove_src': move.toString(),
          'accurate_progress': 'true',
        });
    final task = response.data['data']?['taskid'];
    if (response.data['success'] != true || task == null) {
      throw Exception('提交任务失败: ${response.data["error"]?["code"]}');
    }
    return task.toString();
  }

  Future<List<Map<String, dynamic>>> getBackgroundTasks(
      {required String server, required String sid}) async {
    final response = await _dio
        .get('${_normalizeServer(server)}/webapi/entry.cgi', queryParameters: {
      'api': 'SYNO.FileStation.BackgroundTask',
      'version': '3',
      'method': 'list',
      '_sid': sid,
      'limit': '0',
      'sort_direction': 'desc',
    });
    if (response.data['success'] != true) {
      throw Exception('获取后台任务失败: ${response.data["error"]?["code"]}');
    }
    return (response.data['data']?['tasks'] as List? ?? const [])
        .cast<Map<String, dynamic>>();
  }

  Future<void> stopBackgroundTask(
      {required String server,
      required String sid,
      required String taskId}) async {
    final response = await _dio
        .get('${_normalizeServer(server)}/webapi/entry.cgi', queryParameters: {
      'api': 'SYNO.FileStation.CopyMove',
      'version': '3',
      'method': 'stop',
      '_sid': sid,
      'taskid': taskId,
    });
    if (response.data['success'] != true) {
      throw Exception('停止任务失败: ${response.data["error"]?["code"]}');
    }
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
          .map((e) =>
              '${Uri.encodeComponent(e.key)}=${Uri.encodeComponent(e.value)}')
          .join('&');
      response = await _dio.get(
          '$_proxyUrl/?url=${Uri.encodeComponent('$baseUrl/entry.cgi?$query')}');
    } else {
      response =
          await _dio.get('$baseUrl/entry.cgi', queryParameters: queryParams);
    }

    if (response.data['success'] != true) {
      throw Exception('停止搜索失败: ${response.data['error']?['code']}');
    }
  }
}
