import 'scan.dart';
import 'video_station.dart';

enum VideoAccess { idle, loading, unavailable, denied, failed, ready }

typedef StationMetadata = ({
  String? rating,
  List<String> genres,
  List<({String name, String role})> credits,
});

/// DSM can return a string or a named object for each person or genre.
StationMetadata stationMetadata(VideoRow row) {
  final extra = row['additional'];
  Object? field(String key) => (extra is Map ? extra[key] : null) ?? row[key];
  String text(Object? value) => value is String ? value.trim() : '';
  String nameOf(Object? entry) => text(entry is Map ? entry['name'] : entry);

  final credits = <({String name, String role})>[];
  void addCredits(String key, String fallback) {
    final entries = field(key);
    if (entries is! List) return;
    for (final entry in entries) {
      if (credits.length >= 12) break;
      final name = nameOf(entry);
      if (name.isEmpty) continue;
      final role = entry is Map ? text(entry['role']) : '';
      credits.add((name: name, role: role.isEmpty ? fallback : role));
    }
  }

  addCredits('director', '导演');
  addCredits('actor', '演员');

  final genres = <String>{};
  final values = field('genre');
  if (values is List) {
    for (final entry in values) {
      final name = nameOf(entry);
      if (name.isNotEmpty) genres.add(name);
      if (genres.length == 5) break;
    }
  }
  final raw = row['rating'];
  final rating = raw is num ? raw.toDouble() : double.tryParse(text(raw));
  return (
    rating: rating != null && rating > 0 && rating <= 10
        ? rating.toStringAsFixed(1)
        : null,
    genres: List<String>.unmodifiable(genres),
    credits: List<({String name, String role})>.unmodifiable(credits),
  );
}

int? videoYear(Object? raw) {
  final s = raw?.toString().trim() ?? '';
  if (RegExp(r'^[1-9]\d{3}$').hasMatch(s)) return int.parse(s);
  final date = DateTime.tryParse(s);
  if (date == null ||
      date.year < 1000 ||
      date.toIso8601String().split('T').first != s) {
    return null;
  }
  return date.year;
}

class VideoLibrary {
  const VideoLibrary(this.kind, this.id, this.title);
  final VideoKind kind;
  final int id;
  final String title;
  (VideoKind, int) get key => (kind, id);

  static List<VideoLibrary> visible(List<VideoRow> rows) {
    final result = <VideoLibrary>[];
    for (final row in rows) {
      final kind = VideoKind.values
          .where((k) => k != VideoKind.episode && k.type == row['type'])
          .firstOrNull;
      if (kind == null || row['visible'] != true || row['id'] is! int) continue;
      final title = row['title']?.toString().trim() ?? '';
      result
          .add(VideoLibrary(kind, row['id'], title.isEmpty ? kind.api : title));
    }
    return result;
  }
}

CinemaItem videoItem(
        VideoLibrary lib, VideoKind kind, VideoRow item, VideoRow file) =>
    CinemaItem(
        library: 'vs:${lib.kind.type}:${lib.id}',
        source: '${kind.type}:${item['id']}',
        path: '${file['id']}:${file['filesize']}:${file['duration']}',
        title: item['title']?.toString() ?? '—');

// Keep the resulting Duration in the exact integer range on the web.
const _maxMediaSeconds = 9007199254740991 ~/ Duration.microsecondsPerSecond;

/// Parses Video Station durations formatted as `H:MM:SS`, `MM:SS`, or seconds.
int parseVideoDurationMs(Object? raw) {
  final s = raw?.toString().trim() ?? '';
  if (s.isEmpty) return 0;
  final clock = RegExp(r'^(\d+):(\d{2})(?::(\d{2}))?$').firstMatch(s);
  if (clock != null) {
    final first = int.tryParse(clock.group(1)!);
    if (first == null || first > _maxMediaSeconds ~/ 60) return 0;
    final second = int.parse(clock.group(2)!);
    final third = clock.group(3);
    if (third != null) {
      final sec = int.parse(third);
      if (second >= 60 || sec >= 60) return 0;
      final seconds = first * 3600 + second * 60 + sec;
      return seconds > _maxMediaSeconds ? 0 : seconds * 1000;
    }
    if (second >= 60) return 0;
    final seconds = first * 60 + second;
    return seconds > _maxMediaSeconds ? 0 : seconds * 1000;
  }
  final numeric = num.tryParse(s);
  if (numeric != null && numeric > 0 && numeric <= _maxMediaSeconds) {
    return (numeric * 1000).round();
  }
  return 0;
}

/// Converts Video Station's read-only file `position` (seconds) into ms after
/// validating against duration and `watched_ratio`.
int remotePositionMs(VideoRow file) {
  final rawPos = file['position'];
  if (rawPos is num && !rawPos.isFinite) return 0;
  final posSec = rawPos is num
      ? rawPos.toInt()
      : int.tryParse(rawPos?.toString().trim() ?? '');
  if (posSec == null || posSec <= 0 || posSec > _maxMediaSeconds) return 0;
  final rawRatio = file['watched_ratio'];
  final ratio = rawRatio is num
      ? rawRatio.toDouble()
      : double.tryParse(rawRatio?.toString().trim() ?? '');
  if (ratio != null && ratio.isFinite && ratio >= 0.99) return 0;
  final ms = posSec * 1000;
  final durationMs = parseVideoDurationMs(file['duration']);
  if (durationMs > 0 && ms >= durationMs) return 0;
  return ms;
}

/// Merges local progress with read-only NAS progress only when opted in.
int mergeResumePosition({
  required int localMs,
  required int remoteMs,
  required int durationMs,
  required bool useRemote,
  bool? localCompleted,
}) {
  // Prefer the player's duration when known, as NAS metadata can differ.
  if (localCompleted ?? (durationMs > 0 && localMs >= durationMs * 0.99)) {
    return 0;
  }
  if (!useRemote || remoteMs <= 0) return localMs;
  if (durationMs > 0 && remoteMs >= durationMs * 0.99) return localMs;
  return localMs > remoteMs ? localMs : remoteMs;
}
