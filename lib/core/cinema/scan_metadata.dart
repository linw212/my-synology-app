part of 'scan.dart';

final _sample = RegExp(r'(^|[ ._\-])(samples?|trailer|样片|预告片)([ ._\-]|$)',
    caseSensitive: false);

bool _isVideo(FileItem file) =>
    !file.isDir &&
    (file.isVideo || {'m2ts', 'mpeg', 'mpg', 'rmvb'}.contains(file.extension));

bool _canSharePoster(List<FileItem> videos) {
  if (videos.length == 1) return true;
  String? series;
  for (final video in videos) {
    final match = _episode.firstMatch(video.name);
    if (match == null) return false;
    final prefix = video.name
        .substring(0, match.start)
        .replaceAll(RegExp(r'[ ._-]+$'), '')
        .toLowerCase();
    if (prefix.isEmpty || (series != null && series != prefix)) return false;
    series = prefix;
  }
  return series != null;
}

class _Sidecars {
  final files = <String, FileItem>{};
  final subtitles = <String, String>{};

  void add(FileItem file) {
    final name = file.name.toLowerCase();
    files[name] = file;
    if ({'srt', 'vtt'}.contains(file.extension)) {
      final stem = name.substring(0, name.lastIndexOf('.'));
      subtitles[stem] = file.path;
      final base = stem.replaceFirst(
          RegExp(
              r'(\.(zh(-cn|-tw|-hans|-hant)?|cn|chs|cht|en|eng|forced|default|sdh|简体|繁体))+$'),
          '');
      subtitles.putIfAbsent(base, () => file.path);
    }
  }

  FileItem? nfo(String stem, bool single) {
    final file = files['$stem.nfo'] ?? (single ? files['movie.nfo'] : null);
    return (file?.size ?? 0) > 256 * 1024 ? null : file;
  }

  String? poster(String stem, {required bool generic}) {
    for (final prefix in [
      '$stem-poster',
      stem,
      if (generic) ...['poster', 'folder', 'cover']
    ]) {
      for (final suffix in ['jpg', 'jpeg', 'png', 'webp']) {
        final file = files['$prefix.$suffix'];
        if (file != null) return file.path;
      }
    }
    return null;
  }
}

Map<String, dynamic> _parseNfo(Uint8List bytes) {
  final text = utf8.decode(bytes);
  if (RegExp(r'<!\s*(DOCTYPE|ENTITY)', caseSensitive: false).hasMatch(text)) {
    throw const FormatException();
  }
  final root = XmlDocument.parse(text).rootElement;
  final data = <String, dynamic>{};
  for (final field in [
    'title',
    'showtitle',
    'year',
    'plot',
    'season',
    'episode'
  ]) {
    final value = root.getElement(field)?.innerText.trim();
    if (value != null &&
        value.isNotEmpty &&
        value.length <= (field == 'plot' ? 8192 : 256)) {
      data[field] = value;
    }
  }
  final ratingRaw = root.getElement('rating')?.innerText.trim();
  if (ratingRaw != null && ratingRaw.isNotEmpty && ratingRaw.length <= 16) {
    final parsed = double.tryParse(ratingRaw);
    if (parsed != null && parsed.isFinite && parsed > 0 && parsed <= 10) {
      data['rating'] = parsed.toStringAsFixed(1);
    }
  }
  final genres = <String>[];
  for (final node in root.findElements('genre')) {
    final g = node.innerText.trim();
    if (g.isNotEmpty && g.length <= 40 && !genres.contains(g)) {
      genres.add(g);
      if (genres.length >= 6) break;
    }
  }
  if (genres.isNotEmpty) data['genres'] = genres;

  final credits = <Map<String, String>>[];
  for (final node in root.findElements('director')) {
    final name = node.innerText.trim();
    if (name.isNotEmpty && name.length <= 80) {
      credits.add({'name': name, 'role': '导演'});
      if (credits.length >= 4) break;
    }
  }
  for (final node in root.findElements('actor')) {
    if (credits.length >= 12) break;
    final name = node.getElement('name')?.innerText.trim() ?? '';
    if (name.isEmpty || name.length > 80) continue;
    final role = node.getElement('role')?.innerText.trim() ?? '';
    credits.add({
      'name': name,
      if (role.isNotEmpty && role.length <= 80) 'role': role,
    });
  }
  if (credits.isNotEmpty) data['credits'] = credits;
  return data;
}

