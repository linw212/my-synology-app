import 'dart:async';
import 'dart:convert';
import 'package:dio/dio.dart';
import 'nas_address.dart';
import 'web_proxy_helper.dart';

/// 仅用于应用内构造的固定提示，不能传入请求地址、服务端文本或原始异常。
class NasNotice implements Exception {
  final String message;
  const NasNotice(this.message);
  @override
  String toString() => 'Exception: $message';
}

/// QuickConnect 的控制请求只携带 ID。只接受指定 ID 的群晖 HTTPS 端点。
class NasConnection {
  final Dio dio;
  NasConnection(this.dio);
  static const _timeout = Duration(seconds: 10);

  static bool _control(String host) =>
      RegExp(r'^[a-z0-9-]+\.quickconnect\.(?:to|cn)$').hasMatch(host);
  Future<Map> _command(String host, String id, String command) async {
    if (!_control(host)) throw const FormatException('QuickConnect 区域地址无效');
    final response = await dio.post(
        WebProxyHelper.wrapIfWeb('https://$host/Serv.php'),
        data: [
          {
            'version': 1,
            'command': command,
            'id': 'dsm_portal_https',
            'serverID': id,
            'is_gofile': false,
            'path': '',
            'stop_when_error': false,
            'stop_when_success': false
          }
        ],
        options: Options(
            contentType: Headers.jsonContentType,
            followRedirects: false,
            receiveTimeout: _timeout));
    dynamic data = response.data;
    if (data is String) data = jsonDecode(data);
    if (data is List && data.isNotEmpty) data = data.first;
    if (data is! Map) throw const NasNotice('QuickConnect 返回格式异常');
    return data;
  }

  Future<String> resolve(String id) async {
    if (!NasAddress.isId(id)) throw const FormatException('QuickConnect ID 无效');
    var site = 'global.quickconnect.to';
    var data = await _command(site, id, 'get_server_info');
    final sites = data['sites'];
    if (data['errno'] != 0 && sites is List && sites.isNotEmpty) {
      site = sites.first.toString().toLowerCase();
      data = await _command(site, id, 'get_server_info');
    }
    if (data['errno'] != 0) {
      throw const NasNotice('QuickConnect 未找到可用的 DSM 服务，请检查 ID 和访问权限');
    }
    final control =
        (data['env']?['control_host'] ?? site).toString().toLowerCase();
    final tunnel = await _command(control, id, 'request_tunnel');
    final service = tunnel['service'];
    final host = service?['relay_dn']?.toString().toLowerCase() ?? '';
    final port = int.tryParse(service?['relay_port'].toString() ?? '');
    final suffix = RegExp(
        '^synr-[a-z0-9-]+[.]${RegExp.escape(id.toLowerCase())}[.]direct[.]quickconnect[.](to|cn)'
        r'$');
    if (tunnel['errno'] != 0 ||
        port == null ||
        port < 1 ||
        port > 65535 ||
        !suffix.hasMatch(host)) {
      throw const NasNotice('QuickConnect HTTPS 中继不可用，请检查 ID、DSM 中继权限或使用直连');
    }
    return 'https://$host:$port';
  }

  Future<({String path, int maxVersion})> discoverAuth(String server) async {
    final endpoint =
        Uri.parse('$server/webapi/query.cgi').replace(queryParameters: {
      'api': 'SYNO.API.Info',
      'method': 'query',
      'version': '1',
      'query': 'SYNO.API.Auth'
    });
    final response = await dio.get(
        WebProxyHelper.wrapIfWeb(endpoint.toString()),
        options: Options(followRedirects: false, receiveTimeout: _timeout));
    final data = response.data;
    final services =
        data is Map && data['success'] == true ? data['data'] : null;
    final auth = services is Map ? services['SYNO.API.Auth'] : null;
    final path = auth is Map ? auth['path'] : null;
    if (path != 'entry.cgi' && path != 'auth.cgi') {
      throw const NasNotice('已连接服务器，但此端口没有返回 DSM 认证接口，请检查 DSM 端口或反向代理路径');
    }
    final maxVersion = int.tryParse('${auth['maxVersion']}') ?? 3;
    return (path: path as String, maxVersion: maxVersion);
  }

  Future<String> discover(String server) async =>
      (await discoverAuth(server)).path;
}

String connectionError(DioException error) {
  final uri = error.requestOptions.uri;
  final host = uri.host;
  final target =
      host.contains(':') ? '[$host]:${uri.port}' : '$host:${uri.port}';
  return '$target · ${connectionHint(error)}';
}

bool closedBeforeHeaders(DioException error) =>
    '${error.error} ${error.message}'
        .toLowerCase()
        .contains('connection closed before full header');

bool isCertificateError(Object error) {
  if (error is! DioException) return false;
  if (error.type == DioExceptionType.badCertificate) return true;
  final details = '${error.error} ${error.message}'.toLowerCase();
  return details.contains('certificate_verify_failed') ||
      details.contains('certificateexception');
}

bool isTransientNetworkError(Object error) {
  if (error is TimeoutException) return true;
  if (error is! DioException) return false;
  if (isCertificateError(error)) return false;
  return error.type != DioExceptionType.cancel && error.response == null;
}

String connectionHint(DioException error) {
  final status = error.response?.statusCode;
  final details = '${error.error} ${error.message}'.toLowerCase();
  String hint;
  if (details.contains('nas certificate changed')) {
    hint = 'NAS 证书已更换，请在登录页测试连接并重新核对指纹';
  } else if (closedBeforeHeaders(error)) {
    hint = '连接在 NAS 响应前中断，请检查网络、VPN 和 DSM 端口';
  } else if (error.type == DioExceptionType.badCertificate ||
      details.contains('certificate_verify_failed') ||
      details.contains('certificateexception')) {
    hint = details.contains('expired')
        ? '证书已过期，请核对系统时间与证书有效期'
        : details.contains('mismatch') || details.contains('not valid for')
            ? '证书与地址不匹配。请展开「内网 / Tailscale 证书域名」，填写 NAS 证书上的域名'
            : '证书校验失败，请检查证书域名、有效期和信任链';
  } else if (details.contains('handshake') ||
      details.contains('tls') ||
      details.contains('ssl')) {
    hint = 'TLS 握手失败，请核对 HTTPS 端口与证书配置';
  } else if (details.contains('failed host lookup') ||
      details.contains('getaddrinfo') ||
      details.contains('no address associated')) {
    hint = '域名解析失败，请检查 DNS、MagicDNS 或域名拼写';
  } else if (details.contains('refused')) {
    hint = '连接被拒绝，请确认 DSM 监听端口';
  } else if (details.contains('unreachable') || details.contains('no route')) {
    hint = '无可用网络路由，请检查 IPv6 或 Tailscale 连接';
  } else if (error.type == DioExceptionType.connectionTimeout ||
      details.contains('timed out')) {
    hint = '连接超时，请检查端口、IPv6 可达性或 VPN 路由';
  } else if (error.type == DioExceptionType.receiveTimeout ||
      error.type == DioExceptionType.sendTimeout) {
    hint = '服务器响应超时，请检查网络后重试';
  } else if (status != null) {
    hint = 'HTTP $status，请检查 DSM 端口、代理路径和访问权限';
  } else if (details.contains('insecure http') ||
      details.contains('cleartext')) {
    hint = '系统禁止明文连接，请使用 HTTPS';
  } else {
    hint = '网络连接中断，请检查网络、VPN 和 DSM 端口';
  }
  return hint;
}
