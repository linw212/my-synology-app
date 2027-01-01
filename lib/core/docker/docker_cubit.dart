import 'dart:async';
import '../api/management_operation_guard.dart';
import 'dart:convert';
import 'package:flutter/foundation.dart' show setEquals;
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../utils/session_error_helper.dart';
import 'docker_models.dart';
import 'docker_repository.dart';

export 'docker_models.dart';
part 'docker_control.dart';

enum _Lane { discovery, containers, projects, resources }

String? _key(String? server, String? user) => server == null || user == null
    ? null
    : 'docker.interval.${jsonEncode([server, user])}';
const _intervals = {0, 5, 15, 30};
int _initial(SharedPreferences? prefs, String? key) {
  final v = key == null ? null : prefs?.get(key);
  return v is int && _intervals.contains(v) ? v : 5;
}

DockerStatus _failure(Object error) {
  if (SynologyErrorHelper.isPermissionDenied(error)) return DockerStatus.denied;
  if (const {102, 103, 104}
      .contains(SynologyErrorHelper.parseErrorCode(error))) {
    return DockerStatus.unsupported;
  }
  return DockerStatus.failed;
}

class DockerCubit extends Cubit<DockerState> {
  DockerCubit(this._repo, this._expired,
      {SharedPreferences? prefs,
      String? server,
      String? user,
      this.controlBudget = const Duration(seconds: 15),
      this.verifyDelay = const Duration(seconds: 1),
      ManagementOperationGuard? guard,
      Set<DockerAction>? enabled,
      Set<DockerProjectAction>? enabledProjectActions})
      : guard = guard ?? ManagementOperationGuard(),
        enabled = Set.unmodifiable(enabled ?? _verifiedActions),
        enabledProjectActions =
            Set.unmodifiable(enabledProjectActions ?? _verifiedProjectActions),
        _prefs = prefs,
        _prefKey = _key(server, user),
        super(DockerState(interval: _initial(prefs, _key(server, user))));
  final DockerRepository _repo;
  DockerRepository get repository => _repo;
  void reportSessionError(Object e) {
    if (!isClosed) _expiredSession(e);
  }

  final ManagementOperationGuard guard;
  final Duration verifyDelay, controlBudget;
  final Set<DockerAction> enabled;
  final Set<DockerProjectAction> enabledProjectActions;
  bool _controlling = false, _denied = false, _projectDenied = false;
  final _pending = <String, _Pending>{};
  final _pendingProjects = <String, _PendingProject>{};
  final void Function() _expired;
  final SharedPreferences? _prefs;
  final String? _prefKey;
  final _timers = <_Lane, Timer>{};
  final _failures = <_Lane, int>{};
  int _generation = 0, _sample = 0;
  bool _visible = false, _readingContainers = false;
  void _notifyControl() => emit(state.copyWith());
  bool _active(int id) => !isClosed && id == _generation;
  void _stop() {
    _generation++;
    _readingContainers = false;
    for (final timer in _timers.values) {
      timer.cancel();
    }
    _timers.clear();
    _failures.clear();
    _repo.cancel();
  }

  void invalidate() {
    if (isClosed) return;
    _stop();
    emit(DockerState(interval: state.interval));
    if (_visible) unawaited(refresh());
  }

  void setVisible(bool value) {
    if (isClosed || _visible == value) return;
    _visible = value;
    if (value) {
      unawaited(refresh());
    } else {
      _stop();
    }
  }

  Future<void> setInterval(int seconds) async {
    if (isClosed ||
        !_intervals.contains(seconds) ||
        seconds == state.interval) {
      return;
    }
    emit(state.copyWith(interval: seconds));
    for (final timer in _timers.values) {
      timer.cancel();
    }
    _timers.clear();
    if (_visible && seconds > 0) unawaited(refresh());
    final key = _prefKey;
    if (key != null) await _prefs?.setInt(key, seconds);
  }