final _episode = RegExp(
    r'(?:S(\d{1,3})[ ._-]*E(\d{1,4})|(?:第([零一二三四五六七八九十百两\d]+)季\s*)?第([零一二三四五六七八九十百两\d]+)[集话話])',
    caseSensitive: false);
final _year = RegExp(r'(?<!\d)(19\d\d|20\d\d)(?!\d)');
int? _number(String? value) {
  if (value == null) return null;
  final numeric = int.tryParse(value);
  if (numeric != null) return numeric;
  int total = 0, current = 0;
  for (final ch in value.split('')) {
    if (ch == '十' || ch == '百') {
      total += (current == 0 ? 1 : current) * (ch == '十' ? 10 : 100);
      current = 0;
    } else {
      current = ch == '两' ? 2 : '零一二三四五六七八九'.indexOf(ch);
      if (current < 0) return null;
    }
  }
  return total + current;
}

CinemaItem _identify(
    FileItem video,
    String base,
    String type,
    String library,
    String source,
    Map<String, dynamic> data,
    String? poster,
    String? subtitle) {
  final match = _episode.firstMatch(base);
  final episode =
      int.tryParse(data['episode'] ?? '') ?? _number(match?[2] ?? match?[4]);
  final season = int.tryParse(data['season'] ?? '') ??
      _number(match?[1] ?? match?[3]) ??
      (episode != null ? 1 : null);
  final year = _year.firstMatch(base);
  String title = base
      .substring(0, match?.start ?? year?.start ?? base.length)
      .replaceAll(RegExp(r'[ ._\-(（\[]+$'), '')
      .replaceAll('.', ' ')
      .trim();
  if (title.isEmpty && episode != null) {
    final parts = video.path.split('/');
    title = parts[parts.length - 2];
    if (parts.length > 3 &&
        RegExp(r'^season\s*\d+$', caseSensitive: false).hasMatch(title)) {
      title = parts[parts.length - 3];
    }
  }
  final rawGenres = data['genres'];
  final genres = rawGenres is List
      ? List<String>.unmodifiable(
          rawGenres.whereType<String>().where((g) => g.isNotEmpty).take(6))
      : const <String>[];
  final rawCredits = data['credits'];
  final credits = <({String name, String role})>[];
  if (rawCredits is List) {
    for (final entry in rawCredits.take(12)) {
      if (entry is Map && entry['name'] is String) {
        final name = (entry['name'] as String).trim();
        if (name.isEmpty) continue;
        final role =
            entry['role'] is String ? (entry['role'] as String).trim() : '';
        credits.add((name: name, role: role));
      }
    }
  }
  final rating =
      data['rating'] is String && (data['rating'] as String).isNotEmpty
          ? data['rating'] as String
          : null;
  final showTitle = type != 'movie' && data['showtitle'] is String
      ? data['showtitle'] as String
      : null;
  final nfoTitle = data['title'] is String ? data['title'] as String : null;
  final plot = data['plot'] is String ? data['plot'] as String : null;
  return CinemaItem(
      path: video.path,
      library: library,
      source: source,
      title: showTitle ?? nfoTitle ?? (title.isEmpty ? base : title),
      season: season,
      episode: episode,
      year: int.tryParse('${data['year'] ?? year?[0] ?? ''}'),
      size: video.size,
      description: plot,
      rating: rating,
      genres: genres,
      credits: List.unmodifiable(credits),
      modified: video.mtime ?? 0,
      poster: poster,
      subtitle: subtitle);
}
