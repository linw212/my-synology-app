import 'dart:async';
import 'package:flutter_bloc/flutter_bloc.dart';
import '../models/system_info.dart';
import '../repositories/system_repository.dart';

// ===== Events =====

abstract class SystemEvent {}

/// 加载系统信息（型号、DSM 版本等）
class SystemLoadInfo extends SystemEvent {}

/// 加载性能数据（CPU、内存、网络、磁盘）
class SystemLoadUtilization extends SystemEvent {}

/// 加载存储空间（卷容量）
class SystemLoadStorage extends SystemEvent {}

/// 刷新全部数据
class SystemRefresh extends SystemEvent {}

// ===== States =====

abstract class SystemState {}

class SystemInitial extends SystemState {}

class SystemLoading extends SystemState {}

class SystemLoaded extends SystemState {
  final SystemInfo? info;
  final SystemUtilization? utilization;
  final List<StorageVolume>? storage;  // 存储卷列表
  final bool storageNoPermission;       // 存储 API 是否无权限
  final bool noPermission;              // 当前用户无权访问性能数据

  SystemLoaded({
    this.info,
    this.utilization,
    this.storage,
    this.storageNoPermission = false,
    this.noPermission = false,
  });

  SystemLoaded copyWith({
    SystemInfo? info,
    SystemUtilization? utilization,
    List<StorageVolume>? storage,
    bool? storageNoPermission,
    bool? noPermission,
  }) {
    return SystemLoaded(
      info: info ?? this.info,
      utilization: utilization ?? this.utilization,
      storage: storage ?? this.storage,
      storageNoPermission: storageNoPermission ?? this.storageNoPermission,
      noPermission: noPermission ?? this.noPermission,
    );
  }
}

class SystemError extends SystemState {
  final String message;
  SystemError(this.message);
}

/// SID 过期，需要重新登录
class SystemSessionExpired extends SystemState {}

// ===== BLoC =====

/// 群晖 API 权限错误码
/// 105: 无权限访问
/// 119: SID 无权限 / 会话失效（应触发重登录，不是显示无权限）
const Set<int> kPermissionErrorCodes = {105, 119};

class SystemBloc extends Bloc<SystemEvent, SystemState> {
  final SystemRepository _repository;
  final String _server;
  final String _sid;
  Timer? _refreshTimer;
  bool _hasUtilPermission = true; // 假设有权限，直到第一次收到 105/119
  bool _hasStoragePermission = true; // 假设有权限

  SystemBloc({
    required SystemRepository repository,
    required String server,
    required String sid,
  })  : _repository = repository,
        _server = server,
        _sid = sid,
        super(SystemInitial()) {
    on<SystemLoadInfo>(_onLoadInfo);
    on<SystemLoadUtilization>(_onLoadUtilization);
    on<SystemLoadStorage>(_onLoadStorage);
    on<SystemRefresh>(_onRefresh);

    // 启动后自动加载
    add(SystemRefresh());

    // 每 5 秒自动刷新性能数据（仅在有权限时）
    _startRefreshTimer();
  }

  /// 从异常信息中解析 error code
  /// API 异常格式: "获取性能数据失败: 105"
  int? _parseErrorCode(Object e) {
    final str = e.toString();
    // 匹配冒号后的纯数字
    final match = RegExp(r':\s*(\d+)').firstMatch(str);
    if (match != null) {
      return int.tryParse(match.group(1)!);
    }
    return null;
  }

  /// 判断异常是否表示"SID 过期"（错误码 119）
  bool _isSessionExpired(Object e) {
    return _parseErrorCode(e) == 119;
  }

  /// 判断异常是否表示"无权限"（仅 105，不含 119）
  bool _isPermissionDenied(Object e) {
    return _parseErrorCode(e) == 105;
  }

  void _startRefreshTimer() {
    _refreshTimer?.cancel();
    if (_hasUtilPermission) {
      _refreshTimer = Timer.periodic(
        const Duration(seconds: 5),
        (_) => add(SystemLoadUtilization()),
      );
    }
  }

  Future<void> _onLoadInfo(
    SystemLoadInfo event,
    Emitter<SystemState> emit,
  ) async {
    try {
      final info = await _repository.getSystemInfo(
        server: _server,
        sid: _sid,
      );
      if (state is SystemLoaded) {
        emit((state as SystemLoaded).copyWith(info: info));
      } else {
        emit(SystemLoaded(info: info));
      }
    } catch (e) {
      print('[SystemBloc] getSystemInfo error: $e');
    }
  }

