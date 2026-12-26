import 'package:flutter/foundation.dart';

/// 安全日志工具
///
/// 背景：项目早期直接用 `print` 打印群晖 API 的完整请求 URL，
/// 而群晖 WebAPI 采用 GET 传参，URL 中携带明文 `passwd` / `otp_code` / `sid`
/// 等敏感信息。浏览器控制台会完整暴露用户密码，属于真实的凭据泄漏。
///
/// 本工具在打印前对敏感字段做掩码处理，并且：
/// - 仅在 debug 模式输出，release 包不会产生任何日志
/// - 统一收口，顺带消除 `avoid_print` 静态检查告警
class SafeLog {
  SafeLog._();

  /// 需要脱敏的字段名（小写匹配）
  /// 覆盖群晖认证链路中出现的所有敏感参数
  static const List<String> _sensitiveKeys = <String>[
    'passwd',
    'password',
    'otp_code',
    'device_id',
    'device_token',
    'api_token',
    'token',
    'did',
    '_sid',
    'sid',
    'secret',
  ];

  /// 对输入文本中的敏感信息做掩码
  ///
  /// 同时处理三种形态：
  /// 1. URL 查询参数：`passwd=123456&` 或 `passwd=123456`（行尾）
  /// 2. JSON 字段：`"sid":"abc123"`
  /// 3. Dart 字符串插值日志：`token: abc123`
  static String mask(String input) {
    // 嵌套代理 URL、请求头和多行异常不做局部替换，整条丢弃。
    if (RegExp(
            r'DioException|HttpException|%[0-9a-f]{2}|authorization|cookie|x-syno-token|[\r\n]',
            caseSensitive: false)
        .hasMatch(input)) {
      return '[已隐藏请求信息]';
    }
    var output = input;

    for (final key in _sensitiveKeys) {
      // 形态一：URL 查询参数 / 表单键值
      output = output.replaceAllMapped(
        RegExp('($key=)([^&\\s\'"]+)', caseSensitive: false),
        (Match m) => '${m.group(1)}***',
      );

      // 形态二：JSON 字段值
      output = output.replaceAllMapped(
        RegExp('("$key"\\s*:\\s*")([^"]*)(")', caseSensitive: false),
        (Match m) => '${m.group(1)}***${m.group(3)}',
      );

      // 形态三：Dart 插值日志，形如 `token: abc123`
      // 注意：值部分排除了引号/逗号/右括号，避免误伤 JSON 与函数参数
      output = output.replaceAllMapped(
        RegExp('(\\b$key\\s*:\\s*)([^\\s,;)}\'"]+)', caseSensitive: false),
        (Match m) => '${m.group(1)}***',
      );
    }

    return output;
  }

  /// 安全打印（自动脱敏，仅 debug 模式生效）
  static void log(String message) {
    assert(() {
      // ignore: avoid_print
      print(message.contains('://') ? '[已隐藏请求信息]' : mask(message));
      return true;
    }());
  }

  /// 安全打印（仅在 kDebugMode 为 true 时）
  static void debug(String message) {
    if (kDebugMode) {
      log(message);
    }
  }
}
