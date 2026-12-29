import '../../api/nas_trust.dart';
import 'dart:async';
import 'dart:convert';

import 'package:dio/dio.dart';

import 'package:shared_preferences/shared_preferences.dart';

import '../../api/nas_connection.dart';
import '../../api/synology_api.dart';
import '../../crypto/crypto_service.dart';
import '../../api/nas_address.dart';
import '../../api/nas_transport.dart';
import '../models/login_history.dart';
import '../models/login_result.dart';
import '../models/user.dart';
import 'login_history_repository.dart';

class AuthRepository {
  static const _sessionKey = 'synology_session';

  final SynologyApi _api;
  final SharedPreferences _prefs;
  final LoginHistoryRepository _historyRepository;

  User? _currentUser;
  String? _sessionId;
  String? _server;
  String? _source;
  String? _route;
  String? _pendingEndpoint;

  Future<String> testConnection(NasAddress address) async {
    setNasRoute(address.server, address.connectHost);
    try {
      return await _api.prepareConnection(address.server);
    } finally {
      setNasRoute(_server ?? '', _route);
    }
  }

  // 只有正在等待验证码的登录才需要暂存密码。
  LoginHistory? _pending;
  String? _pendingDisplay;
  bool _rememberPassword = false;

  final DateTime Function() _now;
  final _attempts = <(String, String), (int, DateTime)>{};

  AuthRepository(this._api, this._prefs, {DateTime Function()? now})
      : _now = now ?? DateTime.now,
        _historyRepository = LoginHistoryRepository(_prefs);

  User? get currentUser => _currentUser;
  String? get sessionId => _sessionId;
  String? get server => _server;

  Future<bool> hasSavedSession() async {
    final saved = await CryptoService.storage.read(key: _sessionKey);
    if (saved != null && saved.isNotEmpty) return true;
    final sid = _prefs.getString('session_id');
    return sid != null && sid.isNotEmpty;
  }

  /// 只读提取本地保存会话的展示信息（不读取密码或 SID）。
  Future<({String username, String target})?> peekSavedSession() async {
    try {
      final saved = await CryptoService.storage.read(key: _sessionKey);
      if (saved != null && saved.isNotEmpty) {
        final session = jsonDecode(saved);
        if (session is Map) {
          final username = (session['username'] as String? ?? '').trim();
          final display = (session['display'] as String? ?? '').trim();
          final server = (session['server'] as String? ?? '').trim();
          final target = display.isNotEmpty ? display : server;
          if (username.isNotEmpty || target.isNotEmpty) {
            return (username: username, target: _friendlyHost(target));
          }
        }
      }
      final username = (_prefs.getString('username') ?? '').trim();
      final display = (_prefs.getString('server') ?? '').trim();
      if (username.isNotEmpty || display.isNotEmpty) {
        return (username: username, target: _friendlyHost(display));
      }
    } catch (_) {
      // 只用于加载页展示，解析失败静默回退
    }
    return null;
  }

  static String _friendlyHost(String raw) {
    final text = raw.trim();
    if (text.isEmpty) return '';
    final quick = NasAddress.quickId(text);
    if (quick != null) return quick;
    final uri = Uri.tryParse(text);
    if (uri != null && uri.host.isNotEmpty) return uri.host;
    return text.replaceFirst(RegExp(r'^https?://', caseSensitive: false), '');
  }

  /// 恢复本地会话并验证；仅明确会话过期时尝试用记住的凭据静默刷新。
  Future<LoginResult?> restoreSession() async {
    try {
      if (!await _restoreLocal()) return null;
      await verifySession();
      return LoginResult(requiresOtp: false, user: _currentUser!);
    } on SessionExpiredException {
      final refreshed = await refreshSession();
      if (refreshed != null) return refreshed;
      throw const SessionExpiredException();
    } catch (error) {
      if (_loginCancel.isCancelled) rethrow;
      if (isTransientNetworkError(error)) {
        _clearMemorySession();
      } else {
        await discardSession();
      }
      rethrow;
    }
  }

