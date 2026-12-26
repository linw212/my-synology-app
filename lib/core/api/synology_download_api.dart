part of 'synology_api.dart';

mixin _SynologyDownloadApiMixin on _SynologyApiBase {
  Future<dynamic> _taskRequest(
      String server, String sid, String method, Map<String, String> params,
      {MultipartFile? file}) async {
    final endpoint =
        '${_normalizeServer(server)}/webapi/DownloadStation/task.cgi';
    final fields = {
      'api': 'SYNO.DownloadStation.Task',
      'version': method == 'create' ? '3' : '1',
      'method': method,
      '_sid': sid,
      ...params,
    };
    // Download Station 要求 multipart 的文件部分排在最后。
    final response = await _dio.post(
      WebProxyHelper.wrapIfWeb(endpoint),
      data: file == null ? fields : FormData.fromMap({...fields, 'file': file}),
      options: Options(
          contentType: file == null
              ? Headers.formUrlEncodedContentType
              : Headers.multipartFormDataContentType),
    );
    final body = response.data;
    if (body is! Map || body['success'] != true) {
      final code = body is Map ? (body['error']?['code']) : null;
      const messages = {
        400: '文件上传失败',
        401: '下载任务已达上限',
        402: '无权访问目标目录',
        403: '目标目录不存在',
        404: '任务不存在',
        405: '当前状态不支持此操作',
        406: '请指定保存目录'
      };
      throw Exception('${messages[code] ?? "下载请求失败"}: $code');
    }
    final data = body['data'];
    if (data is List) {
      final failed = data.where((r) => r['error'].toString() != '0').toList();
      if (failed.isNotEmpty) {
        throw Exception('有 ${failed.length} 项操作失败: ${failed.first["error"]}');
      }
    }
    return data;
  }

  Future<Map<String, dynamic>> listDownloadTasks({
    required String server,
    required String sid,
    int offset = 0,
    int limit = -1,
  }) async =>
      await _taskRequest(server, sid, 'list', {
        'offset': '$offset',
        'limit': '$limit',
        'additional': 'detail,transfer',
      }) as Map<String, dynamic>;

  Future<void> createDownloadTask({
    required String server,
    required String sid,
    required String uri,
    String? destination,
    String? username,
    String? password,
    String? unzipPassword,
    String? fileName,
    List<int>? fileBytes,
  }) async {
    if (fileBytes != null &&
        (fileBytes.isEmpty ||
            fileName == null ||
            !RegExp(r'\.(torrent|nzb)$', caseSensitive: false)
                .hasMatch(fileName))) {
      throw const FormatException('请选择有效的种子或 NZB 文件');
    }
    if (fileBytes == null && uri.trim().isEmpty) {
      throw const FormatException('请输入下载链接');
    }
    await _taskRequest(
        server,
        sid,
        'create',
        {
          if (fileBytes == null) 'uri': uri,
          if (destination?.isNotEmpty == true) 'destination': destination!,
          if (username?.isNotEmpty == true) 'username': username!,
          if (password?.isNotEmpty == true) 'password': password!,
          if (unzipPassword?.isNotEmpty == true)
            'unzip_password': unzipPassword!,
        },
        file: fileBytes == null
            ? null
            : MultipartFile.fromBytes(fileBytes, filename: fileName));
  }

  Future<void> pauseDownloadTask(
          {required String server,
          required String sid,
          required String taskId}) =>
      _taskRequest(server, sid, 'pause', {'id': taskId});

  Future<void> resumeDownloadTask(
          {required String server,
          required String sid,
          required String taskId}) =>
      _taskRequest(server, sid, 'resume', {'id': taskId});

  Future<void> retryDownloadTask(
          {required String server,
          required String sid,
          required String taskId}) =>
      resumeDownloadTask(server: server, sid: sid, taskId: taskId);

  Future<void> deleteDownloadTask(
          {required String server,
          required String sid,
          required String taskId}) =>
      _taskRequest(
          server, sid, 'delete', {'id': taskId, 'force_complete': 'false'});

  Future<Map<String, dynamic>> getDownloadTaskInfo(
          {required String server,
          required String sid,
          required String taskId}) async =>
      await _taskRequest(server, sid, 'getinfo', {
        'id': taskId,
        'additional': 'detail,transfer,file'
      }) as Map<String, dynamic>;
}
