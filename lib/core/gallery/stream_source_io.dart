import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'package:dio/dio.dart';
import '../api/nas_transport.dart';
import '../utils/session_error_helper.dart';

/// One playback, one immutable upstream. The native player only sees a loopback
/// URL and a temporary header, never the authenticated NAS URL or its SID.
class StreamSource {
  StreamSource._(this._server, this._upstream, this._key) {
    installNasTransport(_client);
    _server.listen(_serve, onError: (Object _) {});
  }

  final HttpServer _server;
  final Uri _upstream;
  final String _key;
  String? error;
  bool _closed = false;
  final _client = Dio(BaseOptions(
    connectTimeout: const Duration(seconds: 15),
    receiveTimeout: const Duration(seconds: 25),
    followRedirects: false,
    responseType: ResponseType.stream,
  ));
  Uri get uri => Uri.http('127.0.0.1:${_server.port}', '/media');
  Map<String, String> get headers => {'X-Playback-Key': _key};

  static Future<StreamSource> open(String url) async {
    final upstream = Uri.parse(url);
    if (!{'http', 'https'}.contains(upstream.scheme) ||
        upstream.host.isEmpty ||
        upstream.userInfo.isNotEmpty) {
      throw const FormatException('无效媒体地址');
    }
    final random = Random.secure();
    final key = base64UrlEncode(List.generate(24, (_) => random.nextInt(256)));
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    return StreamSource._(server, upstream, key);
  }

  Future<void> _serve(HttpRequest request) async {
    final out = request.response;
    final cancel = CancelToken();
    out.done.then<void>((_) => cancel.cancel(), onError: (Object _) {
      cancel.cancel();
    });
    try {
      if (_closed ||
          request.uri.toString() != '/media' ||
          request.headers.value('X-Playback-Key') != _key ||
          !{'GET', 'HEAD'}.contains(request.method)) {
        out.statusCode = HttpStatus.notFound;
        return;
      }
      final range = request.headers.value(HttpHeaders.rangeHeader);
      if (range != null &&
          !RegExp(r'^bytes=(?:\d+-\d*|-\d+)$').hasMatch(range)) {
        out.statusCode = HttpStatus.requestedRangeNotSatisfiable;
        return;
      }
      final result = await _client.requestUri<ResponseBody>(_upstream,
          cancelToken: cancel,
          options: Options(method: request.method, headers: {
            'Accept-Encoding': 'identity',
            if (range != null) 'Range': range,
          }));
      final body = result.data!;
      final type = result.headers
              .value('content-type')
              ?.split(';')
              .first
              .toLowerCase() ??
          '';
      if (!{200, 206}.contains(result.statusCode) ||
          type.contains('json') ||
          type == 'text/html') {
        error = '无法读取媒体，请检查网络或访问权限';
        await body.stream.listen(null).cancel();
        out.statusCode = HttpStatus.badGateway;
        return;
      }
      out.statusCode = result.statusCode!;
      out.headers.set(HttpHeaders.cacheControlHeader, 'private, no-store');
      out.headers.set(
          HttpHeaders.contentTypeHeader,
          (type.startsWith('video/') || type.startsWith('audio/'))
              ? type
              : 'application/octet-stream');
      for (final header in [
        'content-length',
        'content-range',
        'accept-ranges'
      ]) {
        final value = result.headers.value(header);
        if (value != null) out.headers.set(header, value);
      }
      error = null;
      if (request.method == 'HEAD') {
        await body.stream.drain<void>();
      } else {
        await out.addStream(body.stream);
      }
    } catch (e) {
      if (!_closed && !cancel.isCancelled) {
        error = SynologyErrorHelper.message(e);
        try {
          out.statusCode = HttpStatus.badGateway;
        } catch (_) {}
      }
    } finally {
      try {
        await out.close();
      } catch (_) {}
    }
  }

  Future<void> close() async {
    if (_closed) return;
    _closed = true;
    _client.close(force: true);
    await _server.close(force: true);
  }
}
