part of 'synology_api.dart';

mixin _SynologySystemApiMixin on _SynologyApiBase {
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
      return response.data['data'] ?? {};
    }
    // 抛出带 error code 的异常，system_bloc 可据此判断权限
    final errorCode = response.data['error']?['code'];
    throw Exception('获取性能数据失败: $errorCode');
  }

  Future<List<Map<String, dynamic>>> networkInterfaces(
      {required String server, required String sid}) async {
    // DSM 版本不同，get 和 report 的返回字段分别可能是 interfaces 或 interface。
    for (final method in const ['get', 'report']) {
      final endpoint = Uri.parse('${_normalizeServer(server)}/webapi/entry.cgi')
          .replace(queryParameters: {
        'api': 'SYNO.Core.Network',
        'version': '1',
        'method': method,
        if (method == 'report') 'type': 'all',
        '_sid': sid,
      });
      final response =
          await _dio.get(WebProxyHelper.wrapIfWeb(endpoint.toString()));
      final body = response.data;
      if (body['success'] != true) {
        final code = body['error']?['code'];
        if (method == 'get' && const {103, 104}.contains(code)) continue;
        throw Exception('读取网络接口失败: $code');
      }
      final data = body['data'];
      final rows = data?['interfaces'] ?? data?['interface'];
      if (rows is List) return rows.cast<Map<String, dynamic>>().toList();
      if (rows != null) break;
    }
    throw const FormatException('缺少网络接口字段');
  }
}
