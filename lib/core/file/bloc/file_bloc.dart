import 'dart:async';
import 'package:dio/dio.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import '../models/file_item.dart';
import '../../utils/session_error_helper.dart';
import '../repositories/file_repository.dart';

// ===== Events =====

abstract class FileEvent {}

/// 加载共享文件夹列表（顶层）
class FileLoadShares extends FileEvent {}

/// 进入文件夹
class FileNavigateTo extends FileEvent {
  final String path;
  final String name;
  FileNavigateTo({required this.path, required this.name});
}

/// 返回上一级
class FileNavigateBack extends FileEvent {}

/// 刷新当前目录
class FileRefresh extends FileEvent {}

/// 切换排序
class FileChangeSort extends FileEvent {
  final String sortBy;
  final String direction;
  FileChangeSort({required this.sortBy, this.direction = 'asc'});
}

/// 加载更多（分页）
class FileLoadMore extends FileEvent {}

/// 开始搜索文件
class FileSearchStart extends FileEvent {
  final String keyword;
  final String? folderPath;
  FileSearchStart({required this.keyword, this.folderPath});
}

/// 清除搜索结果，返回文件列表
class FileSearchClear extends FileEvent {}

/// 重命名文件/文件夹
class FileRename extends FileEvent {
  final String path;
  final String newName;
  FileRename({required this.path, required this.newName});
}

/// 删除文件/文件夹
class FileDelete extends FileEvent {
  final List<String> paths;
  FileDelete({required this.paths});
}

/// 创建文件夹
class FileCreateFolder extends FileEvent {
  final String name;
  FileCreateFolder({required this.name});
}

/// 切换多选模式
class FileToggleMultiSelect extends FileEvent {}

/// 切换文件选中状态
class FileToggleSelection extends FileEvent {
  final String path;
  FileToggleSelection({required this.path});
}

/// 全选当前目录
class FileSelectAll extends FileEvent {}

/// 清除所有选择
class FileClearSelection extends FileEvent {}

/// 复制文件到目标文件夹
class FileCopy extends FileEvent {
  final List<String> paths;
  final String destFolder;
  FileCopy({required this.paths, required this.destFolder});
}

/// 移动文件到目标文件夹
class FileMoveTo extends FileEvent {
  final List<String> paths;
  final String destFolder;
  FileMoveTo({required this.paths, required this.destFolder});
}

/// 切换视图模式（列表/网格）
class FileToggleViewMode extends FileEvent {}

/// 上传文件
class FileUpload extends FileEvent {
  final String destFolderPath;
  final String fileName;
  final List<int> fileBytes;
  FileUpload({
    required this.destFolderPath,
    required this.fileName,
    required this.fileBytes,
  });
}

/// 创建共享链接
class FileCreateSharingLink extends FileEvent {
  final String path;
  final String? password;
  final int validDays;
  FileCreateSharingLink({
    required this.path,
    this.password,
    this.validDays = 0,
  });
}

/// 获取共享链接列表
class FileLoadSharingLinks extends FileEvent {}

/// 删除共享链接
class FileDeleteSharingLink extends FileEvent {
  final String linkId;
  FileDeleteSharingLink({required this.linkId});
}

/// 查看文件详情
class FileShowDetails extends FileEvent {
  final FileItem file;
  FileShowDetails({required this.file});
}

// ===== States =====

abstract class FileState {}

class FileInitial extends FileState {}

class FileLoading extends FileState {}

/// 显示共享文件夹列表
class FileSharesLoaded extends FileState {
  final List<SharedFolder> shares;
  final int total;
  FileSharesLoaded({required this.shares, required this.total});
}

/// 显示文件列表（某目录内）
class FileListLoaded extends FileState {
  final List<FileItem> files;
  final int total;
  final String currentPath;
  final String currentName;
  final List<PathEntry> breadcrumbs; // 路径导航栈
  final String sortBy;
  final String sortDirection;
  final bool hasMore;
  final bool isMultiSelectMode;
  final Set<String> selectedPaths;
  final bool isGridView;

