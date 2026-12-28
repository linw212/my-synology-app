import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';
import 'audio_station.dart';

/// Local metadata only. Never persist stream URLs, artwork or session IDs.
class MusicShelf {
  MusicShelf(this._notify,
      {SharedPreferences? prefs, String? server, String? user})
      : _prefs = prefs,
        _key = 'music.v1.${jsonEncode([server, user])}' {
    final raw = _prefs?.getString(_key);
    if (raw == null) return;
    try {
      final json = jsonDecode(raw) as Map<String, dynamic>;
      _favorites = _read(json['favorites']);
      _recent = _read(json['recent']);
      for (final entry in (json['lists'] as Map).entries) {
        _lists[entry.key as String] = _read(entry.value);
      }
    } on FormatException {
      // Ignore malformed local data without blocking the remote library.
    } on TypeError {
      _lists.clear();
    }
  }

  final void Function() _notify;
  final SharedPreferences? _prefs;
  final String _key;
  int revision = 0;
  List<Song> _favorites = [], _recent = [];
  final _lists = <String, List<Song>>{};
  final _texts = <String, String>{};

  List<Song> get favorites => List.unmodifiable(_favorites);
  List<Song> get recent => List.unmodifiable(_recent);
  Map<String, List<Song>> get playlists => Map.unmodifiable({
        for (final e in _lists.entries) e.key: List<Song>.unmodifiable(e.value)
      });
  bool liked(Song s) => _favorites.any((x) => x.id == s.id);
  static List<Song> _read(dynamic rows) =>
      (rows as List).map(Song.parse).whereType<Song>().toList();
  static List<Map<String, Object>> _rows(List<Song> list) => [
        for (final s in list)
          {
            'id': s.id,
            'title': s.title,
            'artist': s.artist,
            'album': s.album,
            'duration': s.seconds
          }
      ];

  void _changed() {
    revision++;
    _notify();
  }

  void _save() {
    _prefs?.setString(
        _key,
        jsonEncode({
          'favorites': _rows(_favorites),
          'recent': _rows(_recent),
          'lists': {for (final e in _lists.entries) e.key: _rows(e.value)}
        }));
    _changed();
  }

  void remember(Song s) {
    _recent.removeWhere((x) => x.id == s.id);
    _recent.insert(0, s);
    if (_recent.length > 100) _recent.removeLast();
    _save();
  }

  void forget(Song s) {
    _recent.removeWhere((x) => x.id == s.id);
    _save();
  }

  void favorite(Song s) {
    if (liked(s)) {
      _favorites.removeWhere((x) => x.id == s.id);
    } else {
      _favorites.insert(0, s);
    }
    _save();
  }

  void create(String name) {
    if (name.trim().isEmpty) return;
    _lists.putIfAbsent(name.trim(), () => []);
    _save();
  }

  void add(String name, Song song) {
    if (name.trim().isEmpty) return;
    final list = _lists.putIfAbsent(name.trim(), () => []);
    if (list.any((x) => x.id == song.id)) return;
    list.add(song);
    _save();
  }

  void remove(String name, Song song) {
    _lists[name]?.removeWhere((s) => s.id == song.id);
    _save();
  }

  void delete(String name) {
    _lists.remove(name);
    _save();
  }

  String lyrics(Song song) =>
      _texts[song.id] ?? _prefs?.getString('$_key.lyric.${song.id}') ?? '';
  void setLyrics(Song song, String text) {
    _texts[song.id] = text;
    _prefs?.setString('$_key.lyric.${song.id}', text);
    _changed();
  }
}
