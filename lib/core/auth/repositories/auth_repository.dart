import 'package:shared_preferences/shared_preferences.dart';

import '../../api/synology_api.dart';
import '../../utils/safe_log.dart';
import '../models/login_history.dart';
import '../models/login_result.dart';
import '../models/user.dart';
import 'login_history_repository.dart';

class AuthRepository {
  final SynologyApi _api;
  final SharedPreferences _prefs;
  final LoginHistoryRepository _historyRepository;

  User? _currentUser;
  String? _sessionId;
  String? _server; // API 调用用的完整 URL（含协议端口）
  String? _displayServer; // 展示用 URL（用户原始输入）
  String? _username;
  String? _password; // 保存最近一次登录密码（用于 OTP 验证）

  AuthRepository(this._api, this._prefs)
      : _historyRepository = LoginHistoryRepository(_prefs);

  User? get currentUser => _currentUser;
  String? get sessionId => _sessionId;
  String? get server => _server;

  Future<bool> isAuthenticated() async {
    _sessionId = _prefs.getString('session_id');
    if (_sessionId == null) return false;

    try {
      final savedUsername = _prefs.getString('username');
      final savedServer = _prefs.getString('server');
      _server = savedServer;
      _username = savedUsername;

      if (savedUsername != null && savedServer != null) {
        _currentUser = User(
          id: '1',
          username: savedUsername,
          server: savedServer,
          isAdmin: false,
        );
        return true;
      }
      return false;
    } catch (e) {
      await logout();
      return false;
    }
  }

  /// 使用 device_token 跳过 OTP 直接登录
  /// 失败时抛出 DEVICE_TOKEN_INVALID 异常，需要 fallback 到账号密码登录
  Future<LoginResult> loginByDevice(LoginHistory history) async {
    if (!history.isTrustedDevice) {
      throw Exception('设备未信任，需要先通过 OTP 验证');
    }
    
    // 解密密码
    final decryptedPassword = await _historyRepository.getDecryptedPassword(history);
    if (decryptedPassword.isEmpty) {
      throw Exception('历史记录中没有密码，请重新输入');
    }

    // 先把账号密码/服务器信息设置到 api 内部，
    // 这样如果 device_id 失效、需要走 OTP，verifyOtp 也能拿到这些值
    _server = history.server;
    _displayServer = history.server;
    _username = history.username;
    _password = decryptedPassword;

    final result = await _api.loginByDevice(
      server: history.server,
      account: history.username,
      password: decryptedPassword,
      deviceId: history.deviceId!,
      deviceToken: history.deviceToken!,
      session: 'webui',
    );

    _sessionId = result['sid'];
    _prefs.setString('session_id', _sessionId!);
    _prefs.setString('username', _username!);
    _prefs.setString('server', _displayServer!);

    _currentUser = User(
      id: '1',
      username: _username!,
      server: _displayServer!,
    );

    // 更新历史记录的登录时间（保留 device_token）
    final updated = history.copyWith(loginTime: DateTime.now());
    await _historyRepository.addHistory(updated);

    return LoginResult(
      requiresOtp: false,
      user: _currentUser,
    );
  }

  Future<LoginResult> login({
    required String server,
    required String username,
    required String password,
    String? displayServer,
  }) async {
    _server = server;
    _displayServer = displayServer ?? server;
    _username = username;
    _password = password;
    _prefs.setString('server', _displayServer!);
    _prefs.setString('username', username);

    final result = await _api.login(
      server: server,
      username: username,
      password: password,
      session: 'webui',
    );

    if (result['sid'] != null) {
      _sessionId = result['sid'];
      _prefs.setString('session_id', _sessionId!);

      _currentUser = User(
        id: '1',
        username: username,
        server: _displayServer!,
      );

      // 不带 OTP 的成功登录也要保存到历史（无 device_token）
      await _historyRepository.addHistory(LoginHistory(
        server: _displayServer!,
        username: username,
        password: password,
        useHttps: _displayServer!.startsWith('https://'),
        loginTime: DateTime.now(),
      ));

      return LoginResult(
        requiresOtp: false,
        user: _currentUser,
      );
    }

    if (result['requiresOtp'] == true) {
      return LoginResult(
        requiresOtp: true,
        token: result['token'],
        otpTypes: result['otpTypes'],
      );
    }

    throw Exception('登录失败');
  }

