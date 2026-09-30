import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart' show kIsWeb;

import '../utils/web_hostname.dart';

/// 强制解析 JSON 的 Transformer。
///
/// 群晖部分接口（典型如 `DownloadStation/task.cgi`）返回的
/// `Content-Type` 是 `text/plain` 而非 `application/json`。
/// dio 的默认 Transformer 在遇到非 JSON 的 content-type 时不会解析，
/// 导致 [Response.data] 仍然是 [String]，此时访问 `response.data['success']`
/// 会抛出 `type 'String' is not a subtype of type 'Map'` / `'int'` 类型错误。
///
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
        // 非 JSON 内容（如纯文本错误页），原样返回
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

  if (kIsWeb) {
    dio.interceptors.add(WebProxyInterceptor());
  }
  return dio;
}

/// Web 端统一 CORS 代理拦截器。
///
/// 部分早期方法直接用相对路径请求（如 `_dio.get('/entry.cgi')`），
/// 浏览器会因跨域失败。此拦截器把所有未走代理的请求统一改写为
/// `proxy/?url=<完整目标>`；已是代理地址的请求原样放行，避免二次包装。
class WebProxyInterceptor extends Interceptor {
  static bool _isProxyUri(Uri uri) =>
      uri.port == 3001 && (uri.host == 'localhost' || uri.host == '127.0.0.1');

  @override
  void onRequest(RequestOptions options, RequestInterceptorHandler handler) {
    if (!_isProxyUri(options.uri)) {
      final proxied =
          'http://${getBrowserHostname() ?? 'localhost'}:3001/?url=${Uri.encodeComponent(options.uri.toString())}';
      options
        ..baseUrl = ''
        ..path = proxied
        ..queryParameters = {};
    }
    handler.next(options);
  }
}
