import '../../api/synology_api.dart';
import '../../api/synology_photos_api.dart';
import '../models/photo_item.dart';

/// 图库仓库 - 封装 Synology Photos API 调用
class GalleryRepository {
  final SynologyPhotosApi _api;

  /// FileStation 客户端：照片上传走 FileStation（传入 /home/Photos
  /// 后由 Synology Photos 自动索引），null 时上传功能不可用
  final SynologyApi? _fileApi;

  GalleryRepository(this._api, [this._fileApi]);

  /// 获取个人空间照片列表
  Future<PhotoListResult<PhotoItem>> listPersonalPhotos({
    required String server,
    required String sid,
    int offset = 0,
    int limit = 100,
    String sortBy = 'takentime',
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
      limit: data['limit'] as int? ?? 0,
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
      limit: data['limit'] as int? ?? 0,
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
      limit: data['limit'] as int? ?? 0,
    );
  }

  /// 获取缩略图 URL
  String getThumbnailUrl({
    required String server,
    required String sid,
    required String photoId,
    String size = 'medium',
    String? cacheKey,
  }) {
    return _api.getThumbnailUrl(
      server: server,
      sid: sid,
      photoId: photoId,
      size: size,
      cacheKey: cacheKey,
    );
  }

  /// 获取原始照片 URL
  String getOriginalUrl({
    required String server,
    required String sid,
    required String photoId,
    String? cacheKey,
  }) {
    return _api.getOriginalUrl(
      server: server,
      sid: sid,
      photoId: photoId,
      cacheKey: cacheKey,
    );
  }

  /// 上传照片到个人空间（经 FileStation 写入 /home/Photos，Photos 自动索引）
  /// 返回 true 表示仓库具备上传能力且上传成功
  Future<bool> uploadPhoto({
    required String server,
    required String sid,
    required String fileName,
    required List<int> fileBytes,
  }) async {
    final fileApi = _fileApi;
    if (fileApi == null) return false;
    await fileApi.upload(
      server: server,
      sid: sid,
      destFolderPath: '/home/Photos',
      fileName: fileName,
      fileBytes: fileBytes,
      overwrite: true,
    );
    return true;
  }

  /// 删除照片/视频
  Future<void> deletePhoto({
    required String server,
    required String sid,
    required String photoId,
  }) {
    return _api.deletePhoto(server: server, sid: sid, photoId: photoId);
  }
}

/// 照片列表结果
class PhotoListResult<T> {
  final List<T> items;
  final int total;
  final int offset;

  /// 请求时的页大小。SYNO.Foto 不返回 total，满页时假定还有下一页
  final int limit;

  const PhotoListResult({
    required this.items,
    required this.total,
    required this.offset,
    this.limit = 0,
  });

  bool get hasMore =>
      limit > 0 ? items.length >= limit : offset + items.length < total;
}
