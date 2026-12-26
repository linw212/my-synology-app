/// 登录地址与实际网络路由分开，TLS 永远验证用户指定的服务域名。
class NasAddress {
  final String server;
  final String? connectHost;
  const NasAddress(this.server, {this.connectHost});

  static String normalize(String address, {bool https = true}) {
    var input = address.trim();
    const invalid = FormatException('无效的 NAS 地址');
    if (input.isEmpty || input.contains(RegExp(r'[\s\\\x00-\x1f]'))) {
      throw invalid;
    }
    if (!input.contains('://')) input = '${https ? 'https' : 'http'}://$input';
    final start = input.indexOf('://') + 3;
    var authority = input.substring(start).split(RegExp(r'[/#?]')).first;
    if (authority.isEmpty ||
        authority.contains('@') ||
        authority.endsWith(':') && !authority.endsWith('::')) {
      throw invalid;
    }
    // 裸 IPv6 整串是地址。自定义端口需用 [IPv6]:端口。
    if (!authority.startsWith('[') && ':'.allMatches(authority).length > 1) {
      Uri.parseIPv6Address(authority);
      input =
          input.replaceRange(start, start + authority.length, '[$authority]');
      authority = '[$authority]';
    }
    final uri = Uri.parse(input);
    if (!['http', 'https'].contains(uri.scheme) ||
        uri.host.isEmpty ||
        uri.userInfo.isNotEmpty ||
        uri.hasQuery ||
        uri.hasFragment ||
        uri.port < 1 ||
        uri.port > 65535) {
      throw invalid;
    }
    final explicit = RegExp(r':\d+$').hasMatch(authority);
    final port = explicit ? uri.port : (uri.scheme == 'https' ? 5001 : 5000);
    final host = uri.host.contains(':') ? '[${uri.host}]' : uri.host;
    final path = uri.path.replaceFirst(RegExp(r'/+$'), '');
    return '${uri.scheme}://$host:$port$path';
  }

  static bool isId(String text) =>
      RegExp(r'^[A-Za-z0-9][A-Za-z0-9-]{0,62}$').hasMatch(text);
  static String? quickId(String input) {
    final match = RegExp(
                r'^(?:https://)?(?:www\.)?quickconnect\.(?:to|cn)(?::443)?/([a-z0-9-]+)/?$',
                caseSensitive: false)
            .firstMatch(input.trim()) ??
        RegExp(r'^(?:https://)?([a-z0-9-]+)\.quickconnect\.(?:to|cn)(?::443)?/?$',
                caseSensitive: false)
            .firstMatch(input.trim());
    return match?.group(1);
  }

  static NasAddress parse(String input,
      {bool https = true, bool quick = false, String tlsName = '', int? port}) {
    final raw = input.trim();
    final id = quickId(raw) ?? (quick ? raw : null);
    if (id != null) {
      if (!isId(id)) throw const FormatException('请输入有效的 QuickConnect ID');
      return NasAddress('https://quickconnect.to:443/$id');
    }
    var target = normalize(raw, https: https);
    if (port != null) {
      if (port < 1 || port > 65535) {
        throw const FormatException('端口应在 1 到 65535 之间');
      }
      target = target.replaceFirst(RegExp(r':\d+(?=/|$)'), ':$port');
    }
    final uri = Uri.parse(target);
    if (uri.host == 'quickconnect.to' || uri.host == 'quickconnect.cn') {
      throw const FormatException('请在 QuickConnect 地址后填写 ID');
    }
    if (tlsName.trim().isEmpty) return NasAddress(target);
    final name = tlsName.trim().toLowerCase();
    if (uri.scheme != 'https' ||
        !RegExp(r'^(?:[a-z0-9][a-z0-9-]*\.)+[a-z][a-z0-9-]*$').hasMatch(name)) {
      throw const FormatException('请填写证书中的域名，不含协议、路径或端口');
    }
    return NasAddress('https://$name:${uri.port}${uri.path}',
        connectHost: uri.host);
  }

  String get label => quickId(server) != null
      ? 'QuickConnect · ${quickId(server)}'
      : connectHost == null
          ? server
          : '$server → $connectHost';
}
