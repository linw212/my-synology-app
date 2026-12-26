import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart' show kIsWeb;

import 'web_proxy_helper.dart';
import 'nas_transport.dart';
import 'nas_connection.dart';

/// 强制解析 JSON 的 Transformer。
///
/// 群晖部分接口（典型如 `DownloadStation/task.cgi`）返回的
/// `Content-Type` 是 `text/plain` 而非 `application/json`。
/// 该 Transformer 在默认解析返回 [String] 时尝试 [jsonDecode]，
/// 从而让所有接口（无论 content-type 如何）都能拿到结构化 Map。
class JsonTransformer extends BackgroundTransformer {
  @override
  Future<dynamic> transformResponse(
    RequestOptions options,
    ResponseBody responseBody,
  ) async {
    final dynamic data = await super.transformResponse(options, responseBody);
    if (data is String) {
      try {
        return const JsonDecoder().convert(data);
      } catch (_) {
        return data;
      }
    }
    return data;
  }
}

/// 创建统一配置（含 [JsonTransformer]）的 Dio 实例，供所有 API 客户端使用。
Dio createApiDio() {
  final dio = Dio(
    BaseOptions(
      connectTimeout: const Duration(seconds: 30),
      receiveTimeout: const Duration(seconds: 30),
      headers: {
        'Content-Type': 'application/json',
        'Accept': 'application/json',
      },
    ),
  )..transformer = JsonTransformer();

  installNasTransport(dio);
  if (kIsWeb) {
    dio.interceptors.add(WebProxyInterceptor());
  } else {
    dio.interceptors.add(InterceptorsWrapper(onError: _retryClosedRead));
  }
  return dio;
}

/// Web 端统一 CORS 代理拦截器。
class WebProxyInterceptor extends Interceptor {
  @override
  void onRequest(RequestOptions options, RequestInterceptorHandler handler) {
    if (!WebProxyHelper.isProxyUri(options.uri)) {
      options
        ..baseUrl = ''
        ..path = WebProxyHelper.wrapUrl(options.uri.toString())
        ..queryParameters = {};
    }
    handler.next(options);
  }
}

// DSM 也使用 GET 执行写操作。只允许已知的只读查询，禁止重放认证和写入。
bool _canRepeat(RequestOptions request) {
  if (request.responseType != ResponseType.json ||
      request.cancelToken?.isCancelled == true) {
    return false;
  }
  final uri = request.uri;
  final Map fields;
  if (request.method == 'GET' && request.data == null) {
    fields = uri.queryParameters;
  } else if (request.method == 'POST' &&
      !uri.hasQuery &&
      request.contentType == Headers.formUrlEncodedContentType &&
      request.data is Map) {
    fields = request.data as Map;
  } else {
    return false;
  }
  final api = fields['api'];
  final method = fields['method'];
  if (uri.path.endsWith('/webapi/DownloadStation/task.cgi')) {
    return api == 'SYNO.DownloadStation.Task' && method == 'list';
  }
  if (!uri.path.endsWith('/webapi/entry.cgi')) return false;
  return const {
    ('SYNO.Core.System', 'info'),
    ('SYNO.Core.System.Utilization', 'get'),
    ('SYNO.Core.Network', 'get'),
    ('SYNO.Core.Network', 'report'),
    ('SYNO.Storage.CGI.Storage', 'load_info'),
    ('SYNO.FileStation.Info', 'get'),
    ('SYNO.FileStation.List', 'list_share'),
    ('SYNO.FileStation.List', 'list'),
    ('SYNO.Foto.Browse.Item', 'list'),
    ('SYNO.Foto.Browse.Album', 'list'),
    ('SYNO.Foto.Browse.Folder', 'get'),
    ('SYNO.Foto.Browse.Folder', 'list'),
    ('SYNO.FotoTeam.Browse.Item', 'list'),
    ('SYNO.FotoTeam.Browse.Folder', 'get'),
    ('SYNO.FotoTeam.Browse.Folder', 'list'),
  }.contains((api, method));
}

Future<void> _retryClosedRead(
    DioException error, ErrorInterceptorHandler handler) async {
  final request = error.requestOptions;
  if (!closedBeforeHeaders(error) || !_canRepeat(request)) {
    handler.next(error);
    return;
  }
  // 独立连接池，不安装重试拦截器，保留原有 TLS 路由和超时。
  final fresh = Dio()..transformer = JsonTransformer();
  installNasTransport(fresh);
  try {
    final response = await fresh.fetch<dynamic>(
        request.copyWith(persistentConnection: false, followRedirects: false));
    handler.resolve(response);
  } on DioException catch (failure) {
    handler.next(failure);
  } catch (_) {
    handler.next(error);
  } finally {
    fresh.close(force: true);
  }
}