  FileListLoaded({
    required this.files,
    required this.total,
    required this.currentPath,
    required this.currentName,
    required this.breadcrumbs,
    this.sortBy = 'name',
    this.sortDirection = 'asc',
    this.hasMore = false,
    this.isMultiSelectMode = false,
    this.selectedPaths = const {},
    this.isGridView = false,
  });

  FileListLoaded copyWith({
    List<FileItem>? files,
    int? total,
    String? currentPath,
    String? currentName,
    List<PathEntry>? breadcrumbs,
    String? sortBy,
    String? sortDirection,
    bool? hasMore,
    bool? isMultiSelectMode,
    Set<String>? selectedPaths,
    bool? isGridView,
  }) {
    return FileListLoaded(
      files: files ?? this.files,
      total: total ?? this.total,
      currentPath: currentPath ?? this.currentPath,
      currentName: currentName ?? this.currentName,
      breadcrumbs: breadcrumbs ?? this.breadcrumbs,
      sortBy: sortBy ?? this.sortBy,
      sortDirection: sortDirection ?? this.sortDirection,
      hasMore: hasMore ?? this.hasMore,
      isMultiSelectMode: isMultiSelectMode ?? this.isMultiSelectMode,
      selectedPaths: selectedPaths ?? this.selectedPaths,
      isGridView: isGridView ?? this.isGridView,
    );
  }
}

class FileError extends FileState {
  final String message;
  final FileEvent? retry;
  FileError(this.message, {this.retry});
}

/// 操作成功消息
class FileMessage extends FileState {
  final String message;
  final String? link;
  FileMessage(this.message, {this.link});
}

/// 上传中状态
class FileUploading extends FileState {
  final double progress;
  final String fileName;
  FileUploading({required this.progress, required this.fileName});
}

/// 共享链接列表
class FileSharingLinksLoaded extends FileState {
  final List<SharingLink> links;
  final int total;
  FileSharingLinksLoaded({required this.links, required this.total});
}

/// 文件详情
class FileDetailsLoaded extends FileState {
  final FileItem file;
  FileDetailsLoaded({required this.file});
}

/// SID 过期，需要重新登录
class FileSessionExpired extends FileState {}

/// 搜索中
class FileSearching extends FileState {}

/// 搜索结果
class FileSearchLoaded extends FileState {
  final List<FileItem> files;
  final int total;
  final String taskId;
  final String keyword;
  final bool finished;

  FileSearchLoaded({
    required this.files,
    required this.total,
    required this.taskId,
    required this.keyword,
    this.finished = false,
  });
}

/// 路径导航条目
class PathEntry {
  final String path;
  final String name;
  const PathEntry({required this.path, required this.name});
}

// ===== BLoC =====

class FileBloc extends Bloc<FileEvent, FileState> {
  final FileRepository _repository;
  final String _server;
  final String _sid;

  // 当前浏览状态
  String? _currentPath;
  List<PathEntry> _breadcrumbs = [];
  String _sortBy = 'name';
  String _sortDirection = 'asc';
  int? _pagingGeneration;
  int _generation = 0;
  bool _grid = false;
  String _name = '';
  CancelToken? _upload;
  final void Function(String)? onActivity;
  void cancelUpload() => _upload?.cancel();
  @override
  Future<void> close() {
    cancelUpload();
    return super.close();
  }

  static const int _pageSize = 50;
  // Restore enough rows for the saved scroll offset when returning to a parent.
  final _loadedCounts = <String, int>{};

  FileBloc({
    this.onActivity,
    required FileRepository repository,
    required String server,
    required String sid,
  })  : _repository = repository,
        _server = server,
        _sid = sid,
        super(FileInitial()) {
    on<FileLoadShares>(_onLoadShares);
    on<FileNavigateTo>(_onNavigateTo);
    on<FileNavigateBack>(_onNavigateBack);
    on<FileRefresh>(_onRefresh);
    on<FileChangeSort>(_onChangeSort);
    on<FileLoadMore>(_onLoadMore);
    on<FileSearchStart>(_onSearchStart);
    on<FileSearchClear>(_onSearchClear);
    on<FileRename>(_onRename);
    on<FileDelete>(_onDelete);
    on<FileCreateFolder>(_onCreateFolder);
    on<FileToggleMultiSelect>(_onToggleMultiSelect);
    on<FileToggleSelection>(_onToggleSelection);
    on<FileSelectAll>(_onSelectAll);
    on<FileClearSelection>(_onClearSelection);
    on<FileCopy>(_onCopy);
    on<FileMoveTo>(_onMoveTo);
    on<FileToggleViewMode>(_onToggleViewMode);
    on<FileUpload>(_onUpload);
    on<FileCreateSharingLink>(_onCreateSharingLink);
    on<FileLoadSharingLinks>(_onLoadSharingLinks);
    on<FileDeleteSharingLink>(_onDeleteSharingLink);
    on<FileShowDetails>(_onShowDetails);

    // 启动后自动加载共享文件夹
    add(FileLoadShares());
  }

