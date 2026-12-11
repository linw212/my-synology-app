import 'dart:async';
import 'package:flutter_bloc/flutter_bloc.dart';
import '../models/download_task.dart';
import '../../../core/api/synology_api.dart';
import '../../utils/session_error_helper.dart';

// ===== Events =====

abstract class DownloadEvent {}

/// 加载下载任务列表
class DownloadLoadTasks extends DownloadEvent {}

/// 创建下载任务
class DownloadCreateTask extends DownloadEvent {
  final String url;
  final String? destination;
  final String? username;
  final String? password;
  final String? unzipPassword;
  DownloadCreateTask({
    required this.url,
    this.destination,
    this.username,
    this.password,
    this.unzipPassword,
  });
}

/// 删除下载任务
class DownloadDeleteTask extends DownloadEvent {
  final String taskId;
  DownloadDeleteTask({required this.taskId});
}

/// 批量清除已完成下载任务
class DownloadClearCompleted extends DownloadEvent {}

/// 暂停下载任务
class DownloadPauseTask extends DownloadEvent {
  final String taskId;
  DownloadPauseTask({required this.taskId});
}

/// 继续下载任务
class DownloadResumeTask extends DownloadEvent {
  final String taskId;
  DownloadResumeTask({required this.taskId});
}

/// 重试下载任务
class DownloadRetryTask extends DownloadEvent {
  final String taskId;
  DownloadRetryTask({required this.taskId});
}

/// 刷新任务列表
class DownloadRefresh extends DownloadEvent {}

/// 页面可见性变化
class DownloadVisibilityChanged extends DownloadEvent {
  final bool isVisible;
  DownloadVisibilityChanged({required this.isVisible});
}

// ===== States =====

abstract class DownloadState {}

class DownloadInitial extends DownloadState {}

class DownloadLoading extends DownloadState {}

class DownloadLoaded extends DownloadState {
  final List<DownloadTask> tasks;
  final DownloadStat? stat;

  DownloadLoaded({
    required this.tasks,
    this.stat,
  });

  /// 获取各状态的任务数量
  int get totalCount => tasks.length;
  int get downloadingCount => tasks.where((t) => t.isDownloading).length;
  int get finishedCount => tasks.where((t) => t.isFinished).length;
  int get errorCount => tasks.where((t) => t.isError).length;
}

class DownloadError extends DownloadState {
  final String message;
  DownloadError({required this.message});
}

/// SID 过期
class DownloadSessionExpired extends DownloadState {}

// ===== BLoC =====

class DownloadBloc extends Bloc<DownloadEvent, DownloadState> {
  final SynologyApi _api;
  final String _server;
  final String _sid;
  Timer? _refreshTimer;
  bool _hasPermission = true;
  bool _isVisible = true;

  // 智能轮询间隔
  static const Duration _activeInterval = Duration(seconds: 2);
  static const Duration _idleInterval = Duration(seconds: 10);

  DownloadBloc({
    required SynologyApi api,
    required String server,
    required String sid,
  })  : _api = api,
        _server = server,
        _sid = sid,
        super(DownloadInitial()) {
    on<DownloadLoadTasks>(_onLoadTasks);
    on<DownloadCreateTask>(_onCreateTask);
    on<DownloadDeleteTask>(_onDeleteTask);
    on<DownloadClearCompleted>(_onClearCompleted);
    on<DownloadPauseTask>(_onPauseTask);
    on<DownloadResumeTask>(_onResumeTask);
    on<DownloadRefresh>(_onRefresh);
    on<DownloadVisibilityChanged>(_onVisibilityChanged);

    // 启动后自动加载
    add(DownloadLoadTasks());
  }

  /// 根据任务状态智能调整轮询间隔
  void _updateRefreshTimer() {
    _refreshTimer?.cancel();

    if (!_isVisible) return;

    final currentState = state;
    final hasActiveTasks = currentState is DownloadLoaded &&
        currentState.tasks.any((t) => t.isDownloading);

    final interval = hasActiveTasks ? _activeInterval : _idleInterval;
    _refreshTimer = Timer.periodic(interval, (_) {
      add(DownloadRefresh());
    });
  }

  /// 处理页面可见性变化
  void _onVisibilityChanged(
    DownloadVisibilityChanged event,
    Emitter<DownloadState> emit,
  ) {
    _isVisible = event.isVisible;
    if (_isVisible) {
      add(DownloadRefresh());
    }
    _updateRefreshTimer();
  }

