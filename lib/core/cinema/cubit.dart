import 'dart:convert';
import 'dart:typed_data';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../api/synology_api.dart';
import '../crypto/crypto_service.dart';
import '../file/repositories/file_repository.dart';
import '../utils/session_error_helper.dart';
import 'config.dart';
import 'catalog.dart';
import 'artwork.dart';
import 'online_metadata.dart';
import 'video_station.dart';
import 'scan.dart';
part 'local_profile.dart';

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

typedef VideoResume = ({
  VideoLibrary lib,
  VideoRow row,
  CinemaItem media,
  int root
});

class CinemaCubit extends Cubit<int> {
  CinemaCubit(
      this.api, this.server, this._sid, String user, this.prefs, this.expired,
      {CinemaConfig? config,
      VideoStation? station,
      OnlineMetadataClient? onlineMetadata})
      : station = station ?? api.videoStation(server, _sid),
        onlineMetadata = onlineMetadata ?? OnlineMetadataClient(),
        scanner = CinemaScanner(api, server, _sid, user),
        scope = jsonEncode([server, user]),
        super(0) {
    base = prefs.getString('cinema.base.$scope') ?? '/MySynology/Cinema';
    _config = config ?? CinemaConfig(api, server, _sid, base);
  }
  final VideoStation station;
  final OnlineMetadataClient onlineMetadata;
  final artwork = StationArtwork();
  final _profiles = <String, _ProfileData>{};
  List<VideoLibrary> videoLibraries = const [];
  VideoAccess videoAccess = VideoAccess.idle;
  bool videoTranscodeSupported = false;
  bool videoRendererAllowed = false;
  bool videoCastSupported = false;
  List<VideoRow> videoCollections = const [];
  int _videoGeneration = 0;

  bool get syncRemoteProgress =>
      prefs.getBool('cinema.syncRemote.$scope') ?? false;
  void setSyncRemoteProgress(bool value) {
    prefs.setBool('cinema.syncRemote.$scope', value);
    _notify();
  }

  Future<String?> loadTmdbKey() async {
    try {
      final value =
          await CryptoService.storage.read(key: 'cinema_tmdb_key_$scope');
      return (value != null && value.trim().isNotEmpty) ? value.trim() : null;
    } catch (_) {
      return null;
    }
  }

  Future<void> saveTmdbKey(String? key) async {
    final storageKey = 'cinema_tmdb_key_$scope';
    final trimmed = key?.trim() ?? '';
    try {
      if (trimmed.isEmpty) {
        await CryptoService.storage.delete(key: storageKey);
      } else {
        await CryptoService.storage.write(key: storageKey, value: trimmed);
      }
    } catch (_) {
      throw StateError('Secure storage unavailable');
    }
  }

  Future<void> discoverVideo() async {
    if (isClosed) return;
    _recent.clear();
    artwork.clear();
    final ticket = ++_videoGeneration;
    bool stale() => isClosed || ticket != _videoGeneration;
    videoAccess = VideoAccess.loading;
    videoLibraries = const [];
    videoTranscodeSupported = false;
    videoRendererAllowed = false;
    videoCastSupported = false;
    videoCollections = const [];
    _notify();
    try {
      final supported = await station.supports('Library');
      if (stale()) return;
      if (!supported) {
        videoAccess = VideoAccess.unavailable;
      } else {
        final rows = await station.libraries();
        if (stale()) return;
        videoLibraries = VideoLibrary.visible(rows);
        videoAccess = VideoAccess.ready;
        _notify();
        await _discoverVideoExtras(ticket);
        if (stale()) return;
        await restoreVideo();
      }
    } catch (e) {
      if (stale()) return;
      _check(e);
      videoAccess = SynologyErrorHelper.isPermissionDenied(e)
          ? VideoAccess.denied
          : VideoAccess.failed;
    }
    _notify();
  }

  Future<void> _discoverVideoExtras(int ticket) async {
    bool stale() => isClosed || ticket != _videoGeneration;
    try {
      final info = await station.info();
      if (stale()) return;
      videoTranscodeSupported = info['support_transcode'] == true;
      final privilege = info['privilege'];
      videoRendererAllowed = privilege is Map && privilege['renderer'] == true;
    } catch (_) {}
    if (stale()) return;
    try {
      videoCastSupported = await station.supports('ControllerDevice');
    } catch (_) {}
    if (stale()) return;
    try {
      if (await station.supports('Collection')) {
        final rows = await station.collections();
        if (!stale()) videoCollections = rows;
      }
    } catch (_) {}
    if (!stale()) _notify();
  }