  /// 只从本地恢复候选会话，验证完成前不进入主界面。
  Future<bool> isAuthenticated() async {
    final result = await restoreSession();
    return result != null && !result.requiresOtp;
  }

  CancelToken _loginCancel = CancelToken();
  CancelToken? _probeCancel;

  void cancelRequests() {
    _loginCancel.cancel();
    _probeCancel?.cancel();
  }

  void _checkActive() {
    if (_loginCancel.isCancelled) throw const NasNotice('已取消登录');
  }

  Future<void> verifySession() async {
    _checkActive();
    final cancel = _probeCancel = CancelToken();
    await _api
        .checkSession(_server!, _sessionId!, cancel)
        .timeout(const Duration(seconds: 12), onTimeout: () {
      cancel.cancel();
      throw TimeoutException('检查登录超时');
    });
  }

  // 已断线时不再向旧地址发送 logout 或尝试密码登录。
  Future<void> discardSession() async {
    nasTrust.endSession();
    setNasRoute('', null);
    await _clearSession();
  }

  Future<bool> _restoreLocal() async {
    await _historyRepository.migrateLegacyHistory();
    final minutes = _prefs.getInt('idleMinutes') ?? 0;
    final last = _prefs.getInt('lastActivity');
    if (minutes > 0 &&
        (last == null ||
            _now().millisecondsSinceEpoch - last >= minutes * 60000)) {
      await _clearSession();
      return false;
    }
    final saved = await CryptoService.storage.read(key: _sessionKey);
    if (saved != null) {
      final session = jsonDecode(saved) as Map<String, dynamic>;
      await _clearLegacySession();
      final source =
          session['source'] as String? ?? session['server'] as String;
      // 中继租约和端口可能变化。重启后重新核对 ID，再恢复当前会话。
      final target = NasAddress.quickId(source) == null
          ? session['server'] as String
          : await _api
              .prepareConnection(source)
              .timeout(const Duration(seconds: 12));
      _api.restoreAuthMeta(
        target,
        path: session['authPath'] as String?,
        version: session['authVersion'] is int
            ? session['authVersion'] as int
            : null,
      );
      _restore(session['sid'], target, session['username'], session['display'],
          source: source, route: session['connectHost']);
      return true;
    }
    final sid = _prefs.getString('session_id');
    final username = _prefs.getString('username');
    final display = _prefs.getString('server');
    if (sid == null || sid.isEmpty || username == null || display == null) {
      await _clearLegacySession();
      return false;
    }
    final server = SynologyApi.normalizeServer(display);
    await _saveSession(sid, server, username, display);
    _restore(sid, server, username, display);
    return true;
  }

  void _restore(String sid, String server, String username, String display,
      {String? source, String? route}) {
    _source = source ?? server;
    _route = route;
    setNasRoute(server, route);
    _sessionId = sid;
    _server = server;
    _currentUser = User(id: '1', username: username, server: display);
  }

  Future<void> _saveSession(
      String sid, String server, String username, String display,
      {String? source, String? route}) async {
    if ((_prefs.getInt('idleMinutes') ?? 0) > 0) {
      await _prefs.setInt('lastActivity', _now().millisecondsSinceEpoch);
    }
    final authPath = _api.authPathFor(server);
    final authVersion = _api.authVersionFor(server);
    await CryptoService.storage.write(
      key: _sessionKey,
      value: jsonEncode({
        'sid': sid,
        'source': source ?? server,
        if (route != null) 'connectHost': route,
        'server': server,
        'username': username,
        'display': display,
        if (authPath != null) 'authPath': authPath,
        if (authVersion != null) 'authVersion': authVersion,
      }),
    );
    await _clearLegacySession();
  }

