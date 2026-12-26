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

  /// 只从本地恢复候选会话，验证完成前不进入主界面。
  Future<bool> isAuthenticated() async {
    try {
      if (!await _restoreLocal()) return false;
      await verifySession();
      return true;
    } catch (_) {
      await discardSession();
      rethrow;
    }
  }

  Future<void> verifySession() async {
    final cancel = CancelToken();
    await _api
        .checkSession(_server!, _sessionId!, cancel)
        .timeout(const Duration(seconds: 10), onTimeout: () {
      cancel.cancel();
      throw TimeoutException('检查登录超时');
    });
  }

  // 已断线时不再向旧地址发送 logout 或尝试密码登录。
  Future<void> discardSession() async {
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
    await CryptoService.storage.write(
      key: _sessionKey,
      value: jsonEncode({
        'sid': sid,
        'source': source ?? server,
        if (route != null) 'connectHost': route,
        'server': server,
        'username': username,
        'display': display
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
        return _api.login(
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
    if (sid.isEmpty) throw const NasNotice('未收到有效会话');
    if (remember) {
      await _historyRepository.addHistory(history);
      await _saveSession(sid, target, history.username, display,
          source: history.server, route: history.connectHost);
    } else {
      // 临时登录不留下可恢复的会话，也不复用该账号此前保存的密码。
      await _clearSession();
      await _historyRepository.removeHistory(history);
    }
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

  /// 先废弃过期的 SID，避免重启后反复恢复。需要 OTP 时保留挑战供界面继续。
  Future<LoginResult?> refreshSession() async {
    final endpoint = _source ?? _server;
    final user = _currentUser;
    await _clearSession();
    if (user == null || endpoint == null) return null;
    final histories = await _historyRepository.getHistory();
    for (final item in histories) {
      if (item.password.isNotEmpty &&
          item.server == endpoint &&
          item.username == user.username) {
        return loginFromHistory(item,
            displayServer: user.server, discover: item.connectHost != null);
      }
    }
    return null;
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
    await _clearSession();
    if (sid != null && endpoint != null) {
      try {
        await _api.logout(server: endpoint, sid: sid);
      } catch (_) {
        // 即使 NAS 离线，本地会话也已清除。
      }
    }
    setNasRoute('', null);
  }
}
