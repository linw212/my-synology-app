import 'dart:convert';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart' show kIsWeb;

import 'synology_api.dart';
import 'web_proxy_helper.dart';

/// Synology Photos（SYNO.Foto）API 客户端
///
/// 面向 DSM 7.x 的 Synology Photos 套件。旧实现使用 Photo Station 的
/// SYNO.PhotoStation.Album，未安装该套件的 NAS 一律返回 102（API 不存在）。
///
/// 以下为本客户端使用的参数。相册写操作与共享空间仍需在目标 Photos 版本核对。
/// - 照片列表   SYNO.Foto.Browse.Item list v1 → data.list[]（空结果时无 total 字段）
/// - 相册列表   SYNO.Foto.Browse.Album list v1 → data.list[]（含 item_count）
/// - 相册内照片 Browse.Item list v2 + album_id
/// - 搜索       SYNO.Foto.Search.Search list_item v1（keyword 裸值即可）
/// - 缩略图     SYNO.Foto.Thumbnail get v2：id + cache_key + size=sm|m|xl + type=unit
/// - 原图/视频  SYNO.Foto.Download download v1：unit_id=[id]（数组格式）+ cache_key
class SynologyPhotosApi {
  final Dio _dio;

  SynologyPhotosApi(this._dio);

  /// CORS 代理地址：Web 端按当前页面 hostname 自适应，其余走本机代理
  String get _proxyBase => WebProxyHelper.proxyBaseUrl;

  // ===== 数据接口（返回规范化 map：{photos/albums, total, offset}） =====

  /// 个人空间照片列表
  Future<Map<String, dynamic>> listPersonalPhotos({
    required String server,
    required String sid,
    int offset = 0,
    int limit = 100,
    String sortBy = 'takentime',
    String sortOrder = 'desc',
  }) async {
    final data = await _get('SYNO.Foto.Browse.Item', 'list', 1, server, sid, {
      'offset': '$offset',
      'limit': '$limit',
      'sort_by': _mapSortKey(sortBy),
      'sort_direction': sortOrder,
      'additional': '["thumbnail","resolution","orientation"]',
    });
    return _normalizeItems(data, server, sid, offset: offset, limit: limit);
  }

  /// 相册列表
  Future<Map<String, dynamic>> listAlbums({
    required String server,
    required String sid,
    int offset = 0,
    int limit = 50,
  }) async {
    final data = await _get('SYNO.Foto.Browse.Album', 'list', 1, server, sid, {
      'offset': '$offset',
      'limit': '$limit',
    });
    final list = (data['list'] as List? ?? const [])
        .map((m) =>
            _normalizeAlbum((m as Map).cast<String, dynamic>(), server, sid))
        .toList();
    return {
      'albums': list,
      'total': data['total'] as int? ?? offset + list.length,
      'limit': limit,
      'offset': offset,
    };
  }

  /// 相册内照片
  ///
  Future<Map<String, dynamic>> listAlbumPhotos({
    required String server,
    required String sid,
    required String albumId,
    int offset = 0,
    int limit = 100,
  }) async {
    final data = await _get('SYNO.Foto.Browse.Item', 'list', 2, server, sid, {
      'offset': '$offset',
      'limit': '$limit',
      'album_id': albumId,
      'additional': '["thumbnail","resolution","orientation"]',
    });
    return _normalizeItems(data, server, sid, offset: offset, limit: limit);
  }

  /// 按关键词搜索照片/视频
  Future<Map<String, dynamic>> searchPhotos({
    required String server,
    required String sid,
    required String keyword,
    int offset = 0,
    int limit = 100,
  }) async {
    final data =
        await _get('SYNO.Foto.Search.Search', 'list_item', 1, server, sid, {
      'keyword': keyword,
      'offset': '$offset',
      'limit': '$limit',
      'additional': '["thumbnail","resolution","orientation"]',
    });
    return _normalizeItems(data, server, sid, offset: offset, limit: limit);
  }

