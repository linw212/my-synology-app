import '../../api/synology_api.dart';
import '../models/file_item.dart';

/// 文件管理仓库 - 封装 File Station API 调用
class FileRepository {
  final SynologyApi _api;

  FileRepository(this._api);

  /// 获取共享文件夹列表
  Future<FileListResult<SharedFolder>> listSharedFolders({
    required String server,
    required String sid,
    int offset = 0,
    int limit = 50,
  }) async {
    final data = await _api.listSharedFolders(
      server: server,
      sid: sid,
      offset: offset,
      limit: limit,
    );
    final shares = (data['shares'] as List? ?? const [])
        .map((m) => SharedFolder.fromMap(m as Map<String, dynamic>))
        .toList();
    return FileListResult(
      items: shares,
      total: data['total'] as int? ?? 0,
      offset: data['offset'] as int? ?? 0,
    );
  }

  /// 获取指定文件夹内的文件列表
  Future<FileListResult<FileItem>> listFiles({
    required String server,
    required String sid,
    required String folderPath,
    int offset = 0,
    int limit = 50,
    String? sortBy,
    String? sortDirection,
  }) async {
    final data = await _api.listFiles(
      server: server,
      sid: sid,
      folderPath: folderPath,
      offset: offset,
      limit: limit,
      sortBy: sortBy,
      sortDirection: sortDirection,
    );
    final files = (data['files'] as List? ?? const [])
        .map((m) => FileItem.fromMap(m as Map<String, dynamic>))
        .toList();
    return FileListResult(
      items: files,
      total: data['total'] as int? ?? 0,
      offset: data['offset'] as int? ?? 0,
    );
  }

  /// 创建文件夹
  Future<void> createFolder({
    required String server,
    required String sid,
    required String parentPath,
    required String name,
  }) async {
    await _api.createFolder(
      sid: sid,
      folderPath: parentPath,
      name: name,
    );
  }

  /// 删除文件/文件夹
  Future<void> delete({
    required String server,
    required String sid,
    required List<String> paths,
  }) async {
    await _api.delete(
      sid: sid,
      paths: paths.join(','),
    );
  }

  /// 获取缩略图 URL（非代理，直接 NAS）
  String getThumbnailUrl({
    required String server,
    required String sid,
    required String path,
    String size = 'medium',
  }) {
    return _api.getThumbnailUrl(
      server: server,
      sid: sid,
      path: path,
      size: size,
    );
  }

  /// 获取下载 URL
  String getDownloadUrl({
    required String server,
    required String sid,
    required String path,
  }) {
    return _api.getDownloadUrl(
      server: server,
      sid: sid,
      path: path,
    );
  }

  /// 搜索文件
  Future<FileSearchResult> searchFiles({
    required String server,
    required String sid,
    required String folderPath,
    required String pattern,
    bool recursive = true,
  }) async {
    final data = await _api.startSearch(
      server: server,
      sid: sid,
      folderPath: folderPath,
      pattern: pattern,
      recursive: recursive,
    );
    return FileSearchResult(
      taskId: data['taskid'] as String,
      hasNotIndexShare: data['has_not_index_share'] as bool? ?? false,
    );
  }

  /// 获取搜索结果
  Future<FileListResult<FileItem>> getSearchResults({
    required String server,
    required String sid,
    required String taskId,
    int offset = 0,
    int limit = 50,
  }) async {
    final data = await _api.getSearchResults(
      server: server,
      sid: sid,
      taskId: taskId,
      offset: offset,
      limit: limit,
    );
    final files = (data['files'] as List? ?? const [])
        .map((m) => FileItem.fromMap(m as Map<String, dynamic>))
        .toList();
    return FileListResult(
      items: files,
      total: data['total'] as int? ?? files.length,
      offset: data['offset'] as int? ?? 0,
    );
  }

  /// 停止搜索任务
  Future<void> stopSearch({
    required String server,
    required String sid,
    required String taskId,
  }) async {
    await _api.stopSearch(
      server: server,
      sid: sid,
      taskId: taskId,
    );
  }
}

/// 文件列表结果（含总数，用于分页）
class FileListResult<T> {
  final List<T> items;
  final int total;
  final int offset;

  const FileListResult({
    required this.items,
    required this.total,
    required this.offset,
  });

  bool get hasMore => offset + items.length < total;
}

/// 文件搜索结果
class FileSearchResult {
  final String taskId;
  final bool hasNotIndexShare;

  const FileSearchResult({
    required this.taskId,
    this.hasNotIndexShare = false,
  });
}
