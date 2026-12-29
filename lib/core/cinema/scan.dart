import 'dart:collection';
import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:xml/xml.dart';

import '../api/synology_api.dart';
import '../file/models/file_item.dart';
import '../utils/session_error_helper.dart';
import 'scan_cache.dart';

part 'scan_metadata.dart';

class CinemaItem {
  final String path, title, library, source;
  final String? poster, subtitle, description, rating;
  final int? season, episode, year, size;
  final int modified;
  final List<String> genres;
  final List<({String name, String role})> credits;
  const CinemaItem(
      {required this.path,
      required this.title,
      required this.library,
      required this.source,
      this.poster,
      this.subtitle,
      this.description,
      this.rating,
      this.season,
      this.episode,
      this.year,
      this.size,
      this.modified = 0,
      this.genres = const [],
      this.credits = const []});
}

bool _valid(String path) =>
    path.startsWith('/') &&
    path.length <= 4096 &&
    !RegExp(r'[\x00-\x1f\\]|%(?:2e|2f|5c|00|25)', caseSensitive: false)
        .hasMatch(path) &&
    path
        .substring(1)
        .split('/')
        .every((p) => p.isNotEmpty && p != '.' && p != '..');

class CinemaScanner {
  // Bump when parsed NFO fields change, even for files with unchanged mtimes.
  static const _nfoSchema = 2;
  final SynologyApi api;
  final String server, sid, user;
  CinemaScanner(this.api, this.server, this.sid, this.user);

  ScanCache _cache(String library, String source) =>
      ScanCache(jsonEncode([server, user, library, source]));
  Future<void> clear(String library, String source) =>
      _cache(library, source).clear();

  Future<Uint8List> read(String path, int limit) async {
    if (!_valid(path) || limit <= 0) throw const FormatException();
    final url = api.getDownloadUrl(server: server, sid: sid, path: path);
    final response = await api.cinemaTransport.get<ResponseBody>(url,
        options: Options(
          responseType: ResponseType.stream,
          followRedirects: false,
          headers: {'Range': 'bytes=0-$limit'},
        ));
    final bytes = BytesBuilder(copy: false);
    await for (final chunk in response.data!.stream) {
      if (bytes.length + chunk.length > limit ||
          (response.headers.value('content-type') ?? '').contains('json')) {
        throw const FormatException();
      }
      bytes.add(chunk);
    }
    final data = bytes.takeBytes();
    // DSM 可能用 HTTP 200 和通用二进制 MIME 返回 JSON 错误。
    final first = data.firstWhere((byte) => byte > 32, orElse: () => 0);
    if (first == 0 || first == 0x7b) throw const FormatException();
    return data;
  }

  Future<List<FileItem>> _list(
      String directory, bool Function() cancelled, void Function()? skipped,
      {int? maxEntries}) async {
    final files = <String, FileItem>{};
    final seen = <String>{};
    int offset = 0;
    const limit = 200;
    while (!cancelled()) {
      final page = await api.listFiles(
          server: server,
          sid: sid,
          folderPath: directory,
          offset: offset,
          limit: limit,
          sortBy: 'name',
          sortDirection: 'asc');
      final entries = page['files'] as List;
      final total = int.tryParse('${page['total']}');
      if (maxEntries != null &&
          (total ?? (offset + entries.length)) > maxEntries) {
        return [];
      }
      final previous = seen.length;
      for (final raw in entries) {
        final file = FileItem.fromMap(raw);
        if (!seen.add(file.path) ||
            !_valid(file.path) ||
            file.path != '$directory/${file.name}' ||
            file.name.contains('/') ||
            file.aclRead == false ||
            file.name.startsWith('.') ||
            {'@eaDir', '#recycle', '#snapshot'}.contains(file.name)) {
          skipped?.call();
          continue;
        }
        files[file.path] = file;
      }
      offset += entries.length;
      if (entries.isNotEmpty && seen.length == previous) {
        throw const FormatException();
      }
      if (total == null ? entries.length < limit : offset >= total) break;
      if (entries.isEmpty) throw const FormatException();
    }
    return files.values.toList();
  }

  Future<String?> sidecarPoster(String raw, bool Function() cancelled) async {
    if (!_valid(raw) || cancelled()) return null;
    final path = raw.replaceFirst(RegExp(r'^/volume[0-9]+/'), '/');
    final slash = path.lastIndexOf('/');
    if (slash <= 0 ||
        path.split('/').any((part) =>
            part.startsWith('.') ||
            {'@eaDir', '#recycle', '#snapshot'}.contains(part))) {
      return null;
    }
    final dir = path.substring(0, slash);
    final files = await _list(dir, cancelled, null, maxEntries: 600);
    if (cancelled() || !files.any((f) => f.path == path && _isVideo(f))) {
      return null;
    }
    final stem = path.substring(slash + 1, path.lastIndexOf('.')).toLowerCase();
    final images = _Sidecars();
    for (final file in files) {
      if (!file.isDir &&
          (file.size ?? 0) <= 8388608 &&
          {'jpg', 'jpeg', 'webp', 'png'}.contains(file.extension)) {
        images.add(file);
      }
    }
    return images.poster(stem,
        generic: _canSharePoster(files.where(_isVideo).toList()));
  }

