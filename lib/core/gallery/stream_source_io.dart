import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';
import 'package:dio/dio.dart';
import '../api/nas_transport.dart';
import '../utils/session_error_helper.dart';

/// One playback, one immutable upstream. The native player only sees a loopback
/// URL and a temporary header, never the authenticated NAS URL or its SID.
class StreamSource {
  StreamSource._(this._server, this._upstream, this._key, this._hls) {
    installNasTransport(_client);
    _server.listen(_serve, onError: (Object _) {});
  }

  final HttpServer _server;
  final Uri _upstream;
  final String _key;
  final bool _hls;
  String? error;
  bool _closed = false;
  static const _maxPlaylistBytes = 2 * 1024 * 1024;
  static final _fragmentRoute = RegExp(r'^/fragment/(\d{1,8})\.ts$');
  static final _fragmentId = RegExp(r'^\d{1,8}$');
  final _client = Dio(BaseOptions(
    connectTimeout: const Duration(seconds: 15),
    receiveTimeout: const Duration(seconds: 25),
    followRedirects: false,
    responseType: ResponseType.stream,
  ));
  Uri get uri =>
      Uri.http('127.0.0.1:${_server.port}', _hls ? '/media.m3u8' : '/media');
  Map<String, String> get headers => {'X-Playback-Key': _key};

  static Future<StreamSource> open(String url, {bool hls = false}) async {
    final upstream = Uri.parse(url);
    if (!{'http', 'https'}.contains(upstream.scheme) ||
        upstream.host.isEmpty ||
        upstream.userInfo.isNotEmpty) {
      throw const FormatException('无效媒体地址');
    }
    final random = Random.secure();
    final key = base64UrlEncode(List.generate(24, (_) => random.nextInt(256)));
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    return StreamSource._(server, upstream, key, hls);
  }

  Future<void> _serve(HttpRequest request) async {
    final out = request.response;
    final cancel = CancelToken();
    out.done.then<void>((_) => cancel.cancel(), onError: (Object _) {
      cancel.cancel();
    });
    try {
      if (_closed ||
          request.headers.value('X-Playback-Key') != _key ||
          !{'GET', 'HEAD'}.contains(request.method)) {
        out.statusCode = HttpStatus.notFound;
        return;
      }
      if (_hls) {
        await _serveHls(request, out, cancel);
        return;
      }
      if (request.uri.toString() != '/media') {
        out.statusCode = HttpStatus.notFound;
        return;
      }
      final range = request.headers.value(HttpHeaders.rangeHeader);
      if (range != null &&
          !RegExp(r'^bytes=(?:\d+-\d*|-\d+)$').hasMatch(range)) {
        out.statusCode = HttpStatus.requestedRangeNotSatisfiable;
        return;
      }
      await _relayBinary(request, out, cancel, _upstream, range: range);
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

  Future<void> _serveHls(
    HttpRequest request,
    HttpResponse out,
    CancelToken cancel,
  ) async {
    if (request.uri.hasQuery) {
      out.statusCode = HttpStatus.notFound;
      return;
    }
    if (request.uri.path == '/media.m3u8') {
      final result = await _client.requestUri<ResponseBody>(_upstream,
          cancelToken: cancel,
          options: Options(
            method: 'GET',
            headers: const {'Accept-Encoding': 'identity'},
          ));
      final body = result.data!;
      final type = result.headers
              .value('content-type')
              ?.split(';')
              .first
              .toLowerCase() ??
          '';
      if (result.statusCode != 200 ||
          type.contains('json') ||
          type == 'text/html') {
        error = '无法读取媒体，请检查网络或访问权限';
        await body.stream.listen(null).cancel();
        out.statusCode = HttpStatus.badGateway;
        return;
      }
      final builder = BytesBuilder(copy: false);
      await for (final chunk in body.stream) {
        if (builder.length + chunk.length > _maxPlaylistBytes) {
          out.statusCode = HttpStatus.badGateway;
          return;
        }
        builder.add(chunk);
      }
      final raw = utf8.decode(builder.takeBytes(), allowMalformed: false);
      final rewritten = _rewritePlaylist(raw);
      if (rewritten == null) {
        error = '无法读取媒体，请检查网络或访问权限';
        out.statusCode = HttpStatus.badGateway;
        return;
      }
      final bytes = utf8.encode(rewritten);
      out.statusCode = HttpStatus.ok;
      out.headers.set(HttpHeaders.cacheControlHeader, 'private, no-store');
      out.headers
          .set(HttpHeaders.contentTypeHeader, 'application/vnd.apple.mpegurl');
      out.contentLength = bytes.length;
      error = null;
      if (request.method != 'HEAD') out.add(bytes);
      return;
    }
    final match = _fragmentRoute.firstMatch(request.uri.path);
    if (match == null) {
      out.statusCode = HttpStatus.notFound;
      return;
    }
    final fragId = match.group(1)!;
    final upstream = _upstream.replace(queryParameters: {
      ..._upstream.queryParameters,
      'fragment_id': fragId,
    });
    final range = request.headers.value(HttpHeaders.rangeHeader);
    if (range != null && !RegExp(r'^bytes=(?:\d+-\d*|-\d+)$').hasMatch(range)) {
      out.statusCode = HttpStatus.requestedRangeNotSatisfiable;
      return;
    }
    await _relayBinary(request, out, cancel, upstream,
        range: range, fallbackContentType: 'video/mp2t');
  }

  String? _rewritePlaylist(String raw) {
    final lines = const LineSplitter().convert(raw);
    if (lines.isEmpty || lines.first.trim() != '#EXTM3U') return null;
    final streamId = _upstream.queryParameters['id'];
    final out = <String>[];
    for (final line in lines) {
      final trimmed = line.trim();
      if (trimmed.isEmpty) continue;
      if (trimmed.startsWith('#')) {
        if (trimmed.contains('URI=')) return null;
        out.add(trimmed);
        continue;
      }
      final uri = Uri.tryParse(trimmed);
      final fragId = uri?.queryParameters['fragment_id'];
      if (uri == null ||
          uri.origin != _upstream.origin ||
          uri.path != _upstream.path ||
          (streamId != null && uri.queryParameters['id'] != streamId) ||
          fragId == null ||
          !_fragmentId.hasMatch(fragId)) {
        return null;
      }
      out.add('/fragment/$fragId.ts');
    }
    return '${out.join('\n')}\n';
  }

  Future<void> _relayBinary(
    HttpRequest request,
    HttpResponse out,
    CancelToken cancel,
    Uri upstream, {
    String? range,
    String fallbackContentType = 'application/octet-stream',
  }) async {
    final result = await _client.requestUri<ResponseBody>(upstream,
        cancelToken: cancel,
        options: Options(method: request.method, headers: {
          'Accept-Encoding': 'identity',
          if (range != null) 'Range': range,
        }));
    final body = result.data!;
    final type =
        result.headers.value('content-type')?.split(';').first.toLowerCase() ??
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
            : fallbackContentType);
    for (final header in ['content-length', 'content-range', 'accept-ranges']) {
      final value = result.headers.value(header);
      if (value != null) out.headers.set(header, value);
    }
    error = null;
    if (request.method == 'HEAD') {
      await body.stream.drain<void>();
    } else {
      await out.addStream(body.stream);
    }
  }

  Future<void> close() async {
    if (_closed) return;
    _closed = true;
    _client.close(force: true);
    await _server.close(force: true);
  }
}