  Future<Map<String, dynamic>> _authenticate(LoginHistory account,
      Future<Map<String, dynamic>> Function() request) async {
    final key = (account.server, account.username.trim().toLowerCase());
    final now = _now();
    _attempts.removeWhere((_, entry) => !entry.$2.isAfter(now));
    final previous = _attempts[key];
    if (previous != null && previous.$1 >= 5) {
      throw NasNotice(
          '尝试次数过多，请在 ${previous.$2.difference(now).inSeconds + 1} 秒后重试');
    }
    try {
      final result = await request();
      if (result['requiresOtp'] != true) _attempts.remove(key);
      return result;
    } on CredentialRejected {
      final count = (previous?.$1 ?? 0) + 1;
      _attempts[key] = (count, _now().add(const Duration(minutes: 1)));
      if (count >= 5) throw const NasNotice('连续验证失败，已暂停登录 1 分钟');
      rethrow;
    }
  }

  Future<LoginResult> login({
    required String server,
    required String username,
    required String password,
    String? displayServer,
    bool rememberPassword = true,
    LoginHistory? trustedDevice,
    String? connectHost,
    bool discover = false,
  }) async {
    cancelOtp();
    final endpoint = SynologyApi.normalizeServer(server);
    if (password.isEmpty) throw const NasNotice('请输入密码');
    if (trustedDevice != null &&
        (SynologyApi.normalizeServer(trustedDevice.server) != endpoint ||
            trustedDevice.username != username)) {
      trustedDevice = null;
    }
    final display = displayServer ?? server;
    final history = LoginHistory(
      server: endpoint,
      connectHost: connectHost,
      username: username,
      password: password,
      useHttps: endpoint.startsWith('https://'),
      loginTime: DateTime.now(),
      deviceId: trustedDevice?.deviceId,
      deviceToken: trustedDevice?.deviceToken,
      deviceName: trustedDevice?.deviceName,
    );
    late String target;
    late Map<String, dynamic> result;
    setNasRoute(endpoint, connectHost);
    try {
      result = await _authenticate(history, () async {
        target = await _api.prepareConnection(endpoint,
            discover: discover && endpoint.startsWith('https://'));
        _checkActive();
        return _api.login(
            cancelToken: _loginCancel,
            server: target,
            username: username,
            password: password,
            session: 'webui',
            deviceId: history.deviceId);
      });
    } catch (_) {
      setNasRoute(_server ?? '', _route);
      rethrow;
    }
    _checkActive();
    if (result['requiresOtp'] == true) {
      _pendingEndpoint = target;
      _pending = history;
      _pendingDisplay = display;
      _rememberPassword = rememberPassword;
      return LoginResult(
        requiresOtp: true,
        token: result['token'],
        otpTypes: result['otpTypes'],
      );
    }

    final user = await _complete(
        result['sid'], target, history, display, rememberPassword);
    return LoginResult(requiresOtp: false, user: user);
  }

  Future<User> _complete(String sid, String target, LoginHistory history,
      String display, bool remember) async {
    _checkActive();
    if (sid.isEmpty) throw const NasNotice('未收到有效会话');
    if (remember) {
      await _historyRepository.addHistory(history);
      _checkActive();
      await _saveSession(sid, target, history.username, display,
          source: history.server, route: history.connectHost);
    } else {
      // 临时登录不留下可恢复的会话，也不复用该账号此前保存的密码。
      await _clearSession();
      await _historyRepository.removeHistory(history);
    }
    _checkActive();
    _restore(sid, target, history.username, display,
        source: history.server, route: history.connectHost);
    cancelOtp();
    return _currentUser!;
  }

  void cancelOtp() {
    if (_pending != null) setNasRoute(_server ?? '', _route);
    _pendingEndpoint = null;
    _pending = null;
    _pendingDisplay = null;
    _rememberPassword = false;
  }

