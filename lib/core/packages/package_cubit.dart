import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';
import '../api/management_operation_guard.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import '../utils/session_error_helper.dart';
import 'package_repository.dart';
import 'package_catalog.dart';

part 'package_install.dart';

class PackageState {
  final PackageList? list;
  final Map<String, PackageInstallTarget> _pending;
  final bool loading;
  final String? error, notice, operating;
  final CatalogSnapshot? catalog;
  final bool catalogLoading;
  final String? catalogError;
  final DateTime? catalogUpdatedAt, listUpdatedAt;
  const PackageState(
      {Map<String, PackageInstallTarget> pending = const {},
      this.list,
      this.catalog,
      this.catalogLoading = false,
      this.catalogError,
      this.catalogUpdatedAt,
      this.listUpdatedAt,
      this.loading = false,
      this.error,
      this.notice,
      this.operating})
      : _pending = pending;

  int get updateCount => error == null && list?.complete == true
      ? list?.items.where((item) => item.dsmUpgrade).length ?? 0
      : 0;

  CatalogEntry? entryFor(NasPackage item) {
    final entry = catalog?.find(item.id);
    return item.sourceId.isEmpty || item.sourceId == entry?.sourceId
        ? entry
        : null;
  }

  String versionFor(NasPackage item) {
    if (error != null) return '';
    if (comparePackageVersion(item.offeredVersion, item.version) == true) {
      return item.offeredVersion;
    }
    final candidate = entryFor(item)?.version ?? '';
    return comparePackageVersion(candidate, item.version) == true
        ? candidate
        : '';
  }

  UpdateEvidence evidence(NasPackage item) {
    if (error != null) return UpdateEvidence.unknown;
    return assessUpdate(
        dsmUpgrade: item.dsmUpgrade,
        newer: versionFor(item).isNotEmpty
            ? true
            : comparePackageVersion(
                entryFor(item)?.version ?? item.offeredVersion, item.version));
  }

  PackageList? _project(PackageList? installed, CatalogSnapshot? snapshot) {
    if (installed == null) return null;
    final evidence = PackageState(catalog: snapshot);
    return PackageList(
        installed.items
            .map((item) => item.withUpdateVersion(evidence.versionFor(item))),
        installed.control,
        complete: installed.complete);
  }

  PackageState _installed(
          {Map<String, PackageInstallTarget>? pending,
          PackageList? list,
          bool loading = false,
          String? notice,
          String? error,
          String? operating}) =>
      PackageState(
          pending: pending ??
              (list == null || identical(list, this.list) || _pending.isEmpty
                  ? _pending
                  : Map.unmodifiable({..._pending}
                    ..removeWhere((id, goal) => goal.matches(list)))),
          list: list == null || identical(list, this.list)
              ? this.list
              : _project(list, catalog),
          loading: loading,
          notice: notice,
          error: error,
          operating: operating,
          listUpdatedAt: list == null || identical(list, this.list)
              ? listUpdatedAt
              : DateTime.now(),
          catalog: catalog,
          catalogError: catalogError,
          catalogLoading: catalogLoading,
          catalogUpdatedAt: catalogUpdatedAt);

  PackageState _directory(
          {CatalogSnapshot? snapshot,
          bool fetching = false,
          String? failure}) =>
      PackageState(
          pending: _pending,
          list: fetching ? list : _project(list, snapshot),
          loading: loading,
          notice: notice,
          error: error,
          operating: operating,
          listUpdatedAt: listUpdatedAt,
          catalog: fetching ? catalog : snapshot,
          catalogLoading: fetching,
          catalogError: failure,
          catalogUpdatedAt:
              snapshot == null ? catalogUpdatedAt : DateTime.now());

  bool get busy => loading || operating != null;
  bool canChange(NasPackage item) =>
      !busy &&
      error == null &&
      !_pending.containsKey(item.id) &&
      list?.control == true &&
      item.action != null &&
      identical(list?.find(item.id), item);
}

typedef CommunityState = ({
  bool loading,
  String? error,
  List<CatalogEntry> entries
});

class CommunityBrowser extends Cubit<CommunityState> {
  CommunityBrowser._(this.repository, this._expired, this._detach)
      : super((loading: false, error: null, entries: const []));
  final PackageRepository repository;
  final void Function() _expired;
  final void Function(CommunityBrowser) _detach;
  bool _closing = false;

  Future<void> load() async {
    if (isClosed || _closing || state.loading) return;
    emit((loading: true, error: null, entries: const []));
    try {
      final snapshot = await repository.readCommunity();
      if (isClosed || _closing) return;
      emit((
        loading: false,
        error: snapshot == null ? '当前 DSM 未提供兼容的套件目录' : null,
        entries: List<CatalogEntry>.unmodifiable(snapshot?.entries
                .where((e) => e.source == CatalogSource.community) ??
            const <CatalogEntry>[])
      ));
    } catch (e) {
      if (isClosed || _closing) return;
      emit((
        loading: false,
        error: SynologyErrorHelper.message(e),
        entries: const []
      ));
      if (SynologyErrorHelper.isSessionExpired(e)) _expired();
    }
  }