  Future<void> _onLoadUtilization(
    SystemLoadUtilization event,
    Emitter<SystemState> emit,
  ) async {
    if (!_hasUtilPermission) return; // 已知无权限，跳过

    try {
      // 从当前 SystemInfo 获取 ramSizeMB
      int ramSizeMB = 0;
      if (state is SystemLoaded) {
        ramSizeMB = (state as SystemLoaded).info?.ramSize ?? 0;
      }

      final utilization = await _repository.getSystemUtilization(
        server: _server,
        sid: _sid,
        ramSizeMB: ramSizeMB,
      );
      if (state is SystemLoaded) {
        emit((state as SystemLoaded).copyWith(
          utilization: utilization,
          noPermission: false,
        ));
      } else {
        emit(SystemLoaded(utilization: utilization));
      }
    } catch (e) {
      if (_isSessionExpired(e)) {
        _refreshTimer?.cancel();
        emit(SystemSessionExpired());
        print('[SystemBloc] SID 过期，触发重登录');
        return;
      }
      if (_isPermissionDenied(e)) {
        _hasUtilPermission = false;
        _refreshTimer?.cancel();
        if (state is SystemLoaded) {
          emit((state as SystemLoaded).copyWith(noPermission: true));
        } else {
          emit(SystemLoaded(noPermission: true));
        }
        print('[SystemBloc] 无法访问 Utilization API ($e)，停止轮询');
      } else {
        print('[SystemBloc] getSystemUtilization error: $e');
      }
    }
  }

  Future<void> _onLoadStorage(
    SystemLoadStorage event,
    Emitter<SystemState> emit,
  ) async {
    if (!_hasStoragePermission) return; // 已知无权限

    try {
      final storage = await _repository.getStorageUsage(
        server: _server,
        sid: _sid,
      );
      if (state is SystemLoaded) {
        emit((state as SystemLoaded).copyWith(
          storage: storage,
          storageNoPermission: false,
        ));
      } else {
        emit(SystemLoaded(storage: storage));
      }
    } catch (e) {
      if (_isSessionExpired(e)) {
        _refreshTimer?.cancel();
        emit(SystemSessionExpired());
        print('[SystemBloc] SID 过期，触发重登录');
        return;
      }
      if (_isPermissionDenied(e)) {
        _hasStoragePermission = false;
        if (state is SystemLoaded) {
          emit((state as SystemLoaded).copyWith(storageNoPermission: true));
        } else {
          emit(SystemLoaded(storageNoPermission: true));
        }
        print('[SystemBloc] 无法访问 Storage API ($e)');
      } else {
        print('[SystemBloc] getStorageUsage error: $e');
      }
    }
  }

  Future<void> _onRefresh(
    SystemRefresh event,
    Emitter<SystemState> emit,
  ) async {
    emit(SystemLoading());

    // 分别加载，互不影响
    SystemInfo? info;
    SystemUtilization? utilization;
    List<StorageVolume>? storage;
    bool noPermission = false;
    bool storageNoPermission = false;

    // 加载系统信息（基本都有权限）
    try {
      info = await _repository.getSystemInfo(
        server: _server,
        sid: _sid,
      );
    } catch (e) {
      if (_isSessionExpired(e)) {
        _refreshTimer?.cancel();
        emit(SystemSessionExpired());
        print('[SystemBloc] SID 过期（SystemInfo），触发重登录');
        return;
      }
      print('[SystemBloc] getSystemInfo error: $e');
    }

    // 加载性能数据（可能需要管理员权限）
    try {
      utilization = await _repository.getSystemUtilization(
        server: _server,
        sid: _sid,
        ramSizeMB: info?.ramSize ?? 0,
      );
    } catch (e) {
      if (_isSessionExpired(e)) {
        _refreshTimer?.cancel();
        emit(SystemSessionExpired());
        print('[SystemBloc] SID 过期（Utilization），触发重登录');
        return;
      }
      if (_isPermissionDenied(e)) {
        noPermission = true;
        _hasUtilPermission = false;
        print('[SystemBloc] 无法访问 Utilization API (${e})');
      } else {
        print('[SystemBloc] getSystemUtilization error: $e');
      }
    }

    // 加载存储空间（卷容量）
    try {
      final rawData = await _repository.getStorageUsage(
        server: _server,
        sid: _sid,
      );
      print('[SystemBloc] getStorageUsage: ${rawData.length} volumes');
      storage = rawData;
    } catch (e) {
      if (_isSessionExpired(e)) {
        _refreshTimer?.cancel();
        emit(SystemSessionExpired());
        print('[SystemBloc] SID 过期（Storage），触发重登录');
        return;
      }
      if (_isPermissionDenied(e)) {
        storageNoPermission = true;
        _hasStoragePermission = false;
        print('[SystemBloc] 无法访问 Storage API (${e})');
      } else {
        print('[SystemBloc] getStorageUsage error: $e');
      }
    }

    emit(SystemLoaded(
      info: info,
      utilization: utilization,
      storage: storage,
      storageNoPermission: storageNoPermission,
      noPermission: noPermission,
    ));
  }

  @override
  Future<void> close() {
    _refreshTimer?.cancel();
    return super.close();
  }
}