  bool _expiredSession(Object e) {
    if (!SynologyErrorHelper.isSessionExpired(e)) return false;
    _stop();
    // A transient auth failure may leave the current shell in place.
    emit(DockerState(
        interval: state.interval,
        containersStatus: DockerStatus.expired,
        projectsStatus: DockerStatus.expired,
        resourcesStatus: DockerStatus.expired));
    _expired();
    return true;
  }

  void _schedule(
      _Lane lane, int id, DockerStatus status, Future<void> Function() next) {
    _timers.remove(lane)?.cancel();
    if (!_active(id) ||
        !_visible ||
        state.interval == 0 ||
        status == DockerStatus.denied ||
        status == DockerStatus.unsupported) {
      return;
    }
    int seconds = lane == _Lane.resources ? state.interval : 30;
    if (status == DockerStatus.failed || status == DockerStatus.stale) {
      final n = _failures[lane] ?? 0;
      seconds = const [10, 20, 60][n.clamp(0, 2)];
      _failures[lane] = n + 1;
    } else {
      _failures.remove(lane);
    }
    _timers[lane] = Timer(Duration(seconds: seconds), () {
      if (_active(id)) unawaited(next());
    });
  }

  @override
  Future<void> close() {
    if (!isClosed) {
      _visible = false;
      _stop();
      _repo.close();
      emit(DockerState(interval: state.interval));
    }
    return super.close();
  }

  Future<void> refresh() async {
    if (isClosed || _controlling) return;
    _stop();
    final id = _generation;
    emit(state.copyWith(
        containersStatus: DockerStatus.loading,
        projectsStatus: DockerStatus.loading,
        resourcesStatus: DockerStatus.idle,
        resources: const {},
        cpuHistory: const [],
        memoryHistory: const []));
    await _discover(id);
  }

  Future<void> _discover(int id) async {
    late final DockerDiscovery result;
    try {
      result = await _repo.discover();
    } catch (e) {
      if (!_active(id) || _expiredSession(e)) return;
      final status = _failure(e);
      if (status == DockerStatus.failed && state.lastUpdated != null) {
        emit(state.copyWith(
            containersStatus: DockerStatus.stale,
            projectsStatus:
                state.projects.isEmpty ? status : DockerStatus.stale));
      } else {
        emit(DockerState(
            interval: state.interval,
            containersStatus: status,
            projectsStatus: status,
            resourcesStatus: status));
      }
      _schedule(_Lane.discovery, id, status, () => _discover(id));
      return;
    }
    if (!_active(id)) return;
    final blocked = result.service == DockerService.missing ||
        result.service == DockerService.stopped;
    final initial = blocked ? DockerStatus.unsupported : DockerStatus.loading;
    final retain = !blocked && result.packageId == state.packageId;
    emit(DockerState(
        interval: state.interval,
        containers: retain ? state.containers : const [],
        projects: retain ? state.projects : const [],
        lastUpdated: retain ? state.lastUpdated : null,
        service: result.service,
        volume: result.volume,
        packageId: result.packageId,
        containersStatus: initial,
        projectsStatus: initial));
    if (!blocked) await Future.wait([_containers(id), _projects(id)]);
  }

  Future<void> _projects(int id) async {
    try {
      final data = await _repo.projects();
      if (!_active(id)) return;
      _reconcileProjects(data);
      emit(state.copyWith(projects: data, projectsStatus: DockerStatus.ready));
    } catch (e) {
      if (!_active(id) || _expiredSession(e)) return;
      final status = _failure(e);
      final keep = status == DockerStatus.failed &&
          (state.projects.isNotEmpty ||
              state.projectsStatus == DockerStatus.ready ||
              state.projectsStatus == DockerStatus.stale);
      emit(state.copyWith(
          projects: keep ? state.projects : const [],
          projectsStatus: keep ? DockerStatus.stale : status));
    }
    _schedule(_Lane.projects, id, state.projectsStatus, () => _projects(id));
  }

  bool get _resourcesDisabled =>
      state.resourcesStatus == DockerStatus.denied ||
      state.resourcesStatus == DockerStatus.unsupported;