  Future<User> verifyOtp({
    required String token,
    required String otp,
    bool trustDevice = false,
  }) async {
    final pending = _pending;
    if (pending == null) throw const NasNotice('请重新登录');
    const deviceName = 'MySynologyApp';
    final trust = trustDevice && _rememberPassword;
    final result = await _authenticate(
        pending,
        () => _api.verifyOtp(
              cancelToken: _loginCancel,
              server: _pendingEndpoint!,
              username: pending.username,
              password: pending.password,
              token: token,
              otp: otp,
              session: 'webui',
              deviceName: deviceName,
              enableDeviceToken: trust,
            ));
    // 验证后重新生成记录，不沿用可能已被撤销的设备令牌。
    final history = LoginHistory(
      server: pending.server,
      connectHost: pending.connectHost,
      username: pending.username,
      password: pending.password,
      useHttps: pending.useHttps,
      loginTime: DateTime.now(),
      deviceId: trust ? result['did'] : null,
      deviceToken: trust ? result['device_token'] : null,
      deviceName: trust ? deviceName : null,
    );
    return _complete(result['sid'], _pendingEndpoint!, history,
        _pendingDisplay!, _rememberPassword);
  }

  Future<LoginResult> loginFromHistory(LoginHistory history,
          {String? displayServer, bool discover = false}) =>
      login(
        discover: discover,
        connectHost: history.connectHost,
        displayServer: displayServer ??
            NasAddress(history.server, connectHost: history.connectHost).label,
        server: history.server,
        username: history.username,
        password: history.password,
        trustedDevice: history.isTrustedDevice ? history : null,
      );

  /// 优先用记住的凭据与信任设备刷新；仅凭据/证书失效或无记住密码时清理旧会话。
  Future<LoginResult?> refreshSession() async {
    final endpoint = _source ?? _server;
    final user = _currentUser;
    if (user == null || endpoint == null) {
      await discardSession();
      return null;
    }
    final histories = await _historyRepository.getHistory();
    LoginHistory? matched;
    for (final item in histories) {
      if (item.password.isNotEmpty &&
          item.server == endpoint &&
          item.username == user.username) {
        matched = item;
        break;
      }
    }
    if (matched == null) {
      await discardSession();
      return null;
    }
    try {
      final result = await loginFromHistory(matched,
          displayServer: user.server, discover: matched.connectHost != null);
      if (result.requiresOtp) {
        await _clearSession();
      }
      return result;
    } catch (error) {
      if (_loginCancel.isCancelled) rethrow;
      if (isTransientNetworkError(error)) {
        rethrow;
      }
      await discardSession();
      rethrow;
    }
  }

  void _clearMemorySession() {
    setNasRoute('', null);
    _currentUser = null;
    _sessionId = null;
    _server = null;
    _source = null;
    _route = null;
  }

  Future<void> _clearLegacySession() async {
    for (final key in ['session_id', 'username', 'server']) {
      if (_prefs.containsKey(key)) await _prefs.remove(key);
    }
  }

  Future<void> _clearSession() async {
    await _clearLegacySession();
    await CryptoService.storage.delete(key: _sessionKey);
    if (_prefs.containsKey('lastActivity')) await _prefs.remove('lastActivity');
    _currentUser = null;
    _sessionId = null;
    _server = null;
    _source = null;
    _route = null;
  }

  Future<void> logout() async {
    final sid = _sessionId;
    final endpoint = _server;
    cancelOtp();
    try {
      await _clearSession();
    } catch (_) {
      nasTrust.endSession();
      _clearMemorySession();
      rethrow;
    } finally {
      _loginCancel = CancelToken();
      _probeCancel = null;
    }
    if (sid != null && endpoint != null) {
      try {
        await _api
            .logout(server: endpoint, sid: sid)
            .timeout(const Duration(seconds: 3));
      } catch (_) {
        // 即使 NAS 离线，本地会话也已清除。
      }
    }
    nasTrust.endSession();
    setNasRoute('', null);
  }
}
