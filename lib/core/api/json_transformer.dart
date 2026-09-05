import 'dart:convert';

import 'package:dio/dio.dart';

/// 强制解析 JSON 的 Transformer。
///
/// 群晖部分接口（典型如 `DownloadStation/task.cgi`）返回的
/// `Content-Type` 是 `text/plain` 而非 `application/json`。
/// dio 的 [DefaultTransformer] 在遇到非 JSON 的 content-type 时不会解析，
/// 导致 [Response.data] 仍然是 [String]，此时访问 `response.data['success']`
/// 会抛出 `type 'String' is not a subtype of type 'Map'` / `'int'` 类型错误。
///
/// 该 Transformer 在 [DefaultTransformer] 返回 [String] 时尝试 [jsonDecode]，
/// 从而让所有接口（无论 content-type 如何）都能拿到结构化 Map。
class JsonTransformer extends DefaultTransformer {
  @override
  Future<dynamic> transformResponse(
    RequestOptions options,
    ResponseBody response,
  ) async {
    final dynamic data = await super.transformResponse(options, response);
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
  return Dio(
    BaseOptions(
      connectTimeout: const Duration(seconds: 30),
      receiveTimeout: const Duration(seconds: 30),
      headers: {
        'Content-Type': 'application/json',
        'Accept': 'application/json',
      },
    ),
  )..transformer = JsonTransformer();
}
