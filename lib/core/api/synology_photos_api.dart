import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart' show kIsWeb;

/// Synology Photos API 客户端
class SynologyPhotosApi {
  final Dio _dio;

  static String get _proxyUrl {
    if (kIsWeb) {
      return 'http://localhost:3001';
    }
    return 'http://localhost:3001';
  }

  SynologyPhotosApi(this._dio);

  /// 获取个人空间照片列表
  /// API: SYNO.PhotoStation.Album, method=list
  Future<Map<String, dynamic>> listPersonalPhotos({
    required String server,
    required String sid,
    int offset = 0,
    int limit = 100,
    String sortBy = 'date_taken',
    String sortOrder = 'desc',
  }) async {
    final normalizedServer = _normalizeServer(server);
    final baseUrl = '$normalizedServer/webapi';
    final queryParams = <String, String>{
      'api': 'SYNO.PhotoStation.Album',
      'version': '1',
      'method': 'list',
      '_sid': sid,
      'type': 'personal',
      'offset': offset.toString(),
      'limit': limit.toString(),
      'sort_by': sortBy,
      'sort_order': sortOrder,
    };

    Response response;
    if (kIsWeb) {
      final query = queryParams.entries
          .map((e) => '${Uri.encodeComponent(e.key)}=${Uri.encodeComponent(e.value)}')
          .join('&');
      response = await _dio.get('$_proxyUrl/?url=${Uri.encodeComponent('$baseUrl/entry.cgi?$query')}');
    } else {
      _dio.options.baseUrl = baseUrl;
      response = await _dio.get('/entry.cgi', queryParameters: queryParams);
    }

    if (response.data['success'] == true) {
      return response.data['data'] ?? {};
    }
    throw Exception('获取照片列表失败: ${response.data['error']?['code']}');
  }

  /// 获取相册列表
  /// API: SYNO.PhotoStation.Album, method=list
  Future<Map<String, dynamic>> listAlbums({
    required String server,
    required String sid,
    int offset = 0,
    int limit = 50,
  }) async {
    final normalizedServer = _normalizeServer(server);
    final baseUrl = '$normalizedServer/webapi';
    final queryParams = <String, String>{
      'api': 'SYNO.PhotoStation.Album',
      'version': '1',
      'method': 'list',
      '_sid': sid,
      'type': 'album',
      'offset': offset.toString(),
      'limit': limit.toString(),
    };

    Response response;
    if (kIsWeb) {
      final query = queryParams.entries
          .map((e) => '${Uri.encodeComponent(e.key)}=${Uri.encodeComponent(e.value)}')
          .join('&');
      response = await _dio.get('$_proxyUrl/?url=${Uri.encodeComponent('$baseUrl/entry.cgi?$query')}');
    } else {
      _dio.options.baseUrl = baseUrl;
      response = await _dio.get('/entry.cgi', queryParameters: queryParams);
    }

    if (response.data['success'] == true) {
      return response.data['data'] ?? {};
    }
    throw Exception('获取相册列表失败: ${response.data['error']?['code']}');
  }

  /// 获取相册内照片
  /// API: SYNO.PhotoStation.Album, method=list
  Future<Map<String, dynamic>> listAlbumPhotos({
    required String server,
    required String sid,
    required String albumId,
    int offset = 0,
    int limit = 100,
  }) async {
    final normalizedServer = _normalizeServer(server);
    final baseUrl = '$normalizedServer/webapi';
    final queryParams = <String, String>{
      'api': 'SYNO.PhotoStation.Album',
      'version': '1',
      'method': 'list',
      '_sid': sid,
      'id': albumId,
      'offset': offset.toString(),
      'limit': limit.toString(),
    };

    Response response;
    if (kIsWeb) {
      final query = queryParams.entries
          .map((e) => '${Uri.encodeComponent(e.key)}=${Uri.encodeComponent(e.value)}')
          .join('&');
      response = await _dio.get('$_proxyUrl/?url=${Uri.encodeComponent('$baseUrl/entry.cgi?$query')}');
    } else {
      _dio.options.baseUrl = baseUrl;
      response = await _dio.get('/entry.cgi', queryParameters: queryParams);
    }

    if (response.data['success'] == true) {
      return response.data['data'] ?? {};
    }
    throw Exception('获取相册照片失败: ${response.data['error']?['code']}');
  }

  /// 搜索照片
  /// API: SYNO.PhotoStation.Search, method=search
  Future<Map<String, dynamic>> searchPhotos({
    required String server,
    required String sid,
    required String keyword,
    int offset = 0,
    int limit = 100,
  }) async {
    final normalizedServer = _normalizeServer(server);
    final baseUrl = '$normalizedServer/webapi';
    final queryParams = <String, String>{
      'api': 'SYNO.PhotoStation.Search',
      'version': '1',
      'method': 'search',
      '_sid': sid,
      'keyword': keyword,
      'offset': offset.toString(),
      'limit': limit.toString(),
    };

    Response response;
    if (kIsWeb) {
      final query = queryParams.entries
          .map((e) => '${Uri.encodeComponent(e.key)}=${Uri.encodeComponent(e.value)}')
          .join('&');
      response = await _dio.get('$_proxyUrl/?url=${Uri.encodeComponent('$baseUrl/entry.cgi?$query')}');
    } else {
      _dio.options.baseUrl = baseUrl;
      response = await _dio.get('/entry.cgi', queryParameters: queryParams);
    }

    if (response.data['success'] == true) {
      return response.data['data'] ?? {};
    }
    throw Exception('搜索照片失败: ${response.data['error']?['code']}');
  }

  /// 获取缩略图 URL
  String getThumbnailUrl({
    required String server,
    required String sid,
    required String photoId,
    String size = 'medium',
  }) {
    return '$server/webapi/entry.cgi?api=SYNO.PhotoStation.Thumb&version=1&method=get&_sid=$sid&id=$photoId&size=$size';
  }

  /// 获取原始照片 URL
  String getOriginalUrl({
    required String server,
    required String sid,
    required String photoId,
  }) {
    return '$server/webapi/entry.cgi?api=SYNO.PhotoStation.File&version=1&method=download&_sid=$sid&id=$photoId';
  }

  String _normalizeServer(String server) {
    var s = server.trim();
    if (!s.startsWith('http://') && !s.startsWith('https://')) {
      s = 'https://$s';
    }
    final uri = Uri.parse(s);
    if (!uri.hasPort) {
      final defaultPort = uri.scheme == 'https' ? '5001' : '5000';
      return '${uri.scheme}://${uri.host}:$defaultPort';
    }
    return s;
  }
}