  FileRepository get repository => _repository;
  String get server => _server;
  String get sid => _sid;

  /// 从异常信息中解析 error code
  /// 支持格式: "获取文件列表失败: 119" 或 JSON 中的 "code":119
  bool _isSessionExpired(Object e) => SynologyErrorHelper.isSessionExpired(e);

  bool _isIndexError(Object e) => SynologyErrorHelper.isIndexError(e);

  Future<void> _onLoadShares(
      FileLoadShares event, Emitter<FileState> emit) async {
    final generation = ++_generation;
    _currentPath = null;
    _breadcrumbs = [];
    emit(FileLoading());
    try {
      final result = await _repository.listSharedFolders(
          server: _server, sid: _sid, limit: 0);
      if (generation == _generation) {
        emit(FileSharesLoaded(shares: result.items, total: result.total));
      }
    } catch (e) {
      if (generation == _generation) {
        emit(_isSessionExpired(e)
            ? FileSessionExpired()
            : FileError('加载共享文件夹失败。${SynologyErrorHelper.message(e)}'));
      }
    }
  }

  Future<void> _onNavigateTo(
      FileNavigateTo event, Emitter<FileState> emit) async {
    final parents = _breadcrumbs.indexWhere((p) => p.path == event.path);
    if (parents >= 0) {
      _breadcrumbs = _breadcrumbs.take(parents).toList();
    } else if (_currentPath != event.path) {
      _breadcrumbs.add(PathEntry(
          path: _currentPath ?? '',
          name: _currentPath == null ? '共享文件夹' : _name));
    }
    _currentPath = event.path;
    _name = event.name;
    await _onRefresh(FileRefresh(), emit);
  }

  Future<void> _onNavigateBack(
      FileNavigateBack event, Emitter<FileState> emit) async {
    if (_breadcrumbs.isEmpty || _breadcrumbs.last.path.isEmpty) {
      await _onLoadShares(FileLoadShares(), emit);
      return;
    }
    final parent = _breadcrumbs.removeLast();
    _currentPath = parent.path;
    _name = parent.name;
    await _onRefresh(FileRefresh(), emit);
  }

  Future<void> _onRefresh(FileRefresh event, Emitter<FileState> emit) async {
    final path = _currentPath;
    if (path == null) return _onLoadShares(FileLoadShares(), emit);
    final generation = ++_generation;
    emit(FileLoading());
    try {
      final result = await _repository.listFiles(
          server: _server,
          sid: _sid,
          folderPath: path,
          sortBy: _sortBy,
          sortDirection: _sortDirection,
          limit: _loadedCounts[path] ?? _pageSize);
      if (generation != _generation) return;
      emit(FileListLoaded(
          files: result.items,
          total: result.total,
          currentPath: path,
          currentName: _name,
          breadcrumbs: List.of(_breadcrumbs),
          sortBy: _sortBy,
          sortDirection: _sortDirection,
          hasMore: result.hasMore,
          isGridView: _grid));
    } catch (e) {
      if (generation == _generation) {
        emit(_isSessionExpired(e)
            ? FileSessionExpired()
            : FileError('加载目录失败。${SynologyErrorHelper.message(e)}'));
      }
    }
  }

  Future<void> _onChangeSort(
      FileChangeSort event, Emitter<FileState> emit) async {
    _loadedCounts.clear();
    _sortBy = event.sortBy;
    _sortDirection = event.direction;
    if (_currentPath == null) return; // 共享文件夹列表不排序
    add(FileRefresh());
  }

