import 'dart:typed_data';
import 'video_station.dart';

// Content checksum of the verified 120×180 default PNG, never a size-only rule.
bool isStationPlaceholder(Uint8List bytes) =>
    bytes.length == 1464 &&
    bytes[19] == 120 &&
    bytes[23] == 180 &&
    bytes.fold<int>(0, (a, b) => (a * 31 + b) & 0xffffffff) == 3951845181;

class StationArtwork {
  final _cache = <(VideoKind, int), Uint8List>{};
  int _bytes = 0;
  final _requests = <(VideoKind, int), Future<Uint8List?>>{};
  final _lanes = List.generate(4, (_) => Future<void>.value());
  int _index = 0, _generation = 0;
  void clear() {
    _generation++;
    _requests.clear();
    _cache.clear();
    _bytes = 0;
  }

  Future<Uint8List?> get(
      VideoKind kind, int id, Future<Uint8List?> Function() read) {
    final key = (kind, id);
    final hit = _cache.remove(key);
    if (hit != null) {
      _cache[key] = hit;
      return Future.value(hit);
    }
    return _requests.putIfAbsent(key, () {
      final lane = _index++ % _lanes.length;
      final ticket = _generation;
      final result = _lanes[lane].then<Uint8List?>((_) async {
        if (ticket != _generation) return null;
        try {
          final bytes = await read();
          if (ticket != _generation ||
              bytes == null ||
              bytes.isEmpty ||
              isStationPlaceholder(bytes)) {
            return null;
          }
          _cache[key] = bytes;
          _bytes += bytes.length;
          while (_cache.length > 48 || _bytes > 16 * 1024 * 1024) {
            _bytes -= _cache.remove(_cache.keys.first)!.length;
          }
          return bytes;
        } catch (_) {
          return null;
        }
      });
      _lanes[lane] = result.then((_) {
        if (ticket == _generation) _requests.remove(key);
      });
      return result;
    });
  }
}
