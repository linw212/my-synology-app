import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import '../utils/session_error_helper.dart';
import 'package_repository.dart';

class PackageState {
  final PackageList? list;
  final bool loading;
  final String? error, notice, operating;
  const PackageState(
      {this.list,
      this.loading = false,
      this.error,
      this.notice,
      this.operating});

  bool get busy => loading || operating != null;
  bool canChange(NasPackage item) =>
      !busy &&
      error == null &&
      list?.control == true &&
      item.action != null &&
      identical(list?.find(item.id), item);
}

class PackageRecord {
  const PackageRecord(
      this.name, this.action, this.message, this.time, this.success);
  final String name, action, message;
  final DateTime time;
  final bool success;
  List<Object> toJson() =>
      [name, action, message, time.millisecondsSinceEpoch, success];
}

class PackageCubit extends Cubit<PackageState> {
  PackageCubit(this._repository, this._expired,
      {this.interval = const Duration(seconds: 1),
      SharedPreferences? prefs,
      String? server,
      String? user})
      : _prefs = prefs,
        _key = 'packages.v1.${jsonEncode([server, user])}',
        super(const PackageState()) {
    final raw = prefs?.getString(_key);
    if (raw == null) return;
    try {
      final map = jsonDecode(raw) as Map;
      _stars.addAll((map['stars'] as List).whereType<String>());
      for (final r in (map['history'] as List).take(40)) {
        if (r is List &&
            r.length == 5 &&
            r[0] is String &&
            r[1] is String &&
            r[2] is String &&
            r[3] is int &&
            r[4] is bool) {
          _history.add(PackageRecord(r[0], r[1], r[2],
              DateTime.fromMillisecondsSinceEpoch(r[3]), r[4]));
        }
      }
    } on FormatException {
      return;
    } on TypeError {
      return;
    } on RangeError {
      return;
    }
  }
  final SharedPreferences? _prefs;
  final String _key;
  final _stars = <String>{};
  final _history = <PackageRecord>[];
  List<PackageRecord> get history => List.unmodifiable(_history);
  bool starred(String id) => _stars.contains(id);
  void _save() {
    _prefs?.setString(
        _key, jsonEncode({'stars': _stars.toList(), 'history': _history}));
  }

  void toggleStar(String id) {
    if (isClosed || state.list?.find(id) == null) return;
    if (!_stars.remove(id)) _stars.add(id);
    _save();
    emit(PackageState(
        list: state.list,
        loading: state.loading,
        notice: state.notice,
        error: state.error,
        operating: state.operating));
  }

  Future<void> checkUpdates() async {
    if (isClosed || state.busy || state.list == null) return;
    final previous = state;
    emit(PackageState(list: previous.list, loading: true));
    try {
      final catalog = await _repository.catalog();
      if (isClosed) return;
      if (catalog == null) {
        emit(PackageState(
            list: previous.list,
            error: previous.error,
            notice: '当前 DSM 未提供兼容的套件目录'));
        return;
      }
      final refreshed =
          await _repository.list(discover: true, catalog: catalog);
      if (!isClosed) {
        emit(PackageState(list: refreshed, notice: '已核对套件目录，更新请以 DSM 为准'));
      }
    } catch (e) {
      _failed(e);
    }
  }

  final PackageRepository _repository;
  final void Function() _expired;
  final Duration interval;

  Future<void> load() async {
    if (isClosed || state.busy) return;
    emit(PackageState(list: state.list, loading: true));
    try {
      final list = await _repository.list(discover: true);
      if (!isClosed) emit(PackageState(list: list));
    } catch (e) {
      _failed(e);
    }
  }

  void _failed(Object error, {bool submitted = false}) {
    if (isClosed) return;
    final expired = SynologyErrorHelper.isSessionExpired(error);
    final message =
        submitted && !expired && !SynologyErrorHelper.isPermissionDenied(error)
            ? '操作结果尚未确认，请刷新查看，勿重复操作'
            : SynologyErrorHelper.message(error);
    emit(PackageState(list: state.list, error: message));
    if (expired) _expired();
  }

  Future<void> change(NasPackage selected, {bool restart = false}) async {
    if (isClosed ||
        !state.canChange(selected) ||
        restart && selected.action != 'stop') {
      return;
    }
    final action = restart ? 'restart' : selected.action!;
    emit(PackageState(list: state.list, operating: selected.name));
    bool submitted = false, stopped = false;
    try {
      for (final method in restart ? ['stop', 'start'] : [action]) {
        submitted = false;
        final before = await _repository.list(discover: true);
        if (isClosed) return;
        final current = before.find(selected.id);
        if (!before.control ||
            current == null ||
            current.action != method ||
            current.version != selected.version ||
            current.name != selected.name) {
          emit(PackageState(
              list: before,
              notice: stopped ? null : '套件状态已变化，请重新查看',
              error: stopped ? '套件已停止，启动条件已改变，请刷新确认' : null));
          return;
        }
        submitted = true;
        await _repository.control(current);
        final goal =
            method == 'start' ? PackageStatus.running : PackageStatus.stopped;
        bool confirmed = false;
        for (var i = 0; i < 4; i++) {
          if (i > 0) await Future<void>.delayed(interval);
          if (isClosed) return;
          final after = await _repository.list();
          if (isClosed) return;
          final item = after.find(selected.id);
          emit(PackageState(list: after, operating: selected.name));
          if (item != null &&
              item.name == selected.name &&
              item.version == selected.version &&
              item.status == goal) {
            confirmed = true;
            stopped = method == 'stop';
            break;
          }
        }
        if (!confirmed) {
          emit(PackageState(list: state.list, error: '操作结果尚未确认，请刷新查看，勿重复操作'));
          return;
        }
      }
      emit(PackageState(
          list: state.list,
          notice: restart
              ? '套件已重启'
              : stopped
                  ? '套件已停止'
                  : '套件已启动'));
    } catch (e) {
      _failed(e, submitted: submitted);
    } finally {
      if (!isClosed) {
        final message = state.error ?? state.notice;
        if (message != null) {
          _history.insert(
              0,
              PackageRecord(selected.name, action, message, DateTime.now(),
                  state.error == null && message != '套件状态已变化，请重新查看'));
          if (_history.length > 40) _history.removeLast();
          _save();
        }
      }
    }
  }

  @override
  Future<void> close() {
    _repository.close();
    return super.close();
  }
}
