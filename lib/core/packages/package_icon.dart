import 'dart:async';
import 'dart:collection';
import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';

const _limit = 256 * 1024;
final _dataPrefix =
    RegExp(r'^data:image/(?:png|jpeg|webp);base64,', caseSensitive: false);
final _ctrlChars = RegExp(r'[\x00-\x1f\x7f]');
final _pkgId = RegExp(r'^[a-zA-Z0-9][a-zA-Z0-9._+-]{0,127}$');

bool _supported(Uint8List bytes) {
  if (bytes.length < 12 || bytes.length > _limit) return false;
  final data = ByteData.sublistView(bytes);
  return data.getUint32(0) == 0x89504e47 && data.getUint32(4) == 0x0d0a1a0a ||
      data.getUint16(0) == 0xffd8 && bytes[2] == 0xff ||
      data.getUint32(0) == 0x52494646 && data.getUint32(8) == 0x57454250;
}

Uint8List? packageIcon(Object? value) {
  if (value is! String || value.length > 350000) return null;
  final start = _dataPrefix.firstMatch(value)?.end ?? 0;
  if (start == 0 &&
      !value.startsWith('iVBOR') &&
      !value.startsWith('/9j/') &&
      !value.startsWith('UklGR')) {
    return null;
  }
  try {
    final data = base64Decode(value.substring(start));
    return _supported(data) ? data : null;
  } on FormatException {
    return null;
  }
}

({Uint8List? bytes, String? path}) parsePackageIcon(
    Object? Function(String) field) {
  String? path;
  for (final key in const [
    'icon_256',
    'package_icon_256',
    'icon_120',
    'icon_72',
    'icon',
    'package_icon',
    'icons',
    'icon_url'
  ]) {
    final value = field(key);
    final choices = value is Map
        ? [
            for (final size in ['256', '120', '72', '64', '48', '32', 'url'])
              value[size]
          ]
        : value is List
            ? value.take(8)
            : [value];
    for (final choice in choices) {
      final bytes = packageIcon(choice);
      if (bytes != null) return (bytes: bytes, path: null);
      if (choice is String && _staticPath(choice) != null) path ??= choice;
    }
  }
  return (bytes: null, path: path);
}

// Reject encoded separators, traversal, credentials and dynamic endpoints
// before URI normalization. Only retain static raster asset references.
Uri? _staticPath(String value) {
  if (value.length > 1024 ||
      value.startsWith('//') ||
      value.contains('..') ||
      !RegExp(r'^[a-zA-Z0-9_./:+\[\]-]+\.(png|jpe?g|webp)$',
              caseSensitive: false)
          .hasMatch(value)) {
    return null;
  }
  final uri = Uri.tryParse(value);
  if (uri == null ||
      (uri.hasScheme && !['https', 'http'].contains(uri.scheme))) {
    return null;
  }
  return uri;
}

Uri? _validHttpUrl(Object? value) {
  if (value is! String || value.length > 1024 || _ctrlChars.hasMatch(value)) {
    return null;
  }
  final trimmed = value.trim();
  if (trimmed.isEmpty) return null;
  final uri = Uri.tryParse(trimmed);
  if (uri == null ||
      !['https', 'http'].contains(uri.scheme) ||
      uri.host.isEmpty ||
      uri.userInfo.isNotEmpty) {
    return null;
  }
  return uri;
}

/// Extract a remote thumbnail URL to forward strictly to the NAS itself via
/// `SYNO.Core.Package.Thumb.Server`. Never fetched directly by the client.
String? parsePackageThumbLink(Object? Function(String) field) {
  for (final key in const ['thumbnail_retina', 'thumbnail']) {
    final raw = field(key);
    final items = raw is List ? raw.take(8) : [raw];
    String? preferred256;
    String? lastValid;
    for (final item in items) {
      final uri = _validHttpUrl(item);
      if (uri == null) continue;
      final normalized = uri.toString();
      lastValid = normalized;
      if (preferred256 == null && normalized.contains('256')) {
        preferred256 = normalized;
      }
    }
    if (preferred256 != null) return preferred256;
    if (lastValid != null) return lastValid;
  }
  return null;
}

