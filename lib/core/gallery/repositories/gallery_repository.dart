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
      limit: limit,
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

  Future<void> createAlbum(
          String server, String sid, String name, List<String> ids) =>
      _api.createAlbum(server, sid, name, ids.map(int.parse).toList());
  Future<void> changeAlbumItems(
          String server, String sid, String album, List<String> ids,
          {bool remove = false}) =>
      _api.changeAlbumItems(
          server, sid, int.parse(album), ids.map(int.parse).toList(),
          remove: remove);
  Future<void> renameAlbum(
          String server, String sid, String album, String name) =>
      _api.renameAlbum(server, sid, int.parse(album), name);
  Future<void> setAlbumCover(
          String server, String sid, String album, String photo) =>
      _api.setAlbumCover(server, sid, int.parse(album), int.parse(photo));
  Future<void> deleteAlbum(String server, String sid, String album) =>
      _api.deleteAlbum(server, sid, int.parse(album));
  Future<void> favorite(String server, String sid, String id, bool value) =>
      _api.favorite(server, sid, int.parse(id), value);
  Future<void> describe(String server, String sid, String id, String text) =>
      _api.describe(server, sid, int.parse(id), text);

  Future<int> rootFolder(String server, String sid, bool shared) async {
    final data = await _api.folder(server, sid, 0, shared: shared);
    return int.parse(data['id'].toString());
  }

  Future<List<Map<String, dynamic>>> folders(
          String server, String sid, int parent, bool shared) =>
      _api.folders(server, sid, parent, shared);
  Future<List<PhotoItem>> folderPhotos(
      String server, String sid, int folder, bool shared, int offset) async {
    final data = await _api.folderPhotos(server, sid, folder, shared, offset);
    return (data['photos'] as List).map((m) => PhotoItem.fromMap(m)).toList();
  }

  Future<String> sharePhoto(String server, String sid, PhotoItem photo) async {
    final folderId = photo.folderId;
    if (folderId == null || _fileApi == null) {
      throw Exception('无法取得原图目录，请在文件管理中共享');
    }
    final folder = await _api.folder(server, sid, folderId);
    final name = folder['name']?.toString();
    if (name == null ||
        !name.startsWith('/') ||
        name.split('/').contains('..') ||
        photo.name.isEmpty ||
        photo.name.contains('/') ||
        photo.name == '..' ||
        photo.name == '.') {
      throw Exception('无法确认原图路径');
    }
    final path = '/home/Photos${name == '/' ? '' : name}/${photo.name}';
    final link = await _fileApi!
        .createSharingLink(server: server, sid: sid, path: path, validDays: 7);
    final url = link['url'] as String;
    final uri = Uri.tryParse(url);
    if (uri == null ||
        !['http', 'https'].contains(uri.scheme) ||
        uri.host.isEmpty ||
        uri.userInfo.isNotEmpty ||
        url.contains(sid) ||
        uri.queryParameters.containsKey('_sid')) {
      throw Exception('未取得公开链接');
    }
    return url;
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
      overwrite: false,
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