  /// 缩略图直链（type=unit，size: small/medium/large → sm/m/xl）
  String getThumbnailUrl({
    required String server,
    required String sid,
    required String photoId,
    String size = 'm',
    String? cacheKey,
  }) {
    return '${_normalizeServer(server)}/webapi/entry.cgi?${_encode({
          'api': 'SYNO.Foto.Thumbnail',
          'method': 'get',
          'version': '2',
          'id': photoId,
          'size': _mapSize(size),
          'type': 'unit',
          if (cacheKey != null) 'cache_key': cacheKey,
          '_sid': sid,
        })}';
  }

  /// 删除照片/视频（经真机验证：id 数组格式）
  Future<void> deletePhoto({
    required String server,
    required String sid,
    required String photoId,
  }) async {
    await _get('SYNO.Foto.Browse.Item', 'delete', 1, server, sid, {
      'id': '[$photoId]',
    });
  }

  /// 原始文件直链（照片原图 / 视频源文件，unit_id 为数组格式）
  String getOriginalUrl({
    required String server,
    required String sid,
    required String photoId,
    String? cacheKey,
  }) {
    return '${_normalizeServer(server)}/webapi/entry.cgi?${_encode({
          'api': 'SYNO.Foto.Download',
          'method': 'download',
          'version': '1',
          'unit_id': '[$photoId]',
          if (cacheKey != null) 'cache_key': cacheKey,
          '_sid': sid,
        })}';
  }

  // ===== 内部实现 =====

  Future<Map<String, dynamic>> _browse(String server, String sid,
      String resource, String method, Map<String, Object> fields,
      {bool shared = false, int version = 1}) async {
    final api = 'SYNO.${shared ? "FotoTeam" : "Foto"}.Browse.$resource';
    final response = await _dio.post(
        WebProxyHelper.wrapIfWeb(
            '${_normalizeServer(server)}/webapi/entry.cgi'),
        options: Options(contentType: Headers.formUrlEncodedContentType),
        data: {
          'api': api,
          'version': '$version',
          'method': method,
          '_sid': sid,
          for (final entry in fields.entries) entry.key: jsonEncode(entry.value)
        });
    if (response.data['success'] != true) {
      throw Exception('照片服务请求失败: ${response.data["error"]?["code"]}');
    }
    final data = response.data['data'];
    if (data is Map &&
        data['error_list'] is List &&
        data['error_list'].isNotEmpty) {
      throw Exception('部分项目操作失败，请刷新检查');
    }
    return data is Map<String, dynamic> ? data : {};
  }

  Future<void> createAlbum(
          String server, String sid, String name, List<int> ids) =>
      _browse(server, sid, 'NormalAlbum', 'create',
          {'name': name, if (ids.isNotEmpty) 'item': ids});
  Future<void> changeAlbumItems(
          String server, String sid, int album, List<int> ids,
          {bool remove = false}) =>
      _browse(server, sid, 'NormalAlbum', remove ? 'delete_item' : 'add_item',
          {'id': album, 'item': ids});
  Future<void> renameAlbum(String server, String sid, int album, String name) =>
      _browse(server, sid, 'Album', 'set_name', {'id': album, 'name': name});
  Future<void> setAlbumCover(String server, String sid, int album, int photo) =>
      _browse(
          server, sid, 'Album', 'set_cover', {'id': album, 'id_item': photo});
  Future<void> deleteAlbum(String server, String sid, int album) =>
      _browse(server, sid, 'Album', 'delete', {
        'id': [album]
      });
  Future<void> favorite(String server, String sid, int id, bool favorite) =>
      _browse(
          server,
          sid,
          'Item',
          'set_favorite',
          {
            'id': [id],
            'favorite': favorite
          },
          version: 7);
  Future<void> describe(String server, String sid, int id, String text) =>
      _browse(
          server,
          sid,
          'Item',
          'set',
          {
            'id': [id],
            'description': text
          },
          version: 2);

  Future<Map<String, dynamic>> folder(String server, String sid, int id,
      {bool shared = false}) async {
    final data = await _browse(server, sid, 'Folder', 'get', {'id': id},
        shared: shared, version: 2);
    return data['folder'] as Map<String, dynamic>? ?? data;
  }

  Future<List<Map<String, dynamic>>> folders(
      String server, String sid, int parent, bool shared) async {
    final result = <Map<String, dynamic>>[];
    while (true) {
      final data = await _browse(
          server,
          sid,
          'Folder',
          'list',
          {
            'id': parent,
            'offset': result.length,
            'limit': 100,
            'sort_by': 'filename',
            'sort_direction': 'asc'
          },
          shared: shared,
          version: 2);
      final rows =
          (data['list'] as List? ?? const []).cast<Map<String, dynamic>>();
      if (rows.isNotEmpty &&
          result.isNotEmpty &&
          rows.last['id'] == result.last['id']) {
        break;
      }
      result.addAll(rows);
      if (rows.length < 100) break;
    }
    return result;
  }

  Future<Map<String, dynamic>> folderPhotos(
      String server, String sid, int id, bool shared, int offset) async {
    final data = await _browse(
        server,
        sid,
        'Item',
        'list',
        {
          'folder_id': id,
          'offset': offset,
          'limit': 100,
          'additional': ['thumbnail', 'resolution', 'orientation', 'video_meta']
        },
        shared: shared,
        version: 2);
    final normalized =
        _normalizeItems(data, server, sid, offset: offset, limit: 100);
    if (shared) {
      for (final item in normalized['photos']) {
        for (final key in ['original_url', 'thumbnail_url']) {
          item[key] = item[key]
              .toString()
              .replaceFirst('api=SYNO.Foto.', 'api=SYNO.FotoTeam.');
        }
      }
    }
    return normalized;
  }

  /// 发起 entry.cgi GET 请求，返回 data 部分
  ///
  /// Web 端经 CORS 代理包装完整 URL。unit_id 等数组参数经 _encode 统一编码。
  Future<Map<String, dynamic>> _get(
    String api,
    String method,
    int version,
    String server,
    String sid,
    Map<String, String> params,
  ) async {
    final query = _encode({
      'api': api,
      'method': method,
      'version': '$version',
      ...params,
      '_sid': sid,
    });
    final url = '${_normalizeServer(server)}/webapi/entry.cgi?$query';

    Response response;
    if (kIsWeb) {
      response = await _dio.get('$_proxyBase/?url=${Uri.encodeComponent(url)}');
    } else {
      response = await _dio.get(url);
    }

    if (response.data['success'] == true) {
      final value = response.data['data'];
      if (value is Map &&
          value['error_list'] is List &&
          (value['error_list'] as List).isNotEmpty) {
        throw Exception('操作未完成');
      }
      return (value as Map?)?.cast<String, dynamic>() ?? {};
    }
    throw Exception('$api.$method 失败: ${response.data['error']?['code']}');
  }

  /// 把 SYNO.Foto item 规范化为 PhotoItem.fromMap 期望的结构
  Map<String, dynamic> _normalizeItem(
    Map<String, dynamic> item,
    String server,
    String sid,
  ) {
    final additional =
        (item['additional'] as Map?)?.cast<String, dynamic>() ?? {};
    final thumbnail =
        (additional['thumbnail'] as Map?)?.cast<String, dynamic>() ?? {};
    final resolution =
        (additional['resolution'] as Map?)?.cast<String, dynamic>() ?? {};
    final videoMeta =
        (additional['video_meta'] as Map?)?.cast<String, dynamic>() ?? {};
    final cacheKey = thumbnail['cache_key']?.toString();

    return {
      'id': item['id']?.toString() ?? '',
      'folder_id': item['folder_id'],
      'name': item['filename']?.toString() ?? '',
      'file_size': item['filesize'],
      'date_taken': item['time'],
      'type': item['type']?.toString(),
      'cache_key': cacheKey,
      'thumbnail_url': getThumbnailUrl(
        server: server,
        sid: sid,
        photoId: item['id']?.toString() ?? '',
        size: 'medium',
        cacheKey: cacheKey,
      ),
      'original_url': getOriginalUrl(
        server: server,
        sid: sid,
        photoId: item['id']?.toString() ?? '',
        cacheKey: cacheKey,
      ),
      'width': resolution['width'],
      'height': resolution['height'],
      'video_duration': videoMeta['duration']?.toString(),
    };
  }

  Map<String, dynamic> _normalizeItems(
    Map<String, dynamic> data,
    String server,
    String sid, {
    required int offset,
    required int limit,
  }) {
    final list = data['list'] as List? ?? const [];
    return {
      'photos': list
          .map((m) =>
              _normalizeItem((m as Map).cast<String, dynamic>(), server, sid))
          .toList(),
      // SYNO.Foto 不返回 total（空结果时连 list 都可能是唯一字段），
      // 这里返回当前已知数量，分页判断交给 hasMore 的满页逻辑
      'total': offset + list.length,
      'offset': offset,
      'limit': limit,
    };
  }

  /// 仅在响应包含有效封面 ID 时构建缩略图地址。
  Map<String, dynamic> _normalizeAlbum(
    Map<String, dynamic> album,
    String server,
    String sid,
  ) {
    return {
      'id': album['id']?.toString() ?? '',
      'name': album['name']?.toString() ?? '',
      'photo_count': album['item_count'],
      'created_at': album['create_time'],
      'modified_at': album['end_time'],
      'cover_url': album['cover'] is int && album['cover'] > 0
          ? getThumbnailUrl(
              server: server, sid: sid, photoId: album['cover'].toString())
          : null,
    };
  }

  /// 旧调用方传入 PhotoStation 风格的排序键，映射到 SYNO.Foto 认可的值
  String _mapSortKey(String sortBy) {
    switch (sortBy) {
      case 'date_taken':
      case 'taken_time':
        return 'takentime';
      case 'filename':
      case 'file_name':
        return 'filename';
      case 'filesize':
        return 'filesize';
      default:
        return 'takentime';
    }
  }

  /// 缩略图尺寸映射：调用方使用 PhotoStation 风格的尺寸名
  String _mapSize(String size) {
    switch (size) {
      case 'small':
        return 'sm';
      case 'medium':
        return 'm';
      case 'large':
      case 'xl':
        return 'xl';
      case 'sm':
      case 'm':
        return size;
      default:
        return 'm';
    }
  }

  String _encode(Map<String, String> params) => params.entries
      .map((e) =>
          '${Uri.encodeComponent(e.key)}=${Uri.encodeComponent(e.value)}')
      .join('&');

  String _normalizeServer(String server) => SynologyApi.normalizeServer(server);
}