class PackageIconCache {
  PackageIconCache(this._dio, this._server, this._cancel, {String sid = ''})
      : _sid = sid;
  final Dio _dio;
  final String _server;
  final String _sid;
  final CancelToken _cancel;
  static const _maxEntries = 256;
  static const _maxConcurrent = 6;
  int _active = 0;
  final _waiters = Queue<Completer<void>>();
  final _cache = <String, Future<Uint8List?>>{};
  final _bytes = <String, Uint8List>{};
  final _failed = <String>{};

  void clear() {
    _cache.clear();
    _bytes.clear();
    _failed.clear();
    while (_waiters.isNotEmpty) {
      final waiter = _waiters.removeFirst();
      if (!waiter.isCompleted) waiter.complete();
    }
  }

  void clearFailures() {
    for (final key in _failed) {
      _cache.remove(key);
    }
    _failed.clear();
  }

  Uri? _validBase() {
    final base = Uri.tryParse(_server);
    if (_cancel.isCancelled ||
        base == null ||
        base.host.isEmpty ||
        !['https', 'http'].contains(base.scheme) ||
        base.userInfo.isNotEmpty) {
      return null;
    }
    return base;
  }

  String? _entryEndpoint() {
    final base = _validBase();
    if (base == null || _sid.isEmpty) return null;
    final prefix = base.path.replaceFirst(RegExp(r'/+$'), '');
    return '${base.origin}$prefix/webapi/entry.cgi';
  }

  String? _resolveTarget(String value) {
    final uri = _staticPath(value);
    final base = _validBase();
    if (uri == null ||
        base == null ||
        uri.hasScheme && (uri.host.isEmpty || uri.origin != base.origin)) {
      return null;
    }
    final prefix = base.path.replaceFirst(RegExp(r'/+$'), '');
    var path = uri.path;
    if (prefix.isNotEmpty && path.startsWith('$prefix/')) {
      path = path.substring(prefix.length);
    }
    if (!path.startsWith('/')) path = '/$path';
    if (!path.startsWith('/webman/') && !path.startsWith('/webdefault/')) {
      return null;
    }
    return '${base.origin}$prefix$path';
  }

  String? _thumbKey(String id, String version) {
    if (!_pkgId.hasMatch(id) || _entryEndpoint() == null) return null;
    return 'thumb:$id:$version';
  }

  String? _serverThumbKey(String id, String version, String link) {
    if (!_pkgId.hasMatch(id) ||
        _validHttpUrl(link) == null ||
        _entryEndpoint() == null) {
      return null;
    }
    return 'server_thumb:$id:$version:$link';
  }

  Uint8List? peek(String value) {
    final target = _resolveTarget(value);
    return target == null ? null : _bytes[target];
  }

  Future<Uint8List?>? load(String value) {
    final target = _resolveTarget(value);
    if (target == null) return null;
    return _loadKey(
      target,
      () => _fetchStream(
        target,
        () => _dio.get<ResponseBody>(
          target,
          options: Options(
            headers: {'Accept': 'image/png,image/jpeg,image/webp'},
            responseType: ResponseType.stream,
            followRedirects: false,
            receiveTimeout: const Duration(seconds: 8),
          ),
          cancelToken: _cancel,
        ),
      ),
    );
  }

  Uint8List? peekInstalledThumb(String id, String version) {
    final key = _thumbKey(id, version);
    return key == null ? null : _bytes[key];
  }

  Future<Uint8List?>? loadInstalledThumb(
    String id,
    String version,
    ({int version, bool json})? cap,
  ) {
    final endpoint = _entryEndpoint();
    final key = _thumbKey(id, version);
    if (cap == null || endpoint == null || key == null) return null;
    final data = <String, String>{
      'api': 'SYNO.Core.Package.Thumb',
      'version': '${cap.version}',
      'method': 'get',
      'name': cap.json ? jsonEncode(id) : id,
      if (version.isNotEmpty) 'ver': cap.json ? jsonEncode(version) : version,
      'size': '128',
      '_sid': _sid,
    };
    return _loadKey(
      key,
      () => _fetchStream(
        key,
        () => _dio.post<ResponseBody>(
          endpoint,
          data: data,
          options: Options(
            contentType: Headers.formUrlEncodedContentType,
            headers: {'Accept': 'image/png,image/jpeg,image/webp'},
            responseType: ResponseType.stream,
            followRedirects: false,
            receiveTimeout: const Duration(seconds: 8),
          ),
          cancelToken: _cancel,
        ),
      ),
    );
  }

