import 'dart:convert';
import '../crypto/crypto_service.dart';
import 'lan_discovery.dart';

final nasTrust = NasTrust();

bool validLanIp(String ip) =>
    ip.trim() == ip && isPrivateLanHost(ip) && !ip.startsWith('169.254.');
bool privateNasIp(Uri uri) => uri.scheme == 'https' && validLanIp(uri.host);

bool canPair(Uri uri) =>
    uri.scheme == 'https' &&
    RegExp(r'^(?:[a-z0-9][a-z0-9-]*\.)+[a-z][a-z0-9-]*$').hasMatch(uri.host) &&
    !RegExp(r'(^|\.)quickconnect\.(to|cn)$').hasMatch(uri.host);

class NasTrust {
  static const _key = 'nas_https_trust_v1';
  final _temporary = <String, String>{};
  Map<String, String> _saved = {};
  int revision = 0;
  bool unavailable = false;

  Future<void> load() async {
    unavailable = true;
    final data = await CryptoService.storage.read(key: _key);
    _saved =
        data == null ? {} : Map<String, String>.from(jsonDecode(data) as Map);
    unavailable = false;
    endSession();
  }

  void endSession() {
    _temporary.clear();
    revision++;
  }

  String? pin(Uri uri) =>
      privateNasIp(uri) ? _temporary[uri.origin] ?? _saved[uri.origin] : null;
  String? lan(Uri uri) {
    if (!canPair(uri)) return null;
    final ip = _saved[uri.origin];
    return ip != null && validLanIp(ip) ? ip : null;
  }

  Future<void> _save(String origin, String? value) async {
    if (unavailable) await load();
    final copy = {..._saved}..remove(origin);
    if (value != null) copy[origin] = value;
    await CryptoService.storage.write(key: _key, value: jsonEncode(copy));
    _saved = copy;
    _temporary.remove(origin);
    revision++;
  }

  Future<void> forget(Uri uri) => _save(uri.origin, null);
  Future<void> accept(Uri uri, String fingerprint,
      {required bool always}) async {
    if (!privateNasIp(uri) ||
        !RegExp(r'^[0-9a-f]{64}$').hasMatch(fingerprint)) {
      throw const FormatException();
    }
    if (always) {
      await _save(uri.origin, fingerprint);
    } else {
      _temporary[uri.origin] = fingerprint;
      revision++;
    }
  }

  Future<void> pair(Uri uri, String ip) async {
    if (!canPair(uri) || !validLanIp(ip)) throw const FormatException();
    await _save(uri.origin, ip);
  }
}

typedef NasCertificate = ({String fingerprint, DateTime start, DateTime end});

bool validNasDates(NasCertificate value) {
  final now = DateTime.now();
  return !now.isBefore(value.start) && now.isBefore(value.end);
}