  Future<List<VideoRow>> castDevices() async {
    if (isClosed || !videoRendererAllowed || !videoCastSupported) {
      throw const VideoStationError('ControllerDevice unavailable');
    }
    try {
      final rows = await station.castDevices();
      if (isClosed) throw const VideoStationError('expired');
      return rows;
    } catch (e) {
      _check(e);
      rethrow;
    }
  }

  final _recent = <String, VideoResume>{};
  int _restoreTicket = 0;
  List<VideoResume> get videoResume {
    final sorted = _recent.values.toList()
      ..sort((a, b) => watched(b.media).compareTo(watched(a.media)));
    final seen = <(VideoLibrary, int)>{};
    return sorted
        .where((v) =>
            seen.add((v.lib, v.root)) &&
            fraction(v.media) > 0 &&
            fraction(v.media) < .99)
        .toList();
  }

  // Recover existing versioned keys without persisting titles or NAS paths.
  Future<void> restoreVideo() async {
    final ticket = ++_restoreTicket;
    final generation = _videoGeneration;
    bool stale() =>
        isClosed || ticket != _restoreTicket || generation != _videoGeneration;
    final prefix = 'cinema.$scope.time.["vs:';
    bool resumable(String key) {
      if (!key.startsWith(prefix) || prefs.get(key) is! int) return false;
      final suffix = key.substring('cinema.$scope.time.'.length);
      final position = prefs.get('cinema.$scope.position.$suffix');
      final duration = prefs.get('cinema.$scope.duration.$suffix');
      return position is int &&
          duration is int &&
          position > 0 &&
          duration > 0 &&
          position / duration < .99;
    }

    final keys = prefs.getKeys().where(resumable).toList()
      ..sort((a, b) => prefs.getInt(b)!.compareTo(prefs.getInt(a)!));
    final restored = <String, VideoResume>{};
    for (final key in keys.take(12)) {
      if (stale()) return;
      try {
        final parts =
            jsonDecode(key.substring('cinema.$scope.time.'.length)) as List;
        final lib = videoLibraries
            .where((l) => parts[0] == 'vs:${l.kind.type}:${l.id}')
            .firstOrNull;
        if (lib == null || lib.kind == VideoKind.recording) continue;
        final kind = lib.kind == VideoKind.show ? VideoKind.episode : lib.kind;
        final id = int.tryParse(parts[1].toString().split(':').last);
        if (id == null || parts[1] != '${kind.type}:$id') continue;
        final row = await videoRequest(lib, (vs) => vs.detail(kind, id));
        if (stale()) return;
        if (row['id'].toString() != '$id' ||
            row['library_id'].toString() != '${lib.id}') {
          continue;
        }
        final root = kind == VideoKind.episode
            ? int.tryParse('${row['tvshow_id']}')
            : id;
        if (root == null) continue;
        for (final file in VideoStation.files(row)) {
          final media = videoItem(lib, kind, row, file);
          if (_key(media, 'time') == key) {
            restored[key] = (lib: lib, row: row, media: media, root: root);
          }
        }
      } catch (e) {
        if (stale() || SynologyErrorHelper.isSessionExpired(e)) return;
        // A removed file or malformed legacy entry must not block other titles.
      }
    }
    if (stale()) return;
    _recent
      ..clear()
      ..addAll(restored);
    _notify();
  }

  Future<Uint8List?> stationCover(VideoLibrary lib, VideoRow row) {
    final id = row['id'] as int;
    bool stale() => isClosed || !videoLibraries.contains(lib);
    if (stale() || row['library_id'].toString() != lib.id.toString()) {
      return Future.value();
    }
    return artwork.get(lib.kind, id, () async {
      if (stale() || row['library_id'].toString() != lib.id.toString()) {
        return null;
      }
      try {
        final image = await videoRequest(lib, (vs) => vs.poster(lib.kind, id));
        if (image.isNotEmpty && !isStationPlaceholder(image)) return image;
      } catch (e) {
        if (SynologyErrorHelper.isSessionExpired(e) ||
            SynologyErrorHelper.isPermissionDenied(e)) {
          rethrow;
        }
      }
      if (stale() ||
          !(lib.kind == VideoKind.movie || lib.kind == VideoKind.show)) {
        return null;
      }
      var files = VideoStation.files(row);
      if (files.isEmpty && lib.kind == VideoKind.show) {
        final episodes = await videoRequest(lib, (vs) => vs.episodes(id));
        files = episodes
            .where((e) =>
                e['tvshow_id'].toString() == '$id' &&
                e['library_id'].toString() == '${lib.id}')
            .expand(VideoStation.files)
            .take(1)
            .toList();
      }
      final path = files.firstOrNull?['path'];
      if (path is! String || stale()) return null;
      try {
        final poster = await scanner.sidecarPoster(path, stale);
        if (poster == null || stale()) return null;
        return await scanner.read(poster, 8388608);
      } catch (e) {
        if (!stale()) _check(e);
        rethrow;
      }
    });
  }