  Uint8List? peekCatalogThumb(String id, String version, String link) {
    final key = _serverThumbKey(id, version, link);
    return key == null ? null : _bytes[key];
  }

  Future<Uint8List?>? loadCatalogThumb(
    String id,
    String version,
    String link,
    ({int version, bool json})? cap,
  ) {
    final endpoint = _entryEndpoint();
    final key = _serverThumbKey(id, version, link);
    if (cap == null || endpoint == null || key == null) return null;
    final data = <String, String>{
      'api': 'SYNO.Core.Package.Thumb.Server',
      'version': '${cap.version}',
      'method': 'get',
      'name': cap.json ? jsonEncode(id) : id,
      if (version.isNotEmpty) 'ver': cap.json ? jsonEncode(version) : version,
      'link': cap.json ? jsonEncode(link) : link,
      'size': '128',
      'bls': 'true',
      '_sid': _sid,
    };
    return _loadKey(
      key,
      () => _fetchStream(
        key,
        () => _dio.post<ResponseBody>(
          endpoint,
          data: data,
          options: Options(
            contentType: Headers.formUrlEncodedContentType,
            headers: {'Accept': 'image/png,image/jpeg,image/webp'},
            responseType: ResponseType.stream,
            followRedirects: false,
            receiveTimeout: const Duration(seconds: 8),
          ),
          cancelToken: _cancel,
        ),
      ),
    );
  }

  Future<Uint8List?> _loadKey(String key, Future<Uint8List?> Function() start) {
    final hit = _cache.remove(key);
    if (hit == null && _cache.length >= _maxEntries) {
      final oldest = _cache.keys.first;
      _cache.remove(oldest);
      _bytes.remove(oldest);
      _failed.remove(oldest);
    }
    return _cache[key] = hit ?? start();
  }

  Future<bool> _acquireSlot() async {
    while (!_cancel.isCancelled && _active >= _maxConcurrent) {
      final waiter = Completer<void>();
      _waiters.add(waiter);
      await waiter.future;
    }
    if (_cancel.isCancelled) return false;
    _active++;
    return true;
  }

  void _releaseSlot() {
    if (_active > 0) _active--;
    while (_waiters.isNotEmpty) {
      final next = _waiters.removeFirst();
      if (!next.isCompleted) next.complete();
      if (!_cancel.isCancelled) break;
    }
  }

  Future<Uint8List?> _fetchStream(
    String key,
    Future<Response<ResponseBody>> Function() request,
  ) async {
    void markFailed() {
      if (!_cancel.isCancelled && _cache.containsKey(key)) {
        _failed.add(key);
      }
    }

    var acquired = false;
    try {
      if (_cancel.isCancelled) return null;
      if (_active < _maxConcurrent) {
        _active++;
        acquired = true;
      } else {
        acquired = await _acquireSlot();
        if (!acquired) return null;
      }
      final response = await request();
      if (_cancel.isCancelled) return null;
      if (response.statusCode != 200 || response.data == null) {
        markFailed();
        return null;
      }
      final declaredLength = int.tryParse(
          response.headers.value(Headers.contentLengthHeader) ?? '');
      if (declaredLength != null && declaredLength > _limit) {
        markFailed();
        return null;
      }
      final buffer = BytesBuilder(copy: false);
      await for (final chunk in response.data!.stream) {
        if (_cancel.isCancelled) return null;
        if (buffer.length + chunk.length > _limit) {
          markFailed();
          return null;
        }
        buffer.add(chunk);
      }
      final bytes = buffer.takeBytes();
      if (_cancel.isCancelled) return null;
      if (!_supported(bytes)) {
        markFailed();
        return null;
      }
      if (_cache.containsKey(key)) {
        _bytes[key] = bytes;
        _failed.remove(key);
      }
      return bytes;
    } on Exception {
      markFailed();
      return null;
    } finally {
      if (acquired) _releaseSlot();
    }
  }
}
