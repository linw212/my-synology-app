import 'dart:async';
import 'package:crypto/crypto.dart';
import 'nas_trust.dart';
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

NasCertificate _describe(X509Certificate cert) => (
      fingerprint: sha256.convert(cert.der).toString(),
      start: cert.startValidity,
      end: cert.endValidity
    );

/// 部分设备在验证回调中给出的是链上的其他证书。只显示握手后的对端叶证书。
/// 这个探测连接不会交给 HTTP 客户端，也不发送任何应用数据。
Future<NasCertificate?> inspectNasCertificate(Uri uri) async {
  if (!privateNasIp(uri)) return null;
  var rejected = false;
  final socket = await SecureSocket.connect(uri.host, uri.port,
      timeout: const Duration(seconds: 6), onBadCertificate: (_) {
    rejected = true;
    return true;
  });
  try {
    final peer = socket.peerCertificate;
    if (peer == null) throw const HandshakeException('Missing certificate');
    final current = _describe(peer);
    final pin = nasTrust.pin(uri);
    if (!validNasDates(current)) return current;
    if (pin == null) return rejected ? current : null;
    return current.fingerprint == pin ? null : current;
  } finally {
    socket.destroy();
  }
}

Future<SecureSocket> connectNasSocket(Uri uri, String host,
    {String? pin, bool fallback = false, Completer<void>? cancel}) async {
  bool matches(X509Certificate cert) {
    final value = _describe(cert);
    return pin == value.fingerprint && validNasDates(value);
  }

  Future<SecureSocket> open(String address, Duration limit) async {
    final raw = await Socket.connect(address, uri.port, timeout: limit);
    try {
      if (cancel?.isCompleted == true) throw const SocketException('Cancelled');
      cancel?.future.then((_) => raw.destroy());
      final socket = await SecureSocket.secure(raw,
              host: uri.host,
              // 仅已绑定指纹的连接允许握手继续。下面核对实际叶证书后才交给 HTTP。
              onBadCertificate: pin == null ? null : (_) => true)
          .timeout(limit);
      // 即使系统信任新证书，也必须核对用户保存的指纹。
      final cert = socket.peerCertificate;
      if (pin != null && (cert == null || !matches(cert))) {
        socket.destroy();
        throw const HandshakeException(
            'CERTIFICATE_VERIFY_FAILED: NAS certificate changed');
      }
      return socket;
    } catch (_) {
      raw.destroy();
      rethrow;
    }
  }

  const normal = Duration(seconds: 10);
  if (!fallback) return open(host, normal);
  try {
    return await open(host, const Duration(seconds: 2));
  } catch (e) {
    if (cancel?.isCompleted == true ||
        (e is! SocketException && e is! TimeoutException)) {
      rethrow;
    }
    return open(uri.host, normal);
  }
}

class _NasAdapter implements HttpClientAdapter {
  final _direct = IOHttpClientAdapter();
  IOHttpClientAdapter? _tunnel;
  ({
    String origin,
    String host,
    String? pin,
    bool fallback,
    int revision
  })? _bound;

  @override
  Future<ResponseBody> fetch(
      RequestOptions options, Stream<Uint8List>? stream, Future<void>? cancel) {
    final uri = options.uri;
    if (privateNasIp(uri) && nasTrust.unavailable) {
      throw DioException(
          requestOptions: options,
          type: DioExceptionType.badCertificate,
          message: '无法读取证书信任设置');
    }
    final manual = _route?.origin == uri.origin ? _route?.host : null;
    final lan = manual == null ? nasTrust.lan(uri) : null;
    final pin = nasTrust.pin(uri);
    final host = manual ?? lan ?? (pin == null ? null : uri.host);
    if (host == null) return _direct.fetch(options, stream, cancel);
    final bound = (
      origin: uri.origin,
      host: host,
      pin: pin,
      fallback: lan != null,
      revision: nasTrust.revision
    );
    if (_bound != bound) {
      _tunnel?.close(force: true);
      _tunnel = null;
      _bound = bound;
    }
    final adapter = _tunnel ??= IOHttpClientAdapter(createHttpClient: () {
      final client = HttpClient();
      client.findProxy = (_) => 'DIRECT';
      client.connectionFactory = (target, proxy, port) async {
        if (target.origin != bound.origin) {
          throw const HttpException('不允许跨站重定向');
        }
        final stop = Completer<void>();
        final socket = connectNasSocket(target, host,
            pin: pin, fallback: bound.fallback, cancel: stop);
        return ConnectionTask.fromSocket(socket, () {
          if (!stop.isCompleted) stop.complete();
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
