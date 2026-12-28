import 'dart:convert';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../api/synology_api.dart';
import '../file/repositories/file_repository.dart';
import '../utils/session_error_helper.dart';
import 'config.dart';
import 'scan.dart';

List<CinemaItem> episodes(Iterable<CinemaItem> all, CinemaItem item) {
  if (item.episode == null) return [item];
  return all
      .where((e) =>
          e.library == item.library &&
          e.title == item.title &&
          e.episode != null)
      .toList()
    ..sort((a, b) {
      final s = (a.season ?? 1).compareTo(b.season ?? 1);
      return s == 0 ? a.episode!.compareTo(b.episode!) : s;
    });
}

class CinemaCubit extends Cubit<int> {
  CinemaCubit(
      this.api, this.server, this._sid, String user, this.prefs, this.expired,
      {CinemaConfig? config})
      : scanner = CinemaScanner(api, server, _sid, user),
        scope = jsonEncode([server, user]),
        super(0) {
    base = prefs.getString('cinema.base.$scope') ?? '/MySynology/Cinema';
    _config = config ?? CinemaConfig(api, server, _sid, base);
  }
  final SynologyApi api;
  final String server, _sid, scope;
  final SharedPreferences prefs;
  final void Function() expired;
  final CinemaScanner scanner;
  late CinemaConfig _config;
  late String base;
  List<CinemaSource> sources = [];
  final items = <CinemaItem>[];
  bool manager = false, busy = false, saving = false;
  int directories = 0, errors = 0, skipped = 0, _generation = 0;
  String? notice;
  void _notify() {
    if (!isClosed) emit(state + 1);
  }

  String _key(CinemaItem e, String kind) =>
      'cinema.$scope.$kind.${jsonEncode([e.library, e.source, e.path])}';
  bool marked(CinemaItem e, String kind) =>
      prefs.getBool(_key(e, kind)) ?? false;
  void mark(CinemaItem e, String kind) {
    if (isClosed) return;
    prefs.setBool(_key(e, kind), !marked(e, kind));
    _notify();
  }

  int _value(CinemaItem e, String kind) => prefs.getInt(_key(e, kind)) ?? 0;
  int position(CinemaItem e) => _value(e, 'position');
  int watched(CinemaItem e) => _value(e, 'time');
  double fraction(CinemaItem e) {
    final duration = _value(e, 'duration');
    return duration > 0 ? (position(e) / duration).clamp(0, 1) : 0;
  }

  void progress(CinemaItem e, int ms, int duration) {
    if (isClosed || duration <= 0 || ms < 0) return;
    prefs.setInt(_key(e, 'position'), ms.clamp(0, duration));
    prefs.setInt(_key(e, 'duration'), duration);
    prefs.setInt(_key(e, 'time'), DateTime.now().millisecondsSinceEpoch);
    _notify();
  }

  String url(CinemaItem e) =>
      api.getDownloadUrl(server: server, sid: _sid, path: e.path);
  void _check(Object e) {
    if (SynologyErrorHelper.isSessionExpired(e) && !isClosed) expired();
  }

  Future<List<String>> folders(String? parent) async {
    final repo = FileRepository(api);
    final results = <String>{};
    int offset = 0;
    while (!isClosed) {
      if (parent == null) {
        final page = await repo.listSharedFolders(
            server: server, sid: _sid, offset: offset, limit: 200);
        results.addAll(page.items.map((e) => e.path));
        offset += page.items.length;
        if (page.items.isEmpty || offset >= page.total) break;
      } else {
        final page = await repo.listFiles(
            server: server,
            sid: _sid,
            folderPath: parent,
            offset: offset,
            limit: 200);
        results.addAll(page.items.where((e) => e.isDir).map((e) => e.path));
        offset += page.items.length;
        if (page.items.isEmpty || offset >= page.total) break;
      }
    }
    return results.toList()..sort();
  }