  Future<User> verifyOtp({
    required String token,
    required String otp,
    bool trustDevice = true,
  }) async {
    // device_name 用浏览器/客户端标识
    const deviceName = 'MySynologyApp';

    final result = await _api.verifyOtp(
      server: _server!,
      token: token,
      otp: otp,
      session: 'webui',
      deviceName: deviceName,
      enableDeviceToken: trustDevice,
    );

    _sessionId = result['sid'];
    _prefs.setString('session_id', _sessionId!);
    _prefs.setString('username', _username!);
    _prefs.setString('server', _displayServer ?? _server!);

    // 始终保存到历史记录（device_token 是可选的"信任设备"机制）
    final did = result['did'] as String?;
    final deviceToken = result['device_token'] as String?;
    final history = LoginHistory(
      server: _displayServer ?? _server!,
      username: _username!,
      password: _password ?? '',
      useHttps: (_displayServer ?? _server)!.startsWith('https://'),
      loginTime: DateTime.now(),
      deviceId: did,
      deviceToken: deviceToken,
      deviceName: deviceName,
    );
    await _historyRepository.addHistory(history);

    _currentUser = User(
      id: '1',
      username: _username!,
      server: _displayServer ?? _server!,
    );

    return _currentUser!;
  }

  Future<void> saveHistory({
    required bool rememberPassword,
    String? deviceId,
    String? deviceToken,
    String? deviceName,
  }) async {
    if (!rememberPassword) return;
    if (_server == null || _username == null) return;

    final existing = _historyRepository.getHistory().firstWhere(
          (h) => h.server == _server && h.username == _username,
          orElse: () => LoginHistory(
            server: _server!,
            username: _username!,
            password: _password ?? '',
            useHttps: _server!.startsWith('https://'),
            loginTime: DateTime.now(),
          ),
        );

    final updated = existing.copyWith(
      server: _server,
      username: _username,
      password: _password ?? existing.password,
      useHttps: _server!.startsWith('https://'),
      loginTime: DateTime.now(),
      deviceId: deviceId ?? existing.deviceId,
      deviceToken: deviceToken ?? existing.deviceToken,
      deviceName: deviceName ?? existing.deviceName,
    );

    await _historyRepository.addHistory(updated);
  }

  /// 静默重登录（SID 过期时调用）
  /// 优先用 device_token，失败再用存储的密码
  /// 成功返回 true，失败返回 false（需要用户手动登录）
  Future<bool> refreshSession() async {
    if (_server == null || _username == null) return false;

    // 找到匹配的历史记录
    final histories = _historyRepository.getHistory();
    LoginHistory? match;
    try {
      match = histories.firstWhere(
        (h) => h.server == _server && h.username == _username,
      );
    } catch (_) {
      match = null;
    }

    // 方案1: 用 device_token 登录（跳过 OTP）
    if (match != null && match.isTrustedDevice) {
      try {
        final result = await loginByDevice(match);
        if (result.user != null) return true;
      } catch (e) {
        SafeLog.debug('[AuthRepo] device_token 重登录失败: $e');
      }
    }

    // 方案2: 用存储的密码登录
    final password = match?.password ?? _password;
    if (password != null && password.isNotEmpty) {
      try {
        final result = await login(
          server: _server!,
          username: _username!,
          password: password,
          displayServer: _displayServer,
        );
        if (!result.requiresOtp && result.user != null) return true;
      } catch (e) {
        SafeLog.debug('[AuthRepo] 密码重登录失败: $e');
      }
    }

    return false;
  }

  Future<void> logout() async {
    if (_sessionId != null) {
      try {
        await _api.logout(sid: _sessionId!);
      } catch (e) {
        // 忽略登出错误
      }
    }

    _currentUser = null;
    _sessionId = null;
    _server = null;
    _username = null;
    _password = null;
    // 注意：不要清空 device_token，用户可能想保留信任设备
    await _prefs.remove('session_id');
  }
}
