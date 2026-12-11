import 'package:flutter/foundation.dart' show kIsWeb;

import '../utils/web_hostname.dart';

/// Web 端 CORS 代理地址统一构造与识别工具。
///
/// 集中收口原先分散在 json_transformer、synology_api、synology_photos_api
/// 与 syno_thumbnail 四处的代理拼装逻辑。
class WebProxyHelper {
  WebProxyHelper._();

  static const int proxyPort = 3001;

  /// 获取当前代理基础地址（如 http://localhost:3001 或局域网主机 IP）
  static String get proxyBaseUrl {
    if (kIsWeb) {
      final host = getBrowserHostname() ?? 'localhost';
      return 'http://$host:$proxyPort';
    }
    return 'http://localhost:$proxyPort';
  }

  /// 判断一个 URI 是否已经被代理包装过，避免二次嵌套
  static bool isProxyUri(Uri uri) {
    if (uri.port != proxyPort) return false;
    final browserHost = getBrowserHostname();
    final isKnownProxyHost = uri.host == 'localhost' ||
        uri.host == '127.0.0.1' ||
        (browserHost != null && uri.host == browserHost);
    return isKnownProxyHost && uri.queryParameters.containsKey('url');
  }

  /// 生成经过代理包装的完整 URL
  static String wrapUrl(String targetUrl) {
    return '$proxyBaseUrl/?url=${Uri.encodeComponent(targetUrl)}';
  }

  /// 仅在 Web 平台且尚未包装时应用代理
  static String wrapIfWeb(String targetUrl) {
    if (!kIsWeb) return targetUrl;
    final parsed = Uri.tryParse(targetUrl);
    if (parsed != null && isProxyUri(parsed)) return targetUrl;
    return wrapUrl(targetUrl);
  }
}
