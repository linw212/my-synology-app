import 'dart:async';
import 'package:flutter_bloc/flutter_bloc.dart';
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

  FileListLoaded({
    required this.files,
    required this.total,
    required this.currentPath,
    required this.currentName,
    required this.breadcrumbs,
    this.sortBy = 'name',
    this.sortDirection = 'asc',
    this.hasMore = false,
  });
}

class FileError extends FileState {
  final String message;
  FileError(this.message);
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

    // 启动后自动加载共享文件夹
    add(FileLoadShares());
  }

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
    try {
      final result = await _repository.searchFiles(
        server: _server,
        sid: _sid,
        folderPath: event.folderPath ?? '/',
        pattern: event.keyword,
      );
      
      // 搜索任务已创建，等待结果
      add(FileSearchResults(taskId: result.taskId));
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

}