  @override
  Future<void> close() {
    if (!_closing) {
      _closing = true;
      _detach(this);
      repository.close();
    }
    return super.close();
  }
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
      this.onChanged,
      ManagementOperationGuard? guard,
      Set<PackageInstallAction>? enabledInstalls,
      this.installBudget = const Duration(seconds: 45),
      SharedPreferences? prefs,
      String? server,
      String? user})
      : _guard = guard ?? ManagementOperationGuard(),
        enabledInstalls =
            Set.unmodifiable(enabledInstalls ?? _verifiedPackageInstalls),
        _prefs = prefs,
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
    emit(state._installed(
        list: state.list,
        loading: state.loading,
        notice: state.notice,
        error: state.error,
        operating: state.operating));
  }

  Future<void> loadCatalog() async {
    if (isClosed || state.catalogLoading) return;
    await _readCatalog();
  }

  // A catalog failure is local unless the whole DSM session expired.
  Future<bool> _readCatalog() async {
    emit(state._directory(fetching: true));
    try {
      final catalog = await _repository.readCatalog();
      if (isClosed) return false;
      emit(state._directory(
          snapshot: catalog,
          failure: catalog == null ? '当前 DSM 未提供兼容的套件目录' : null));
    } catch (e) {
      if (isClosed) return false;
      final message = SynologyErrorHelper.message(e);
      emit(state._directory(failure: message));
      if (SynologyErrorHelper.isSessionExpired(e)) {
        _failed(e);
        return false;
      }
    }
    return !isClosed;
  }

  Future<void> checkUpdates() async {
    if (isClosed || state.busy || state.catalogLoading || state.list == null) {
      return;
    }
    emit(state._installed(loading: true, error: state.error));
    if (!await _readCatalog() || isClosed) return;
    try {
      final refreshed = await _repository.list(discover: true);
      if (!isClosed) {
        emit(state._installed(
            list: refreshed,
            notice: state.catalogError ?? '已核对套件目录，更新请以 DSM 为准'));
      }
    } catch (e) {
      _failed(e);
    }
  }

  final ManagementOperationGuard _guard;
  final PackageRepository _repository;
  Uint8List? cachedIcon(String path) => _repository.cachedIcon(path);
  Future<Uint8List?>? loadIcon(String path) => _repository.loadIcon(path);
  Uint8List? cachedInstalledThumb(NasPackage item) =>
      _repository.cachedInstalledThumb(item);
  Future<Uint8List?>? loadInstalledThumb(NasPackage item) =>
      _repository.loadInstalledThumb(item);
  Uint8List? cachedCatalogThumb(CatalogEntry entry) =>
      _repository.cachedCatalogThumb(entry);
  Future<Uint8List?>? loadCatalogThumb(CatalogEntry entry) =>
      _repository.loadCatalogThumb(entry);
  final void Function() _expired;
  final void Function(String packageId)? onChanged;
  final Duration interval, installBudget;
  final Set<PackageInstallAction> enabledInstalls;
  void _emitState(PackageState next) => emit(next);

  Future<void> load() async {
    if (isClosed || state.busy) return;
    emit(state._installed(loading: true, error: state.error));
    try {
      final list = await _repository.list(discover: true);
      if (!isClosed) emit(state._installed(list: list));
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
    emit(state._installed(list: state.list, error: message));
    if (expired) _expired();
  }

  Future<void> change(NasPackage selected, {bool restart = false}) async {
    if (isClosed ||
        !state.canChange(selected) ||
        restart && selected.action != 'stop') {
      return;
    }
    final managesDocker =
        const {'ContainerManager', 'Docker'}.contains(selected.id);
    if (managesDocker && !_guard.acquire()) {
      emit(state._installed(list: state.list, notice: '容器操作进行中，请稍后再试'));
      return;
    }
    final action = restart ? 'restart' : selected.action!;
    emit(state._installed(list: state.list, operating: selected.id));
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
            current.sourceId != selected.sourceId ||
            current.version != selected.version ||
            current.name != selected.name) {
          emit(state._installed(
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
          emit(state._installed(list: after, operating: selected.id));
          if (item != null &&
              item.sourceId == selected.sourceId &&
              item.name == selected.name &&
              item.version == selected.version &&
              item.status == goal) {
            confirmed = true;
            stopped = method == 'stop';
            break;
          }
        }
        if (!confirmed) {
          emit(state._installed(
              list: state.list, error: '操作结果尚未确认，请刷新查看，勿重复操作'));
          return;
        }
      }
      emit(state._installed(
          list: state.list,
          notice: restart
              ? '套件已重启'
              : stopped
                  ? '套件已停止'
                  : '套件已启动'));
    } catch (e) {
      _failed(e, submitted: submitted);
    } finally {
      if (managesDocker) _guard.release();
      if (!isClosed) {
        // Restart may have stopped the service before the start preflight failed.
        if (submitted || stopped) onChanged?.call(selected.id);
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

  final _browsers = <CommunityBrowser>{};
  CommunityBrowser communityBrowser() {
    if (isClosed) throw StateError('Session closed');
    final browser = CommunityBrowser._(
        _repository.communityRepository(), _expired, _browsers.remove);
    _browsers.add(browser);
    return browser;
  }

  @override
  Future<void> close() {
    for (final browser in _browsers.toList()) {
      unawaited(browser.close());
    }
    _repository.close();
    return super.close();
  }
}