  Future<void> _onLoadTasks(
    DownloadLoadTasks event,
    Emitter<DownloadState> emit,
  ) async {
    if (!_hasPermission) return;

    emit(DownloadLoading());

    try {
      // listDownloadTasks 在成功时返回 NAS 内层 data 节点
      // （形如 {"offset":0,"tasks":[],"total":0}），失败时直接抛异常，
      // 因此这里无需再判断 success，直接取 tasks 即可。
      final response = await _api.listDownloadTasks(server: _server, sid: _sid);

      final tasks = (response['tasks'] as List?)
              ?.map((json) => DownloadTask.fromJson(json))
              .toList() ??
          [];

      emit(DownloadLoaded(tasks: tasks));
      _updateRefreshTimer();
    } catch (e) {
      if (SynologyErrorHelper.isSessionExpired(e)) {
        emit(DownloadSessionExpired());
      } else if (e.toString().contains('105')) {
        _hasPermission = false;
        emit(DownloadError(message: '无权限访问下载管理'));
      } else {
        emit(DownloadError(message: '网络错误: $e'));
      }
    }
  }

  Future<void> _onCreateTask(
    DownloadCreateTask event,
    Emitter<DownloadState> emit,
  ) async {
    try {
      await _api.createDownloadTask(
        server: _server,
        sid: _sid,
        uri: event.url,
        destination: event.destination,
        username: event.username,
        password: event.password,
        unzipPassword: event.unzipPassword,
      );

      // 创建成功后刷新列表
      add(DownloadLoadTasks());
    } catch (e) {
      emit(DownloadError(message: '创建下载任务失败: $e'));
    }
  }

  Future<void> _onDeleteTask(
    DownloadDeleteTask event,
    Emitter<DownloadState> emit,
  ) async {
    try {
      await _api.deleteDownloadTask(
        server: _server,
        sid: _sid,
        taskId: event.taskId,
      );
      add(DownloadLoadTasks());
    } catch (e) {
      emit(DownloadError(message: '删除任务失败: $e'));
    }
  }


  Future<void> _onClearCompleted(
    DownloadClearCompleted event,
    Emitter<DownloadState> emit,
  ) async {
    final current = state;
    if (current is! DownloadLoaded) return;
    final completedIds =
        current.tasks.where((t) => t.isFinished).map((t) => t.id).toList();
    if (completedIds.isEmpty) return;

    try {
      for (final id in completedIds) {
        await _api.deleteDownloadTask(
          server: _server,
          sid: _sid,
          taskId: id,
        );
      }
      add(DownloadLoadTasks());
    } catch (e) {
      if (SynologyErrorHelper.isSessionExpired(e)) {
        _refreshTimer?.cancel();
        emit(DownloadSessionExpired());
      } else {
        emit(DownloadError(message: '清除已完成任务失败: $e'));
      }
    }
  }

  Future<void> _onPauseTask(
    DownloadPauseTask event,
    Emitter<DownloadState> emit,
  ) async {
    try {
      await _api.pauseDownloadTask(
        server: _server,
        sid: _sid,
        taskId: event.taskId,
      );
      add(DownloadLoadTasks());
    } catch (e) {
      emit(DownloadError(message: '暂停任务失败: $e'));
    }
  }

  Future<void> _onResumeTask(
    DownloadResumeTask event,
    Emitter<DownloadState> emit,
  ) async {
    try {
      await _api.resumeDownloadTask(
        server: _server,
        sid: _sid,
        taskId: event.taskId,
      );
      add(DownloadLoadTasks());
    } catch (e) {
      emit(DownloadError(message: '继续任务失败: $e'));
    }
  }

  Future<void> _onRefresh(
    DownloadRefresh event,
    Emitter<DownloadState> emit,
  ) async {
    if (!_hasPermission) return;

    try {
      final response = await _api.listDownloadTasks(server: _server, sid: _sid);

      final tasks = (response['tasks'] as List?)
              ?.map((json) => DownloadTask.fromJson(json))
              .toList() ??
          [];

      emit(DownloadLoaded(tasks: tasks));
      _updateRefreshTimer();
    } catch (e) {
      if (SynologyErrorHelper.isSessionExpired(e)) {
        _refreshTimer?.cancel();
        emit(DownloadSessionExpired());
      }
    }
  }

  @override
  Future<void> close() {
    _refreshTimer?.cancel();
    return super.close();
  }
}