  Future<bool> authorized(CinemaItem e) async {
    try {
      final list = await _config.load();
      if (isClosed ||
          !list.any((s) =>
              s.id == e.source &&
              s.library == e.library &&
              e.path.startsWith('${s.path}/'))) {
        return false;
      }
      final parent = e.path.substring(0, e.path.lastIndexOf('/'));
      var offset = 0;
      while (!isClosed) {
        final page = await FileRepository(api).listFiles(
            server: server,
            sid: _sid,
            folderPath: parent,
            offset: offset,
            limit: 200);
        if (page.items
            .any((f) => !f.isDir && f.aclRead != false && f.path == e.path)) {
          return !isClosed;
        }
        offset += page.items.length;
        if (page.items.isEmpty || offset >= page.total) break;
      }
    } catch (error) {
      _check(error);
    }
    return false;
  }

  void cancel({bool hide = false}) {
    _generation++;
    busy = false;
    if (hide) {
      items.clear();
      sources = [];
      manager = false;
      notice = null;
    } else {
      notice = '扫描已停止';
    }
    _notify();
  }

  Future<void> changeBase(String path) async {
    if (saving || isClosed) return;
    try {
      _config = CinemaConfig(api, server, _sid, path);
    } on FormatException {
      notice = '配置路径无效';
      _notify();
      return;
    }
    base = path;
    prefs.setString('cinema.base.$scope', path);
    await refresh();
  }

  Future<List<String>> publish(List<CinemaSource> changes,
      {bool remove = false}) async {
    if (!manager || saving || isClosed) {
      return changes.map((e) => e.path).toList();
    }
    if (busy) cancel();
    saving = true;
    _notify();
    final failed = <String>[];
    try {
      for (final source in changes) {
        if (isClosed) break;
        try {
          await _config.save(source, remove: remove);
        } catch (e) {
          _check(e);
          failed.add(source.path);
        }
      }
    } finally {
      saving = false;
      _notify();
    }
    return failed;
  }

  Future<void> refresh() async {
    if (isClosed || saving) return;
    final generation = ++_generation;
    bool cancelled() => isClosed || generation != _generation;
    final cacheKey = 'cinema.index.$scope';
    final previous = prefs.getStringList(cacheKey) ?? const <String>[];
    busy = true;
    manager = false;
    sources = [];
    items.clear();
    directories = errors = skipped = 0;
    notice = null;
    _notify();
    try {
      try {
        final allowed = await _config.canManage();
        if (cancelled()) return;
        manager = allowed;
      } catch (e) {
        if (cancelled()) return;
        _check(e);
      }
      final loaded = await _config.load();
      if (cancelled()) return;
      sources = List.of(loaded)..sort((a, b) => a.order.compareTo(b.order));
      _notify();
      final active = {for (final s in sources) '${s.library}/${s.id}'};
      for (final old in previous) {
        if (cancelled()) return;
        final parts = old.split('/');
        if (parts.length == 2 && !active.contains(old)) {
          await scanner.clear(parts.first, parts.last);
        }
      }
      if (cancelled()) return;
      await prefs.setStringList(cacheKey, active.toList());
      final seen = <String>{};
      for (final s in sources) {
        if (cancelled()) return;
        try {
          await for (final e in scanner.scan(s.path,
              library: s.library,
              source: s.id,
              type: s.type,
              recursive: s.recursive,
              ignoreSamples: s.ignoreSamples,
              localMetadata: s.localMetadata,
              matchSubtitles: s.matchSubtitles,
              configRoot: base,
              cancelled: cancelled, onDirectory: () {
            if (!cancelled() && ++directories % 10 == 0) _notify();
          }, onFailure: () {
            if (!cancelled()) errors++;
          }, onSkipped: () {
            if (!cancelled()) skipped++;
          })) {
            if (cancelled()) return;
            if (seen.add(e.path)) items.add(e);
            if (items.length % 20 == 1) _notify();
          }
        } catch (e) {
          if (cancelled()) return;
          if (SynologyErrorHelper.isSessionExpired(e)) rethrow;
          errors++;
        }
      }
    } catch (e) {
      if (cancelled()) return;
      _check(e);
      notice = '无法读取媒体库，请检查配置位置与权限';
    } finally {
      if (!cancelled()) {
        busy = false;
        _notify();
      }
    }
  }
}
