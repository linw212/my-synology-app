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
  final String? fileName;
  final List<int>? fileBytes;
  final String? destination;
  final String? username;
  final String? password;
  final String? unzipPassword;
  DownloadCreateTask({
    required this.url,
    this.fileName,
    this.fileBytes,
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
class DownloadClearCompleted extends DownloadEvent {
  final List<String> ids;
  DownloadClearCompleted(this.ids);
}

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
  final DownloadStat stat;
  final String? message;

  DownloadLoaded({
    required this.tasks,
    this.message,
  }) : stat = DownloadStat(
          speedDownload: tasks.fold(0, (n, t) => n + t.speed),
          speedUpload: tasks.fold(0, (n, t) => n + t.uploadSpeed),
          activeDownload: tasks.where((t) => t.isDownloading).length,
          activeUpload: tasks.where((t) => t.uploadSpeed > 0).length,
        );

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
  bool _isVisible = false;
  bool _reading = false;
  bool _mutating = false;
  int _revision = 0;

  DownloadBloc(
      {required SynologyApi api, required String server, required String sid})
      : _api = api,
        _server = server,
        _sid = sid,
        super(DownloadInitial()) {
    on<DownloadVisibilityChanged>((event, emit) {
      if (_isVisible == event.isVisible) return;
      _isVisible = event.isVisible;
      _refreshTimer?.cancel();
      if (_isVisible) add(DownloadRefresh());
    });
    on<DownloadRefresh>((event, emit) => _load(emit));
    on<DownloadLoadTasks>((event, emit) => _load(emit));
    on<DownloadCreateTask>((e, emit) => _run(
        emit,
        () => _api.createDownloadTask(
            server: _server,
            sid: _sid,
            uri: e.url,
            destination: e.destination,
            username: e.username,
            password: e.password,
            unzipPassword: e.unzipPassword,
            fileName: e.fileName,
            fileBytes: e.fileBytes)));
    on<DownloadDeleteTask>((e, emit) => _run(
        emit,
        () => _api.deleteDownloadTask(
            server: _server, sid: _sid, taskId: e.taskId)));
    on<DownloadPauseTask>((e, emit) => _run(
        emit,
        () => _api.pauseDownloadTask(
            server: _server, sid: _sid, taskId: e.taskId)));
    on<DownloadResumeTask>((e, emit) => _run(
        emit,
        () => _api.resumeDownloadTask(
            server: _server, sid: _sid, taskId: e.taskId)));
    on<DownloadRetryTask>((e, emit) => _run(
        emit,
        () => _api.retryDownloadTask(
            server: _server, sid: _sid, taskId: e.taskId)));
    on<DownloadClearCompleted>((e, emit) async {
      final current = state;
      if (current is! DownloadLoaded) return;
      final ids = current.tasks
          .where((t) => t.isFinished && e.ids.contains(t.id))
          .map((t) => t.id);
      if (ids.isNotEmpty) {
        await _run(
            emit,
            () => _api.deleteDownloadTask(
                server: _server, sid: _sid, taskId: ids.join(',')));
      }
    });
  }

  void _schedule() {
    _refreshTimer?.cancel();
    if (!_isVisible || isClosed || state is DownloadSessionExpired) return;
    final current = state;
    final busy = current is DownloadLoaded &&
        current.tasks.any((t) => t.isDownloading || t.uploadSpeed > 0);
    _refreshTimer =
        Timer(Duration(seconds: busy ? 2 : 10), () => add(DownloadRefresh()));
  }

  Future<void> _run(
      Emitter<DownloadState> emit, Future<void> Function() action) async {
    if (_mutating) return;
    _mutating = true;
    _refreshTimer?.cancel();
    ++_revision;
    _reading = false;
    try {
      await action();
    } catch (e) {
      if (emit.isDone) return;
      if (SynologyErrorHelper.isSessionExpired(e)) {
        emit(DownloadSessionExpired());
        return;
      }
      final current = state;
      final message = '操作失败。${SynologyErrorHelper.message(e)}';
      if (current is DownloadLoaded) {
        emit(DownloadLoaded(tasks: current.tasks, message: message));
      } else {
        emit(DownloadError(message: message));
      }
    } finally {
      _mutating = false;
    }
    if (!isClosed) add(DownloadRefresh());
  }

  Future<void> _load(Emitter<DownloadState> emit) async {
    if (_reading || _mutating) return;
    _reading = true;
    final revision = ++_revision;
    final current = state;
    if (current is! DownloadLoaded) emit(DownloadLoading());
    try {
      final data = await _api.listDownloadTasks(server: _server, sid: _sid);
      if (revision != _revision || emit.isDone) return;
      final tasks = (data['tasks'] as List? ?? const [])
          .map((json) => DownloadTask.fromJson(json))
          .toList();
      emit(DownloadLoaded(tasks: tasks));
    } catch (e) {
      if (revision != _revision || emit.isDone) return;
      if (SynologyErrorHelper.isSessionExpired(e)) {
        emit(DownloadSessionExpired());
      } else if (current is DownloadLoaded) {
        emit(DownloadLoaded(
            tasks: current.tasks,
            message: '${SynologyErrorHelper.message(e)}。已保留上次结果'));
      } else {
        emit(DownloadError(
            message: SynologyErrorHelper.parseErrorCode(e) == 105
                ? '无权限访问下载管理'
                : '获取任务失败。${SynologyErrorHelper.message(e)}'));
      }
    } finally {
      if (revision == _revision) {
        _reading = false;
        _schedule();
      }
    }
  }

  @override
  Future<void> close() {
    _refreshTimer?.cancel();
    return super.close();
  }
}