  Stream<CinemaItem> scan(String path,
      {required String library,
      required String source,
      required String type,
      required bool recursive,
      required bool ignoreSamples,
      required bool Function() cancelled,
      required void Function() onDirectory,
      bool localMetadata = true,
      bool matchSubtitles = true,
      void Function()? onSkipped,
      void Function()? onFailure,
      String? configRoot}) async* {
    if (!_valid(path)) throw const FormatException();
    final cache = _cache(library, source)..begin();
    try {
      final generation = DateTime.now().microsecondsSinceEpoch;
      final done = await cache.completed();
      final pending = Queue<String>()..add(path);
      final recheck = Queue<String>();
      bool complete = true;
      final excluded = configRoot ?? '/MySynology/Cinema';
      while ((pending.isNotEmpty || recheck.isNotEmpty) && !cancelled()) {
        final dir = (pending.isEmpty ? recheck : pending).removeFirst();
        if (dir == excluded || dir.startsWith('$excluded/')) continue;
        late List<FileItem> files;
        try {
          files = await _list(dir, cancelled, onSkipped);
        } catch (error) {
          final denied = SynologyErrorHelper.isPermissionDenied(error) ||
              SynologyErrorHelper.parseErrorCode(error) == 407;
          if (denied) await cache.clear();
          if (dir == path || SynologyErrorHelper.isSessionExpired(error)) {
            rethrow;
          }
          complete = false;
          onFailure?.call();
          continue;
        }
        if (cancelled()) return;
        onDirectory();
        final videos = <FileItem>[];
        final sidecars = _Sidecars();
        for (final file in files) {
          if (ignoreSamples && _sample.hasMatch(file.name)) {
            onSkipped?.call();
            continue;
          }
          if (file.isDir) {
            if (recursive && dir.split('/').length < 128) {
              (done.contains(file.path) ? recheck : pending).add(file.path);
            }
          } else if (_isVideo(file)) {
            videos.add(file);
          } else {
            sidecars.add(file);
          }
        }
        if (videos.isEmpty) {
          if (!done.contains(dir)) await cache.markDone(dir);
          continue;
        }
        final generic = _canSharePoster(videos);
        final old = await cache.load(dir);
        final rows = <Map<String, Object?>>[];
        try {
          for (final video in videos) {
            if (cancelled()) return;
            final base = video.name.substring(0, video.name.lastIndexOf('.'));
            final stem = base.toLowerCase();
            final nfo =
                localMetadata ? sidecars.nfo(stem, videos.length == 1) : null;
            final signature = jsonEncode([
              _nfoSchema,
              video.size,
              video.mtime,
              nfo?.path,
              nfo?.size,
              nfo?.mtime
            ]);
            final cached = old[video.path];
            Map<String, dynamic> metadata = {};
            bool valid = true;
            if (nfo != null) {
              try {
                if (nfo.aclRead == true &&
                    nfo.mtime != null &&
                    nfo.size != null &&
                    cached?['signature'] == signature) {
                  metadata = jsonDecode(cached!['metadata'] as String);
                } else {
                  metadata = _parseNfo(await read(nfo.path, 256 * 1024));
                }
              } catch (_) {
                valid = false;
                onFailure?.call();
              }
            }
            if (cancelled()) return;
            final item = _identify(
                video,
                base,
                type,
                library,
                source,
                metadata,
                localMetadata ? sidecars.poster(stem, generic: generic) : null,
                matchSubtitles ? sidecars.subtitles[stem] : null);
            rows.add({
              'scope': cache.scope,
              'directory': dir,
              'path': video.path,
              'signature': valid ? signature : null,
              'metadata': jsonEncode(metadata),
              'generation': generation
            });
            yield item;
            if (rows.length >= 100) {
              await cache.save(rows);
              rows.clear();
            }
          }
        } finally {
          // Flush the partial batch even when the stream subscription is cancelled.
          await cache.save(rows);
        }
        if (!cancelled() && !done.contains(dir)) await cache.markDone(dir);
      }
      if (complete && !cancelled()) await cache.clear(keep: generation);
    } finally {
      cache.end();
    }
  }
}
