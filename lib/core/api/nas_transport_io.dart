import 'dart:io';
import 'dart:typed_data';
import 'package:dio/dio.dart';
import 'package:dio/io.dart';

// 仅对当前账号的 HTTPS 源站覆盖 TCP 目的地址。其他服务仍使用默认适配器。
({String origin, String host})? _route;
void setNasRoute(String server, String? host) {
  if (host == null) {
    _route = null;
    return;
  }
  final uri = Uri.parse(server);
  if (uri.scheme != 'https' ||
      host.isEmpty ||
      RegExp(r'[\s/@?#\\]').hasMatch(host)) {
    throw const FormatException('无效的 HTTPS 连接地址');
  }
  _route = (origin: uri.origin, host: host);
}

void installNasTransport(Dio dio) {
  dio.httpClientAdapter = _NasAdapter();
}

class _NasAdapter implements HttpClientAdapter {
  final _direct = IOHttpClientAdapter();
  IOHttpClientAdapter? _tunnel;
  ({String origin, String host})? _bound;

  @override
  Future<ResponseBody> fetch(
      RequestOptions options, Stream<Uint8List>? stream, Future<void>? cancel) {
    final route = _route;
    if (_bound != route) {
      _tunnel?.close(force: true);
      _tunnel = null;
      _bound = route;
    }
    if (route == null || options.uri.origin != route.origin) {
      return _direct.fetch(options, stream, cancel);
    }
    final adapter = _tunnel ??= IOHttpClientAdapter(createHttpClient: () {
      final client = HttpClient();
      client.findProxy = (_) => 'DIRECT';
      client.connectionFactory = (uri, proxy, port) async {
        if (uri.origin != route.origin) throw const HttpException('不允许跨站重定向');
        final task = await Socket.startConnect(route.host, uri.port);
        Socket? raw;
        final secure = task.socket.then((socket) async {
          raw = socket;
          try {
            // 仅改变 TCP 路由。保留 SNI、Host、受信任证书链和主机名校验。
            return await SecureSocket.secure(socket, host: uri.host);
          } catch (_) {
            socket.destroy();
            rethrow;
          }
        });
        return ConnectionTask.fromSocket(secure, () {
          task.cancel();
          raw?.destroy();
        });
      };
      return client;
    });
    return adapter.fetch(options, stream, cancel);
  }

  @override
  void close({bool force = false}) {
    _direct.close(force: force);
    _tunnel?.close(force: force);
  }
}
