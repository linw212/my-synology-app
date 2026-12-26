import 'dart:async';
import '../models/metrics_history.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import '../models/system_info.dart';
import '../../utils/session_error_helper.dart';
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

enum SystemPart { info, utilization, storage, network }

class SystemLoaded extends SystemState {
  final SystemInfo? info;
  final SystemUtilization? utilization;
  final List<HardDiskInfo> disks;
  final List<StorageVolume>? storage; // 存储卷列表
  final List<Map<String, dynamic>>? networkInterfaces; // 网络接口
  final bool storageNoPermission; // 存储 API 是否无权限
  final bool noPermission; // 当前用户无权访问性能数据

  int get highestDiskTemperature => disks.fold<int>(
      0, (max, disk) => disk.temperature > max ? disk.temperature : max);
  final Set<SystemPart> pending;
  final Map<SystemPart, String> errors;

  SystemLoaded({
    this.pending = const {},
    this.errors = const {},
    this.info,
    this.utilization,
    this.storage,
    this.disks = const [],
    this.networkInterfaces,
    this.storageNoPermission = false,
    this.noPermission = false,
  });
}

class SystemSessionExpired extends SystemState {}

class SystemBloc extends Bloc<SystemEvent, SystemState> {
  final SystemRepository _repository;
  final String _server;
  final String _sid;
  final MetricsHistory history;
  Timer? _timer;
  int _generation = 0;
  int _ticks = 0;

  SystemBloc(
      {MetricsHistory? history,
      required SystemRepository repository,
      required String server,
      required String sid})
      : history = history ?? MetricsHistory(null, ''),
        _repository = repository,
        _server = server,
        _sid = sid,
        super(SystemInitial()) {
    on<SystemRefresh>(_refresh);
    on<SystemLoadInfo>((_, emit) => _poll(SystemPart.info, emit));
    on<SystemLoadUtilization>((_, emit) => _poll(SystemPart.utilization, emit));
    on<SystemLoadStorage>((_, emit) => _poll(SystemPart.storage, emit));
    add(SystemRefresh());
  }

  final _pending = <SystemPart>{};
  final _errors = <SystemPart, String>{};
  SystemInfo? _info;
  SystemUtilization? _usage;
  List<HardDiskInfo> _disks = const [];
  List<StorageVolume>? _storage;
  List<Map<String, dynamic>>? _interfaces;
  bool _limitedStorage = false;
  bool _denied = false;

  SystemLoaded _snapshot() => SystemLoaded(
        pending: Set.unmodifiable(_pending),
        errors: Map.unmodifiable(_errors),
        info: _info,
        utilization: _usage,
        disks: _disks,
        storage: _storage,
        networkInterfaces: _interfaces,
        storageNoPermission: _limitedStorage,
        noPermission: _denied,
      );

  Future<void> _refresh(SystemRefresh event, Emitter<SystemState> emit) async {
    if (state is SystemSessionExpired ||
        _pending.length == SystemPart.values.length) {
      return;
    }
    _timer?.cancel();
    final generation = ++_generation;
    _pending.addAll(SystemPart.values);
    _errors.clear();
    emit(_snapshot());
    await Future.wait(SystemPart.values.map((part) => _read(part, emit)));
    if (isClosed || emit.isDone || generation != _generation) return;
    _ticks = 0;
    _timer = Timer.periodic(const Duration(seconds: 5), (_) {
      ++_ticks;
      if (_usage != null) add(SystemLoadUtilization());
      if (_ticks.isEven && _info != null) add(SystemLoadInfo());
      if (_ticks % 12 == 0 && _storage != null) add(SystemLoadStorage());
    });
  }

  final _polling = <SystemPart>{};
  Future<void> _poll(SystemPart part, Emitter<SystemState> emit) async {
    if (state is SystemSessionExpired ||
        _pending.isNotEmpty ||
        !_polling.add(part)) {
      return;
    }
    try {
      await _read(part, emit);
    } finally {
      _polling.remove(part);
    }
  }

  static bool _permission(Object e) =>
      const {105, 1006}.contains(SynologyErrorHelper.parseErrorCode(e));

  Future<void> _read(SystemPart part, Emitter<SystemState> emit) async {
    final generation = _generation;
    bool stale() => emit.isDone || isClosed || generation != _generation;
    try {
      switch (part) {
        case SystemPart.info:
          final info =
              await _repository.getSystemInfo(server: _server, sid: _sid);
          if (stale()) return;
          _info = info;
        case SystemPart.utilization:
          final usage = await _repository.getSystemUtilization(
              server: _server, sid: _sid, ramSizeMB: _info?.ramSize ?? 0);
          if (stale()) return;
          _usage = usage;
          _denied = false;
          history.record(DateTime.now(), usage, _info?.temperature);
        case SystemPart.storage:
          try {
            final volumes =
                await _repository.getStorageUsage(server: _server, sid: _sid);
            if (stale()) return;
            _storage = volumes;
            _disks = _repository.disks;
            _limitedStorage = false;
          } catch (e) {
            if (stale()) return;
            if (!_permission(e)) rethrow;
            final volumes = await _repository.getVolumeStatusViaFileStation(
                server: _server, sid: _sid);
            if (stale()) return;
            if (volumes.isEmpty) rethrow;
            _storage = volumes;
            _disks = const [];
            _limitedStorage = true;
          }
        case SystemPart.network:
          final interfaces = await _repository.networkInterfaces(_server, _sid);
          if (stale()) return;
          _interfaces = interfaces;
      }
      _errors.remove(part);
    } catch (e) {
      if (stale()) return;
      if (SynologyErrorHelper.isSessionExpired(e)) {
        ++_generation;
        _timer?.cancel();
        emit(SystemSessionExpired());
        return;
      }
      _errors[part] = SynologyErrorHelper.message(e);
      switch (part) {
        case SystemPart.info:
          _info = null;
        case SystemPart.utilization:
          _usage = null;
          _denied = _permission(e);
        case SystemPart.storage:
          _disks = const [];
          _storage = null;
          _limitedStorage = _permission(e);
        case SystemPart.network:
          _interfaces = null;
      }
    }
    _pending.remove(part);
    emit(_snapshot());
  }

  @override
  Future<void> close() {
    ++_generation;
    _timer?.cancel();
    return super.close();
  }
}
