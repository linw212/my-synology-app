import 'dart:async';
import 'package:flutter_bloc/flutter_bloc.dart';
import '../../utils/safe_log.dart';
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
  final List<Map<String, dynamic>>? networkInterfaces; // 网络接口
  final bool storageNoPermission;       // 存储 API 是否无权限
  final bool noPermission;              // 当前用户无权访问性能数据

  SystemLoaded({
    this.info,
    this.utilization,
    this.storage,
    this.networkInterfaces,
    this.storageNoPermission = false,
    this.noPermission = false,
  });

  SystemLoaded copyWith({
    SystemInfo? info,
    SystemUtilization? utilization,
    List<StorageVolume>? storage,
    List<Map<String, dynamic>>? networkInterfaces,
    bool? storageNoPermission,
    bool? noPermission,
  }) {
    return SystemLoaded(
      info: info ?? this.info,
      utilization: utilization ?? this.utilization,
      storage: storage ?? this.storage,
      networkInterfaces: networkInterfaces ?? this.networkInterfaces,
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

  /// 判断异常是否表示"无权限"（105, 1006 等）
  bool _isPermissionDenied(Object e) {
    final code = _parseErrorCode(e);
    return code == 105 || code == 1006;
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
      SafeLog.debug('[SystemBloc] getSystemInfo error: $e');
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
        SafeLog.debug('[SystemBloc] SID 过期，触发重登录');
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
        SafeLog.debug('[SystemBloc] 无法访问 Utilization API ($e)，停止轮询');
      } else {
        SafeLog.debug('[SystemBloc] getSystemUtilization error: $e');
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
        SafeLog.debug('[SystemBloc] SID 过期，触发重登录');
        return;
      }
      if (_isPermissionDenied(e)) {
        _hasStoragePermission = false;
        // Storage API 无权限 → FileStation 卷状态兜底（非管理员可用）
        try {
          final volumes = await _repository.getVolumeStatusViaFileStation(
            server: _server,
            sid: _sid,
          );
          if (volumes.isNotEmpty) {
            if (state is SystemLoaded) {
              emit((state as SystemLoaded).copyWith(
                storage: volumes,
                storageNoPermission: true,
              ));
            } else {
              emit(SystemLoaded(storage: volumes, storageNoPermission: true));
            }
            SafeLog.debug('[SystemBloc] Storage API 无权限，已回退 FileStation 卷状态');
            return;
          }
        } catch (fe) {
          SafeLog.debug('[SystemBloc] FileStation 卷状态兜底失败: $fe');
        }
        // 兜底也不可用 → 标记无权限（首页隐藏该卡片）
        if (state is SystemLoaded) {
          emit((state as SystemLoaded).copyWith(storageNoPermission: true));
        } else {
          emit(SystemLoaded(storageNoPermission: true));
        }
        SafeLog.debug('[SystemBloc] 无法访问 Storage API ($e)');
      } else {
        SafeLog.debug('[SystemBloc] getStorageUsage error: $e');
      }
    }
  }

  Future<void> _onRefresh(
    SystemRefresh event,
    Emitter<SystemState> emit,
  ) async {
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
        return;
      }
      if (_isPermissionDenied(e)) {
        noPermission = true;
      }
    }

    // 加载性能数据（可能需要管理员权限）
    if (_hasUtilPermission && !noPermission) {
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
          return;
        }
        if (_isPermissionDenied(e)) {
          noPermission = true;
          _hasUtilPermission = false;
        }
      }
    }

    // 加载存储空间（卷容量）
    if (_hasStoragePermission) {
      try {
        storage = await _repository.getStorageUsage(
          server: _server,
          sid: _sid,
        );
      } catch (e) {
        if (_isSessionExpired(e)) {
          _refreshTimer?.cancel();
          emit(SystemSessionExpired());
          return;
        }
        if (_isPermissionDenied(e)) {
          storageNoPermission = true;
          _hasStoragePermission = false;
          // Storage API 无权限 → FileStation 卷状态兜底（非管理员可用）
          try {
            final volumes = await _repository.getVolumeStatusViaFileStation(
              server: _server,
              sid: _sid,
            );
            if (volumes.isNotEmpty) {
              storage = volumes;
              SafeLog.debug('[SystemBloc] Storage API 无权限，已回退 FileStation 卷状态');
            }
          } catch (fe) {
            SafeLog.debug('[SystemBloc] FileStation 卷状态兜底失败: $fe');
          }
        }
      }
    } else {
      // 此前已确认 Storage API 无权限：沿用上次兜底数据，
      // 避免周期刷新 emit storage:null 把卡片数据清空
      final previous = state is SystemLoaded ? state as SystemLoaded : null;
      if (previous?.storage != null && previous!.storage!.isNotEmpty) {
        storage = previous.storage;
        storageNoPermission = true;
      }
    }

    emit(SystemLoaded(
      info: info,
      utilization: utilization,
      storage: storage,
      storageNoPermission: storageNoPermission,
      noPermission: noPermission,
    ));

    // 首次加载完成后启动定时刷新
    _startRefreshTimer();
  }

  @override
  Future<void> close() {
    _refreshTimer?.cancel();
    return super.close();
  }
}