  Future<T> videoRequest<T>(
      VideoLibrary library, Future<T> Function(VideoStation) call) async {
    bool stale() => isClosed || !videoLibraries.contains(library);
    if (stale()) throw const VideoStationError('expired library');
    try {
      final result = await call(station);
      if (stale()) throw const VideoStationError('expired library');
      return result;
    } catch (e) {
      if (!stale()) _check(e);
      rethrow;
    }
  }

  Future<bool> videoAllowed(
      VideoLibrary lib, VideoKind kind, int id, int file) async {
    try {
      final libraries = VideoLibrary.visible(await station.libraries());
      if (isClosed || !libraries.any((l) => l.key == lib.key)) return false;
      final detail = await station.detail(kind, id);
      return !isClosed &&
          int.tryParse('${detail['library_id']}') == lib.id &&
          VideoStation.files(detail).any((f) => f['id'] == file);
    } catch (e) {
      _check(e);
      return false;
    }
  }

  Future<T> _trackRequest<T>(Future<T> Function() request) async {
    if (isClosed) throw const VideoStationError('expired');
    try {
      final result = await request();
      if (isClosed) throw const VideoStationError('expired');
      return result;
    } catch (e) {
      _check(e);
      rethrow;
    }
  }

  Future<Map<int, String>> subtitleOptions(int file) async {
    final rows = await _trackRequest(() => station.subtitles(file));
    final options = <int, String>{};
    for (final row in rows) {
      final id = int.tryParse('${row['id']}');
      if (id == null) continue;
      final label = [row['lang'], row['title'], row['format']]
          .whereType<String>()
          .map((v) => v.trim())
          .where((v) => v.isNotEmpty)
          .toSet()
          .join(' · ');
      options[id] = '#${options.length + 1}  $label'.trim();
    }
    return options;
  }

  Future<Uint8List> subtitleData(int file, int track) =>
      _trackRequest(() => station.subtitle(file, track));

  Future<VideoStream> openVideo(int file,
      {VideoQuality quality = VideoQuality.raw}) async {
    if (isClosed) throw const VideoStationError('expired');
    try {
      final stream = await station.open(file, quality: quality);
      if (!isClosed) return stream;
      await stream.close();
      throw const VideoStationError('expired');
    } catch (e) {
      _check(e);
      rethrow;
    }
  }

  final SynologyApi api;
  final String server, _sid, scope;
  final SharedPreferences prefs;
  final void Function() expired;
  final CinemaScanner scanner;
  late CinemaConfig _config;
  late String base;
  List<CinemaSource> sources = [];
  List<CinemaSource> _missing = [];
  Iterable<CinemaSource> get managedSources =>
      manager ? sources.followedBy(_missing) : sources;
  final items = <CinemaItem>[];
  bool manager = false, busy = false, saving = false;
  int directories = 0, errors = 0, skipped = 0, _generation = 0;
  String? notice;
  bool get autoNext => prefs.getBool('cinema.autoNext.$scope') ?? true;
  void setAutoNext(bool value) {
    prefs.setBool('cinema.autoNext.$scope', value);
    _notify();
  }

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
    try {
      return await _folders(parent);
    } catch (e) {
      _check(e);
      rethrow;
    }
  }

  Future<List<String>> _folders(String? parent) async {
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
              !s.missing &&
              s.id == e.source &&
              s.library == e.library &&
              e.path.startsWith('${s.path}/') &&
              (s.recursive || e.path.lastIndexOf('/') == s.path.length))) {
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
      _recent.clear();
      artwork.clear();
      _videoGeneration++;
      videoLibraries = const [];
      videoAccess = VideoAccess.idle;
      videoTranscodeSupported = false;
      videoRendererAllowed = false;
      videoCastSupported = false;
      videoCollections = const [];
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
    _missing = [];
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
      _missing = loaded.where((s) => s.missing).toList();
      sources = loaded.where((s) => !s.missing).toList()
        ..sort((a, b) => a.order.compareTo(b.order));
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
