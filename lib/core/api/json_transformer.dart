import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart' show kIsWeb;

import 'web_proxy_helper.dart';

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

  if (kIsWeb) {
    dio.interceptors.add(WebProxyInterceptor());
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