  Future<void> _onLoadMore(FileLoadMore event, Emitter<FileState> emit) async {
    if (_currentPath == null) return;
    final current = state;
    if (current is! FileListLoaded || !current.hasMore) return;

    final generation = _generation;
    if (_pagingGeneration == generation) return;
    _pagingGeneration = generation;
    try {
      final result = await _repository.listFiles(
          server: _server,
          sid: _sid,
          folderPath: current.currentPath,
          offset: current.files.length,
          sortBy: _sortBy,
          sortDirection: _sortDirection,
          limit: _pageSize);
      final latest = state;
      if (generation != _generation || latest is! FileListLoaded) return;
      _loadedCounts[current.currentPath] =
          current.files.length + result.items.length;
      emit(latest.copyWith(
          files: [...latest.files, ...result.items],
          total: result.total,
          hasMore: result.items.isNotEmpty && result.hasMore));
    } catch (e) {
      if (generation == _generation) {
        emit(_isSessionExpired(e)
            ? FileSessionExpired()
            : FileError('加载下一页失败。${SynologyErrorHelper.message(e)}'));
      }
    } finally {
      if (_pagingGeneration == generation) _pagingGeneration = null;
    }
  }

  // ===== 搜索相关 =====

  Future<void> _onSearchStart(
      FileSearchStart event, Emitter<FileState> emit) async {
    final generation = ++_generation;
    bool active() => generation == _generation && !emit.isDone && !isClosed;
    emit(FileSearching());
    final keyword = event.keyword.trim();
    final results = <String, FileItem>{};
    void publish(bool finished) {
      if (active()) {
        emit(FileSearchLoaded(
            files: results.values.toList(),
            total: results.length,
            keyword: keyword,
            taskId: '',
            finished: finished));
      }
    }

    // 每个任务都单独分页。目录切换、清除搜索和新查询会让旧查询失效。
    Future<bool> collect(String folder) async {
      final task = await _repository.searchFiles(
          server: _server, sid: _sid, folderPath: folder, pattern: keyword);
      try {
        if (folder == '/' && task.hasNotIndexShare) return false;
        var offset = 0;
        var idle = 0;
        while (active()) {
          final page = await _repository.getSearchResults(
              server: _server,
              sid: _sid,
              taskId: task.taskId,
              offset: offset,
              limit: 200);
          if (!active()) break;
          final before = results.length;
          for (final item in page.items) {
            results[item.path] = item;
          }
          offset += page.items.length;
          if (page.finished && (offset >= page.total || page.items.isEmpty)) {
            break;
          }
          if (results.length > before) {
            idle = 0;
            publish(false);
            if (offset < page.total) continue;
          }
          if (++idle > 120) throw Exception('搜索超时，请缩小搜索范围重试');
          await Future<void>.delayed(const Duration(milliseconds: 500));
        }
        return true;
      } finally {
        if (task.taskId.isNotEmpty) {
          try {
            await _repository.stopSearch(
                server: _server, sid: _sid, taskId: task.taskId);
          } catch (_) {/* 已结束或已被 DSM 回收 */}
        }
      }
    }

    try {
      final folder = event.folderPath ?? '/';
      bool completed;
      try {
        completed = await collect(folder);
      } catch (e) {
        if (folder != '/' || !_isIndexError(e)) rethrow;
        completed = false;
      }
      if (!completed && active()) {
        final shares = await _repository.listSharedFolders(
            server: _server, sid: _sid, limit: 0);
        for (final share in shares.items) {
          if (!active()) return;
          try {
            await collect(share.path);
          } catch (e) {
            if (!_isIndexError(e) &&
                !SynologyErrorHelper.isPermissionDenied(e)) {
              rethrow;
            }
          }
        }
      }
      publish(true);
    } catch (e) {
      if (active()) {
        emit(_isSessionExpired(e)
            ? FileSessionExpired()
            : FileError('搜索失败。${SynologyErrorHelper.message(e)}',
                retry: event));
      }
    }
  }

  Future<void> _onSearchClear(FileSearchClear event, Emitter<FileState> emit) =>
      _onRefresh(FileRefresh(), emit);

