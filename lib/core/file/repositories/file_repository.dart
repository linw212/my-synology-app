import 'dart:convert';
import 'package:dio/dio.dart';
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
      server: server,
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
    bool recursive = false,
  }) async {
    await _api.delete(
      server: server,
      sid: sid,
      paths: jsonEncode(paths),
      recursive: recursive,
    );
  }

  /// 重命名文件/文件夹
  Future<void> renameFile({
    required String server,
    required String sid,
    required String path,
    required String newName,
  }) async {
    await _api.rename(
      server: server,
      sid: sid,
      path: path,
      newName: newName,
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
    List<String>? paths,
  }) {
    return _api.getDownloadUrl(
      server: server,
      sid: sid,
      path: path,
      paths: paths,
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
      finished: data['finished'] as bool? ?? false,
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

  Future<String> copyMove(
          {required String server,
          required String sid,
          required List<String> paths,
          required String destFolder,
          required bool move}) =>
      _api.copyMove(
          server: server,
          sid: sid,
          paths: paths,
          destFolder: destFolder,
          move: move);

  /// 获取后台任务列表
  Future<List<Map<String, dynamic>>> getBackgroundTasks({
    required String server,
    required String sid,
  }) async {
    return await _api.getBackgroundTasks(server: server, sid: sid);
  }

  /// 停止后台任务
  Future<void> stopBackgroundTask({
    required String server,
    required String sid,
    required String taskId,
  }) async {
    await _api.stopBackgroundTask(server: server, sid: sid, taskId: taskId);
  }

  /// 上传文件到 NAS
  Future<void> upload({
    required String server,
    required String sid,
    required String destFolderPath,
    required String fileName,
    required List<int> fileBytes,
    ProgressCallback? onProgress,
    CancelToken? cancelToken,
    bool overwrite = false,
  }) async {
    await _api.upload(
      server: server,
      sid: sid,
      destFolderPath: destFolderPath,
      fileName: fileName,
      fileBytes: fileBytes,
      onProgress: onProgress,
      cancelToken: cancelToken,
      overwrite: overwrite,
    );
  }

  // ===== 文件共享链接 =====

  /// 创建文件共享链接
  Future<Map<String, dynamic>> createSharingLink({
    required String server,
    required String sid,
    required String path,
    String? password,
    int validDays = 0,
    bool expiredDate = false,
    String? date,
  }) async {
    return await _api.createSharingLink(
      server: server,
      sid: sid,
      path: path,
      password: password,
      validDays: validDays,
      expiredDate: expiredDate,
      date: date,
    );
  }

  /// 获取共享链接列表
  Future<FileListResult<SharingLink>> listSharingLinks({
    required String server,
    required String sid,
    int offset = 0,
    int limit = 0,
  }) async {
    final data = await _api.listSharingLinks(
      server: server,
      sid: sid,
      offset: offset,
      limit: limit,
    );
    final links = (data['links'] as List? ?? const [])
        .map((m) => SharingLink.fromMap(m as Map<String, dynamic>))
        .toList();
    return FileListResult(
      items: links,
      total: data['total'] as int? ?? 0,
      offset: data['offset'] as int? ?? 0,
    );
  }

  /// 删除共享链接
  Future<void> deleteSharingLink({
    required String server,
    required String sid,
    required String linkId,
  }) async {
    await _api.deleteSharingLink(
      server: server,
      sid: sid,
      linkId: linkId,
    );
  }

  /// 清除过期共享链接
  Future<void> clearExpiredSharingLinks({
    required String server,
    required String sid,
  }) async {
    await _api.clearExpiredSharingLinks(server: server, sid: sid);
  }

  /// 编辑共享链接
  Future<void> editSharingLink({
    required String server,
    required String sid,
    required String linkId,
    String? password,
    int? validDays,
    bool? expiredDate,
    String? date,
  }) async {
    await _api.editSharingLink(
      server: server,
      sid: sid,
      linkId: linkId,
      password: password,
      validDays: validDays,
      expiredDate: expiredDate,
      date: date,
    );
  }
}

/// 文件列表结果（含总数，用于分页）
class FileListResult<T> {
  final List<T> items;
  final int total;
  final int offset;
  final bool finished;

  const FileListResult({
    required this.items,
    required this.total,
    required this.offset,
    this.finished = false,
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
