import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart' show kIsWeb;

import '../utils/web_hostname.dart';

/// Synology Photos（SYNO.Foto）API 客户端
///
/// 面向 DSM 7.x 的 Synology Photos 套件。旧实现使用 Photo Station 的
/// SYNO.PhotoStation.Album，未安装该套件的 NAS 一律返回 102（API 不存在）。
///
/// 以下接口契约均经真实 NAS（DSM 7.2+，Photos 1.x）实测验证：
/// - 照片列表   SYNO.Foto.Browse.Item list v1 → data.list[]（空结果时无 total 字段）
/// - 相册列表   SYNO.Foto.Browse.Album list v1 → data.list[]（含 item_count）
/// - 相册内照片 Browse.Item list + album_id=[id]（数组格式；devops 账号无相册样本，待真机复核）
/// - 搜索       SYNO.Foto.Search.Search list_item v1（keyword 裸值即可）
/// - 缩略图     SYNO.Foto.Thumbnail get v2：id + cache_key + size=sm|m|xl + type=unit
/// - 原图/视频  SYNO.Foto.Download download v1：unit_id=[id]（数组格式）+ cache_key
class SynologyPhotosApi {
  final Dio _dio;

  SynologyPhotosApi(this._dio);

  /// CORS 代理地址：Web 端按当前页面 hostname 自适应，其余走本机代理
  String get _proxyBase {
    if (kIsWeb) {
      return 'http://${getBrowserHostname() ?? 'localhost'}:3001';
    }
    return 'http://localhost:3001';
  }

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
        .map((m) => _normalizeAlbum((m as Map).cast<String, dynamic>(), server, sid))
        .toList();
    return {
      'albums': list,
      'total': data['total'] as int? ?? list.length,
      'offset': offset,
    };
  }

  /// 相册内照片
  ///
  /// 契约：Browse.Item list + id=<albumId>（标量）+ maxVersion=7（n4s4/synology-api
  /// 同款调用）。注意：该接口在部分 DSM 7.2 构建上对相册 id 的过滤表现不稳定
  /// （同一请求可能返回全部照片或空列表），需真实相册数据进一步复核；
  /// UI 对空列表已做优雅降级。
  Future<Map<String, dynamic>> listAlbumPhotos({
    required String server,
    required String sid,
    required String albumId,
    int offset = 0,
    int limit = 100,
  }) async {
    final data = await _get('SYNO.Foto.Browse.Item', 'list', 7, server, sid, {
      'offset': '$offset',
      'limit': '$limit',
      'id': albumId,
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

  /// 发起 entry.cgi GET 请求，返回 data 部分
  ///
  /// Web 端经 CORS 代理包装完整 URL；IO 端直接请求。数组参数（album_id /
  /// unit_id）使用 NAS 认可的 [v] 格式，经 _encode 统一 URL 编码。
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
      return (response.data['data'] as Map?)?.cast<String, dynamic>() ?? {};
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
          .map((m) => _normalizeItem((m as Map).cast<String, dynamic>(), server, sid))
          .toList(),
      // SYNO.Foto 不返回 total（空结果时连 list 都可能是唯一字段），
      // 这里返回当前已知数量，分页判断交给 hasMore 的满页逻辑
      'total': offset + list.length,
      'offset': offset,
      'limit': limit,
    };
  }

  /// 相册规范化。封面：SYNO.Foto 相册列表未提供可直接引用的封面 URL，
  /// 置 null 走 UI 占位分支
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
      'cover_url': null,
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