  Future<void> _onRename(FileRename event, Emitter<FileState> emit) async {
    try {
      await _repository.renameFile(
        server: _server,
        sid: _sid,
        path: event.path,
        newName: event.newName,
      );
      if (isClosed || emit.isDone) return;
      onActivity?.call('重命名为 ${event.newName}');
      add(FileRefresh());
    } catch (e) {
      if (_isSessionExpired(e)) {
        emit(FileSessionExpired());
        return;
      }
      emit(FileError('重命名失败。${SynologyErrorHelper.message(e)}'));
    }
  }

  Future<void> _onDelete(FileDelete event, Emitter<FileState> emit) async {
    try {
      await _repository.delete(
        server: _server,
        sid: _sid,
        paths: event.paths,
      );
      if (isClosed || emit.isDone) return;
      onActivity?.call('已提交删除 ${event.paths.length} 项');
      add(FileRefresh());
    } catch (e) {
      if (_isSessionExpired(e)) {
        emit(FileSessionExpired());
        return;
      }
      emit(FileError('删除失败。${SynologyErrorHelper.message(e)}'));
    }
  }

  Future<void> _onCreateFolder(
      FileCreateFolder event, Emitter<FileState> emit) async {
    if (_currentPath == null) {
      emit(FileError('请先进入一个文件夹'));
      return;
    }
    try {
      await _repository.createFolder(
        server: _server,
        sid: _sid,
        parentPath: _currentPath!,
        name: event.name,
      );
      if (isClosed || emit.isDone) return;
      onActivity?.call('新建文件夹 ${event.name}');
      add(FileRefresh());
    } catch (e) {
      if (_isSessionExpired(e)) {
        emit(FileSessionExpired());
        return;
      }
      emit(FileError('创建文件夹失败。${SynologyErrorHelper.message(e)}'));
    }
  }

  // ===== 多选模式 =====

  void _onToggleMultiSelect(
      FileToggleMultiSelect event, Emitter<FileState> emit) {
    final current = state;
    if (current is! FileListLoaded) return;

    emit(current.copyWith(
      isMultiSelectMode: !current.isMultiSelectMode,
      selectedPaths: const {},
    ));
  }

  void _onToggleSelection(FileToggleSelection event, Emitter<FileState> emit) {
    final current = state;
    if (current is! FileListLoaded) return;

    final newSelected = Set<String>.from(current.selectedPaths);
    if (newSelected.contains(event.path)) {
      newSelected.remove(event.path);
    } else {
      newSelected.add(event.path);
    }

    emit(current.copyWith(selectedPaths: newSelected));
  }

  void _onSelectAll(FileSelectAll event, Emitter<FileState> emit) {
    final current = state;
    if (current is! FileListLoaded) return;

    final allPaths = current.files.map((f) => f.path).toSet();
    emit(current.copyWith(selectedPaths: allPaths));
  }

  void _onClearSelection(FileClearSelection event, Emitter<FileState> emit) {
    final current = state;
    if (current is! FileListLoaded) return;

    emit(current.copyWith(selectedPaths: const {}));
  }

  // ===== 复制/移动 =====

  Future<void> _onCopy(FileCopy event, Emitter<FileState> emit) async {
    try {
      await _repository.copyMove(
        server: _server,
        move: false,
        sid: _sid,
        paths: event.paths,
        destFolder: event.destFolder,
      );
      if (isClosed || emit.isDone) return;
      onActivity?.call('已提交复制 ${event.paths.length} 项');
      emit(FileMessage('已添加到复制队列，可在后台任务中查看'));
      add(FileRefresh());
    } catch (e) {
      if (_isSessionExpired(e)) {
        emit(FileSessionExpired());
        return;
      }
      emit(FileError('复制失败。${SynologyErrorHelper.message(e)}'));
    }
  }

