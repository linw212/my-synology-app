part of 'cubit.dart';

class CinemaProfile {
  CinemaProfile._(this._key, this.available, this.originalTitle,
      this.originalYear, this.originalSummary, this._overrides);
  final String _key;
  final bool Function() available;
  final String originalTitle, originalSummary;
  final int? originalYear;
  final _ProfileData? _overrides;
  Map<String, dynamic> get _data => _overrides?.data ?? const {};
  String get title => _data['title'] is String ? _data['title'] : originalTitle;
  String get summary =>
      _data['summary'] is String ? _data['summary'] : originalSummary;
  int? get year => _data.containsKey('year')
      ? int.tryParse('${_data['year']}')
      : originalYear;
  Uint8List? get poster => _overrides?.poster;
}

class _ProfileData {
  _ProfileData(this.raw, this.data);
  final String raw;
  final Map<String, dynamic> data;
  late final Uint8List? poster = _decode();
  Uint8List? _decode() {
    final value = data['poster'];
    if (value is! String || value.length > 700000) return null;
    try {
      return base64Decode(value);
    } on FormatException {
      return null;
    }
  }
}

extension LocalProfiles on CinemaCubit {
  CinemaProfile fileProfile(CinemaItem item) => _profile([
        'file',
        item.library,
        item.source,
        if (item.episode == null) item.path else ['series', item.title]
      ], () => !isClosed && items.contains(item), item.title, item.year,
          item.description ?? '');

  CinemaProfile stationProfile(VideoLibrary lib, VideoRow row,
      {VideoKind? kind}) {
    final id = row['id'];
    bool allowed() =>
        !isClosed &&
        videoLibraries.contains(lib) &&
        id is int &&
        row['library_id'].toString() == '${lib.id}';
    return _profile(
        ['station', lib.id, (kind ?? lib.kind).type, id],
        allowed,
        row['title']?.toString() ?? '—',
        videoYear(row['original_available']),
        [row['summary'], row['description'], row['plot']]
                .whereType<String>()
                .map((s) => s.trim())
                .where((s) => s.isNotEmpty)
                .firstOrNull ??
            '');
  }

  CinemaProfile _profile(List<Object?> id, bool Function() available,
      String title, int? year, String summary) {
    final key = 'cinema.$scope.profile.${jsonEncode(id)}';
    final raw = prefs.get(key);
    _ProfileData? data;
    if (raw is String && available()) {
      data = _profiles.remove(key);
      if (data?.raw != raw) {
        data = null;
        try {
          final value = jsonDecode(raw);
          if (value is Map<String, dynamic>) data = _ProfileData(raw, value);
        } on FormatException {/* Fall back to the catalog. */}
      }
      if (data != null) {
        if (_profiles.length >= 16) _profiles.remove(_profiles.keys.first);
        _profiles[key] = data;
      }
    }
    return CinemaProfile._(key, available, title, year, summary, data);
  }

  Future<void> saveProfile(CinemaProfile p, String title, int? year,
      String summary, Uint8List? poster) async {
    if (isClosed ||
        !p.available() ||
        !p._key.startsWith('cinema.$scope.profile.')) {
      throw StateError('Unavailable');
    }
    if (title.trim().isEmpty ||
        year != null && (year < 1000 || year > 9999) ||
        (poster?.length ?? 0) > 512000) {
      throw ArgumentError('Invalid metadata');
    }
    final data = {
      if (title != p.originalTitle) 'title': title.trim(),
      if (year != p.originalYear) 'year': year,
      if (summary != p.originalSummary) 'summary': summary.trim(),
      if (poster != null) 'poster': base64Encode(poster)
    };
    final saved = await (data.isEmpty
        ? prefs.remove(p._key)
        : prefs.setString(p._key, jsonEncode(data)));
    if (!saved) throw StateError('Cannot save');
    _profiles.remove(p._key);
    _notify();
  }
}