  Future<void> _containers(int id) async {
    _readingContainers = true;
    late final DockerList list;
    try {
      list = await _repo.containers();
      if (!_active(id)) return;
    } catch (e) {
      if (!_active(id) || _expiredSession(e)) return;
      final status = _failure(e);
      _readingContainers = false;
      final keep = status == DockerStatus.failed && state.lastUpdated != null;
      _discardSamples();
      emit(state.copyWith(
          containers: keep ? state.containers : const [],
          complete: false,
          clearTime: !keep,
          containersStatus: keep ? DockerStatus.stale : status,
          resourcesStatus:
              _resourcesDisabled ? state.resourcesStatus : DockerStatus.idle,
          resources: const {},
          cpuHistory: const [],
          memoryHistory: const []));
      _schedule(_Lane.containers, id, status, () => _containers(id));
      return;
    }
    _readingContainers = false;
    _schedule(_Lane.containers, id, DockerStatus.ready, () => _containers(id));
    _reconcile(list);
    final running = _running(list.items);
    final previous = {
      for (final item in _running(state.containers)) item.id: item.name
    };
    final same = running.length == previous.length &&
        running.every((item) => previous[item.id] == item.name);
    final disabled = _resourcesDisabled;
    // A background list renewal must not shorten a pending retry delay.
    final waiting = same &&
        state.resourcesStatus == DockerStatus.failed &&
        (_timers[_Lane.resources]?.isActive ?? false);
    if (!waiting) _discardSamples();
    final read = running.isNotEmpty && !disabled && !waiting;
    emit(state.copyWith(
        containers: list.items,
        complete: list.complete,
        containersStatus: DockerStatus.ready,
        lastUpdated: DateTime.now(),
        resources: const {},
        resourcesStatus: disabled || waiting
            ? state.resourcesStatus
            : read
                ? DockerStatus.loading
                : DockerStatus.idle,
        cpuHistory: same ? state.cpuHistory : const [],
        memoryHistory: same ? state.memoryHistory : const []));
    if (read) await _resources(id, _sample);
  }

  List<DockerContainer> _running(List<DockerContainer> items) =>
      items.where((item) => item.group == DockerGroup.running).toList();
  void _discardSamples() {
    _sample++;
    _timers.remove(_Lane.resources)?.cancel();
    _repo.cancelResources();
  }

  Future<void> _resources(int id, int sample) async {
    if (_readingContainers) return;
    try {
      final data = await _repo.resources();
      if (!_active(id) || sample != _sample) return;
      final running = _running(state.containers);
      final byName = <String, DockerResource?>{};
      for (final row in data) {
        byName[row.name] = byName.containsKey(row.name) ? null : row;
      }
      final seen = <String>{};
      for (final row in state.containers) {
        if (!seen.add(row.name)) byName[row.name] = null;
      }
      final matches = <String, DockerResource>{};
      for (final item in running) {
        final usage = byName[item.name];
        if (usage != null) matches[item.id] = usage;
      }
      final cpus = matches.values.map((r) => r.cpu).whereType<double>();
      final memory = matches.values.map((r) => r.memory).whereType<int>();
      List<double> append(List<double> history, double value) =>
          List.unmodifiable(
              [...history.skip(history.length >= 12 ? 1 : 0), value]);
      emit(state.copyWith(
          resources: Map.unmodifiable(matches),
          resourcesStatus: DockerStatus.ready,
          cpuHistory: cpus.length == running.length
              ? append(state.cpuHistory, cpus.reduce((a, b) => a > b ? a : b))
              : const [],
          memoryHistory: memory.length == running.length
              ? append(state.memoryHistory,
                  memory.reduce((a, b) => a + b).toDouble())
              : const []));
    } catch (e) {
      if (!_active(id) || sample != _sample || _expiredSession(e)) return;
      final status = _failure(e);
      emit(state.copyWith(
          resourcesStatus: status,
          resources: const {},
          cpuHistory: const [],
          memoryHistory: const []));
    }
    _schedule(_Lane.resources, id, state.resourcesStatus,
        () => _resources(id, sample));
  }
}
