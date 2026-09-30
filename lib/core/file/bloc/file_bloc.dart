import 'dart:async';
import 'package:flutter_bloc/flutter_bloc.dart';
import '../../utils/safe_log.dart';
import '../models/file_item.dart';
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

/// 获取搜索结果
class FileSearchResults extends FileEvent {
  final String taskId;
  FileSearchResults({required this.taskId});
}

/// 停止搜索
class FileSearchStop extends FileEvent {
  final String taskId;
  FileSearchStop({required this.taskId});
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
  FileError(this.message);
}

/// 操作成功消息
class FileMessage extends FileState {
  final String message;
  FileMessage(this.message);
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
  int _currentOffset = 0;
  static const int _pageSize = 50;

  FileBloc({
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
    on<FileSearchResults>(_onSearchResults);
    on<FileSearchStop>(_onSearchStop);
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
  int? _parseErrorCode(Object e) {
    final str = e.toString();
    // 匹配冒号后的纯数字
    final match = RegExp(r':\s*(\d+)').firstMatch(str);
    if (match != null) {
      return int.tryParse(match.group(1)!);
    }
    return null;
  }

  bool _isSessionExpired(Object e) => _parseErrorCode(e) == 119;

  /// 搜索接口因共享文件夹未建立索引返回 600
  bool _isIndexError(Object e) => _parseErrorCode(e) == 600;

  Future<void> _onLoadShares(
      FileLoadShares event, Emitter<FileState> emit) async {
    emit(FileLoading());
    try {
      final result = await _repository.listSharedFolders(
        server: _server,
        sid: _sid,
        limit: 100,
      );
      _currentPath = null;
      _breadcrumbs = [];
      emit(FileSharesLoaded(
        shares: result.items,
        total: result.total,
      ));
    } catch (e) {
      if (_isSessionExpired(e)) {
        emit(FileSessionExpired());
        return;
      }
      emit(FileError('加载共享文件夹失败: $e'));
    }
  }

  Future<void> _onNavigateTo(
      FileNavigateTo event, Emitter<FileState> emit) async {
    // 如果从共享文件夹列表进入，推入根作为第一层
    if (_currentPath == null) {
      _breadcrumbs = [const PathEntry(path: '', name: '共享文件夹')];
    } else {
      // 避免重复推入相同路径
      if (_breadcrumbs.isEmpty || _breadcrumbs.last.path != _currentPath) {
        final currentState = state;
        String name = '';
        if (currentState is FileListLoaded) {
          name = currentState.currentName;
        }
        _breadcrumbs.add(PathEntry(path: _currentPath!, name: name));
      }
    }

    _currentPath = event.path;
    _currentOffset = 0;

    emit(FileLoading());
    try {
      final result = await _repository.listFiles(
        server: _server,
        sid: _sid,
        folderPath: event.path,
        sortBy: _sortBy,
        sortDirection: _sortDirection,
        limit: _pageSize,
      );
      emit(FileListLoaded(
        files: result.items,
        total: result.total,
        currentPath: event.path,
        currentName: event.name,
        breadcrumbs: List.of(_breadcrumbs),
        sortBy: _sortBy,
        sortDirection: _sortDirection,
        hasMore: result.hasMore,
      ));
    } catch (e) {
      if (_isSessionExpired(e)) {
        emit(FileSessionExpired());
        return;
      }
      emit(FileError('加载文件列表失败: $e'));
    }
  }

  Future<void> _onNavigateBack(
      FileNavigateBack event, Emitter<FileState> emit) async {
    if (_breadcrumbs.isEmpty) {
      // 已经在顶层，回到共享文件夹列表
      add(FileLoadShares());
      return;
    }

    final prev = _breadcrumbs.removeLast();
    _currentPath = prev.path.isEmpty ? null : prev.path;

    if (_currentPath == null) {
      add(FileLoadShares());
      return;
    }

    emit(FileLoading());
    try {
      _currentOffset = 0;
      final result = await _repository.listFiles(
        server: _server,
        sid: _sid,
        folderPath: _currentPath!,
        sortBy: _sortBy,
        sortDirection: _sortDirection,
        limit: _pageSize,
      );
      emit(FileListLoaded(
        files: result.items,
        total: result.total,
        currentPath: _currentPath!,
        currentName: prev.name,
        breadcrumbs: List.of(_breadcrumbs),
        sortBy: _sortBy,
        sortDirection: _sortDirection,
        hasMore: result.hasMore,
      ));
    } catch (e) {
      if (_isSessionExpired(e)) {
        emit(FileSessionExpired());
        return;
      }
      emit(FileError('返回失败: $e'));
    }
  }

  Future<void> _onRefresh(
      FileRefresh event, Emitter<FileState> emit) async {
    if (_currentPath == null) {
      add(FileLoadShares());
    } else {
      // 重新加载当前目录
      final path = _currentPath!;
      emit(FileLoading());
      try {
        _currentOffset = 0;
        final result = await _repository.listFiles(
          server: _server,
          sid: _sid,
          folderPath: path,
          sortBy: _sortBy,
          sortDirection: _sortDirection,
          limit: _pageSize,
        );
        final currentName = _breadcrumbs.isNotEmpty
            ? _breadcrumbs.last.name
            : path.split('/').last;
        emit(FileListLoaded(
          files: result.items,
          total: result.total,
          currentPath: path,
          currentName: currentName,
          breadcrumbs: List.of(_breadcrumbs),
          sortBy: _sortBy,
          sortDirection: _sortDirection,
          hasMore: result.hasMore,
        ));
      } catch (e) {
        if (_isSessionExpired(e)) {
          emit(FileSessionExpired());
          return;
        }
        emit(FileError('刷新失败: $e'));
      }
    }
  }

  Future<void> _onChangeSort(
      FileChangeSort event, Emitter<FileState> emit) async {
    _sortBy = event.sortBy;
    _sortDirection = event.direction;
    if (_currentPath == null) return; // 共享文件夹列表不排序
    add(FileRefresh());
  }

  Future<void> _onLoadMore(
      FileLoadMore event, Emitter<FileState> emit) async {
    if (_currentPath == null) return;
    final current = state;
    if (current is! FileListLoaded || !current.hasMore) return;

    _currentOffset += _pageSize;
    try {
      final result = await _repository.listFiles(
        server: _server,
        sid: _sid,
        folderPath: _currentPath!,
        offset: _currentOffset,
        sortBy: _sortBy,
        sortDirection: _sortDirection,
        limit: _pageSize,
      );
      final allFiles = [...current.files, ...result.items];
      emit(FileListLoaded(
        files: allFiles,
        total: result.total,
        currentPath: _currentPath!,
        currentName: current.currentName,
        breadcrumbs: List.of(_breadcrumbs),
        sortBy: _sortBy,
        sortDirection: _sortDirection,
        hasMore: result.hasMore,
      ));
    } catch (e) {
      // 加载更多失败不改变当前状态
      _currentOffset -= _pageSize;
    }
  }


  // ===== 搜索相关 =====

  Future<void> _onSearchStart(
      FileSearchStart event, Emitter<FileState> emit) async {
    emit(FileSearching());
    final folderPath = event.folderPath ?? '/';
    try {
      final result = await _repository.searchFiles(
        server: _server,
        sid: _sid,
        folderPath: folderPath,
        pattern: event.keyword,
      );

      // 根目录未建立搜索索引时，改为逐个共享文件夹搜索
      if (folderPath == '/' && result.hasNotIndexShare) {
        await _searchAcrossShares(event.keyword, emit);
        return;
      }

      // 搜索任务已创建，等待结果
      add(FileSearchResults(taskId: result.taskId));
    } catch (e) {
      // 根目录搜索因未索引抛 600 时，回退为逐共享文件夹搜索
      if (folderPath == '/' && _isIndexError(e)) {
        await _searchAcrossShares(event.keyword, emit);
        return;
      }
      if (_isSessionExpired(e)) {
        emit(FileSessionExpired());
        return;
      }
      emit(FileError('搜索失败: $e'));
    }
  }

  /// 根目录未建立搜索索引时，遍历每个共享文件夹分别搜索并合并结果。
  /// 这是 Synology 官方客户端应对「根聚合搜索不可用」的标准做法。
  Future<void> _searchAcrossShares(
      String keyword, Emitter<FileState> emit) async {
    try {
      final sharesResult = await _repository.listSharedFolders(
        server: _server,
        sid: _sid,
        limit: 100,
      );
      final shares = sharesResult.items;
      final List<FileItem> all = [];
      SafeLog.debug(
          '[searchAcross] 兜底搜索 "$keyword"，共享文件夹数=${shares.length}');

      for (final share in shares) {
        try {
          final r = await _repository.searchFiles(
            server: _server,
            sid: _sid,
            folderPath: share.path,
            pattern: keyword,
          );
          SafeLog.debug(
              '[searchAcross] 共享文件夹=${share.path} taskId=${r.taskId} hasNotIndexShare=${r.hasNotIndexShare}');

          // 注意：has_not_index_share 在部分 DSM 版本 / 账号下，对单共享文件夹
          // （即便已建索引、能返回结果）也会误报为 true。因此不再提前跳过，而是
          // 真正去取结果；仅当 getSearchResults 真正抛错（确实未索引）时才忽略该文件夹。
          var res = await _repository.getSearchResults(
            server: _server,
            sid: _sid,
            taskId: r.taskId,
          );
          // 轮询直到出现结果或搜索完成（小文件夹通常立即完成）
          for (var i = 0; i < 6 && (res.items.isEmpty && !res.finished); i++) {
            await Future.delayed(const Duration(milliseconds: 350));
            res = await _repository.getSearchResults(
              server: _server,
              sid: _sid,
              taskId: r.taskId,
            );
          }
          SafeLog.debug(
              '[searchAcross] ${share.path} 返回 items=${res.items.length} finished=${res.finished}');
          if (res.items.isNotEmpty) all.addAll(res.items);
        } catch (e) {
          // 单个共享文件夹搜索失败（如确实未建索引），记录后继续其他文件夹
          SafeLog.debug('[searchAcross] 共享文件夹=${share.path} 搜索失败(跳过): $e');
        }
      }

      SafeLog.debug('[searchAcross] 合并结果总数=${all.length}');
      emit(FileSearchLoaded(
        files: all,
        total: all.length,
        taskId: '',
        keyword: keyword,
        finished: true,
      ));
    } catch (e) {
      if (_isSessionExpired(e)) {
        emit(FileSessionExpired());
        return;
      }
      emit(FileError('搜索失败: $e'));
    }
  }

  Future<void> _onSearchResults(
      FileSearchResults event, Emitter<FileState> emit) async {
    try {
      final result = await _repository.getSearchResults(
        server: _server,
        sid: _sid,
        taskId: event.taskId,
      );
      
      emit(FileSearchLoaded(
        files: result.items,
        total: result.total,
        taskId: event.taskId,
        keyword: '',
        finished: true,
      ));
    } catch (e) {
      if (_isSessionExpired(e)) {
        emit(FileSessionExpired());
        return;
      }
      emit(FileError('获取搜索结果失败: $e'));
    }
  }

  Future<void> _onSearchStop(
      FileSearchStop event, Emitter<FileState> emit) async {
    try {
      await _repository.stopSearch(
        server: _server,
        sid: _sid,
        taskId: event.taskId,
      );
    } catch (e) {
      // 忽略停止搜索的错误
    }
  }

  Future<void> _onSearchClear(
      FileSearchClear event, Emitter<FileState> emit) async {
    // 清除搜索状态，返回文件列表
    if (_currentPath != null) {
      add(FileNavigateTo(path: _currentPath!, name: ''));
    } else {
      add(FileLoadShares());
    }
  }

  Future<void> _onRename(
      FileRename event, Emitter<FileState> emit) async {
    try {
      await _repository.renameFile(
        server: _server,
        sid: _sid,
        path: event.path,
        newName: event.newName,
      );
      // 重命名成功后刷新当前目录
      add(FileRefresh());
    } catch (e) {
      if (_isSessionExpired(e)) {
        emit(FileSessionExpired());
        return;
      }
      emit(FileError('重命名失败: $e'));
    }
  }

  Future<void> _onDelete(
      FileDelete event, Emitter<FileState> emit) async {
    try {
      await _repository.delete(
        server: _server,
        sid: _sid,
        paths: event.paths,
      );
      // 删除成功后刷新当前目录
      add(FileRefresh());
    } catch (e) {
      if (_isSessionExpired(e)) {
        emit(FileSessionExpired());
        return;
      }
      emit(FileError('删除失败: $e'));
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
      // 创建成功后刷新当前目录
      add(FileRefresh());
    } catch (e) {
      if (_isSessionExpired(e)) {
        emit(FileSessionExpired());
        return;
      }
      emit(FileError('创建文件夹失败: $e'));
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

  void _onToggleSelection(
      FileToggleSelection event, Emitter<FileState> emit) {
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
      await _repository.copy(
        sid: _sid,
        paths: event.paths,
        destFolder: event.destFolder,
      );
      emit(FileMessage('已添加到复制队列'));
      add(FileRefresh());
    } catch (e) {
      if (_isSessionExpired(e)) {
        emit(FileSessionExpired());
        return;
      }
      emit(FileError('复制失败: $e'));
    }
  }

  Future<void> _onMoveTo(FileMoveTo event, Emitter<FileState> emit) async {
    try {
      await _repository.move(
        sid: _sid,
        paths: event.paths,
        destFolder: event.destFolder,
      );
      emit(FileMessage('已添加到移动队列'));
      add(FileRefresh());
    } catch (e) {
      if (_isSessionExpired(e)) {
        emit(FileSessionExpired());
        return;
      }
      emit(FileError('移动失败: $e'));
    }
  }

  // ===== 视图模式 =====

  void _onToggleViewMode(
      FileToggleViewMode event, Emitter<FileState> emit) {
    final current = state;
    if (current is! FileListLoaded) return;

    emit(current.copyWith(isGridView: !current.isGridView));
  }

  // ===== 上传文件 =====

  Future<void> _onUpload(FileUpload event, Emitter<FileState> emit) async {
    emit(FileUploading(progress: 0, fileName: event.fileName));
    try {
      await _repository.upload(
        server: _server,
        sid: _sid,
        destFolderPath: event.destFolderPath,
        fileName: event.fileName,
        fileBytes: event.fileBytes,
      );
      emit(FileMessage('上传成功: ${event.fileName}'));
      add(FileRefresh());
    } catch (e) {
      if (_isSessionExpired(e)) {
        emit(FileSessionExpired());
        return;
      }
      emit(FileError('上传失败: $e'));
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
      final url = result['url'] as String? ?? '';
      emit(FileMessage('共享链接已创建: $url'));
    } catch (e) {
      if (_isSessionExpired(e)) {
        emit(FileSessionExpired());
        return;
      }
      emit(FileError('创建共享链接失败: $e'));
    }
  }

  Future<void> _onLoadSharingLinks(
      FileLoadSharingLinks event, Emitter<FileState> emit) async {
    emit(FileLoading());
    try {
      final result = await _repository.listSharingLinks(sid: _sid);
      emit(FileSharingLinksLoaded(
        links: result.items,
        total: result.total,
      ));
    } catch (e) {
      if (_isSessionExpired(e)) {
        emit(FileSessionExpired());
        return;
      }
      emit(FileError('获取共享链接列表失败: $e'));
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
      emit(FileMessage('共享链接已删除'));
      add(FileLoadSharingLinks());
    } catch (e) {
      if (_isSessionExpired(e)) {
        emit(FileSessionExpired());
        return;
      }
      emit(FileError('删除共享链接失败: $e'));
    }
  }

  // ===== 文件详情 =====

  void _onShowDetails(
      FileShowDetails event, Emitter<FileState> emit) {
    emit(FileDetailsLoaded(file: event.file));
  }

}