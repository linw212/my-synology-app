import '../../api/synology_photos_api.dart';
import '../models/photo_item.dart';

/// 图库仓库 - 封装 Synology Photos API 调用
class GalleryRepository {
  final SynologyPhotosApi _api;

  GalleryRepository(this._api);

  /// 获取个人空间照片列表
  Future<PhotoListResult<PhotoItem>> listPersonalPhotos({
    required String server,
    required String sid,
    int offset = 0,
    int limit = 100,
    String sortBy = 'date_taken',
    String sortOrder = 'desc',
  }) async {
    final data = await _api.listPersonalPhotos(
      server: server,
      sid: sid,
      offset: offset,
      limit: limit,
      sortBy: sortBy,
      sortOrder: sortOrder,
    );
    final photos = (data['photos'] as List? ?? const [])
        .map((m) => PhotoItem.fromMap(m as Map<String, dynamic>))
        .toList();
    return PhotoListResult(
      items: photos,
      total: data['total'] as int? ?? 0,
      offset: data['offset'] as int? ?? 0,
    );
  }

  /// 获取相册列表
  Future<PhotoListResult<Album>> listAlbums({
    required String server,
    required String sid,
    int offset = 0,
    int limit = 50,
  }) async {
    final data = await _api.listAlbums(
      server: server,
      sid: sid,
      offset: offset,
      limit: limit,
    );
    final albums = (data['albums'] as List? ?? const [])
        .map((m) => Album.fromMap(m as Map<String, dynamic>))
        .toList();
    return PhotoListResult(
      items: albums,
      total: data['total'] as int? ?? 0,
      offset: data['offset'] as int? ?? 0,
    );
  }

  /// 获取相册内照片
  Future<PhotoListResult<PhotoItem>> listAlbumPhotos({
    required String server,
    required String sid,
    required String albumId,
    int offset = 0,
    int limit = 100,
  }) async {
    final data = await _api.listAlbumPhotos(
      server: server,
      sid: sid,
      albumId: albumId,
      offset: offset,
      limit: limit,
    );
    final photos = (data['photos'] as List? ?? const [])
        .map((m) => PhotoItem.fromMap(m as Map<String, dynamic>))
        .toList();
    return PhotoListResult(
      items: photos,
      total: data['total'] as int? ?? 0,
      offset: data['offset'] as int? ?? 0,
    );
  }

  /// 搜索照片
  Future<PhotoListResult<PhotoItem>> searchPhotos({
    required String server,
    required String sid,
    required String keyword,
    int offset = 0,
    int limit = 100,
  }) async {
    final data = await _api.searchPhotos(
      server: server,
      sid: sid,
      keyword: keyword,
      offset: offset,
      limit: limit,
    );
    final photos = (data['photos'] as List? ?? const [])
        .map((m) => PhotoItem.fromMap(m as Map<String, dynamic>))
        .toList();
    return PhotoListResult(
      items: photos,
      total: data['total'] as int? ?? 0,
      offset: data['offset'] as int? ?? 0,
    );
  }

  /// 获取缩略图 URL
  String getThumbnailUrl({
    required String server,
    required String sid,
    required String photoId,
    String size = 'medium',
  }) {
    return _api.getThumbnailUrl(
      server: server,
      sid: sid,
      photoId: photoId,
      size: size,
    );
  }

  /// 获取原始照片 URL
  String getOriginalUrl({
    required String server,
    required String sid,
    required String photoId,
  }) {
    return _api.getOriginalUrl(
      server: server,
      sid: sid,
      photoId: photoId,
    );
  }
}

/// 照片列表结果
class PhotoListResult<T> {
  final List<T> items;
  final int total;
  final int offset;

  const PhotoListResult({
    required this.items,
    required this.total,
    required this.offset,
  });

  bool get hasMore => offset + items.length < total;
}