  Future<void> _onMoveTo(FileMoveTo event, Emitter<FileState> emit) async {
    try {
      await _repository.copyMove(
        server: _server,
        move: true,
        sid: _sid,
        paths: event.paths,
        destFolder: event.destFolder,
      );
      if (isClosed || emit.isDone) return;
      onActivity?.call('已提交移动 ${event.paths.length} 项');
      emit(FileMessage('已添加到移动队列，可在后台任务中查看'));
      add(FileRefresh());
    } catch (e) {
      if (_isSessionExpired(e)) {
        emit(FileSessionExpired());
        return;
      }
      emit(FileError('移动失败。${SynologyErrorHelper.message(e)}'));
    }
  }

  // ===== 视图模式 =====

  void _onToggleViewMode(FileToggleViewMode event, Emitter<FileState> emit) {
    final current = state;
    if (current is! FileListLoaded) return;

    _grid = !current.isGridView;
    emit(current.copyWith(isGridView: _grid));
  }

  // ===== 上传文件 =====

  Future<void> _onUpload(FileUpload event, Emitter<FileState> emit) async {
    if (_upload != null) return;
    final token = _upload = CancelToken();
    emit(FileUploading(progress: 0, fileName: event.fileName));
    try {
      await _repository.upload(
        server: _server,
        sid: _sid,
        destFolderPath: event.destFolderPath,
        fileName: event.fileName,
        fileBytes: event.fileBytes,
        cancelToken: token,
        onProgress: (sent, total) {
          if (!emit.isDone && total > 0 && state is FileUploading) {
            emit(FileUploading(
                progress: (sent / total).clamp(0, 1),
                fileName: event.fileName));
          }
        },
      );
      if (isClosed || emit.isDone) return;
      onActivity?.call('上传 ${event.fileName}');
      emit(FileMessage('上传成功: ${event.fileName}'));
      add(FileRefresh());
    } catch (e) {
      if (_isSessionExpired(e)) {
        emit(FileSessionExpired());
        return;
      }
      if (token.isCancelled) {
        if (!isClosed) {
          emit(FileMessage('已取消上传'));
          add(FileRefresh());
        }
        return;
      }
      emit(FileError('上传失败。${SynologyErrorHelper.message(e)}'));
    } finally {
      _upload = null;
    }
  }

  // ===== 共享链接 =====

  Future<void> _onCreateSharingLink(
      FileCreateSharingLink event, Emitter<FileState> emit) async {
    try {
      final result = await _repository.createSharingLink(
        server: _server,
        sid: _sid,
        path: event.path,
        password: event.password,
        validDays: event.validDays,
      );
      if (isClosed || emit.isDone) return;
      final url = result['url'] as String? ?? '';
      emit(FileMessage('共享链接已创建', link: url));
      add(FileRefresh());
    } catch (e) {
      if (_isSessionExpired(e)) {
        emit(FileSessionExpired());
        return;
      }
      emit(FileError('创建共享链接失败。${SynologyErrorHelper.message(e)}'));
    }
  }

  Future<void> _onLoadSharingLinks(
      FileLoadSharingLinks event, Emitter<FileState> emit) async {
    final generation = ++_generation;
    emit(FileLoading());
    try {
      final result =
          await _repository.listSharingLinks(server: _server, sid: _sid);
      if (generation != _generation) return;
      emit(FileSharingLinksLoaded(
        links: result.items,
        total: result.total,
      ));
    } catch (e) {
      if (_isSessionExpired(e)) {
        emit(FileSessionExpired());
        return;
      }
      emit(FileError('获取共享链接列表失败。${SynologyErrorHelper.message(e)}',
          retry: event));
    }
  }

  Future<void> _onDeleteSharingLink(
      FileDeleteSharingLink event, Emitter<FileState> emit) async {
    try {
      await _repository.deleteSharingLink(
        server: _server,
        sid: _sid,
        linkId: event.linkId,
      );
      if (isClosed || emit.isDone) return;
      emit(FileMessage('共享链接已删除'));
      add(FileLoadSharingLinks());
    } catch (e) {
      if (_isSessionExpired(e)) {
        emit(FileSessionExpired());
        return;
      }
      emit(FileError('删除共享链接失败。${SynologyErrorHelper.message(e)}'));
    }
  }

  // ===== 文件详情 =====

  void _onShowDetails(FileShowDetails event, Emitter<FileState> emit) {
    emit(FileDetailsLoaded(file: event.file));
  }
}
