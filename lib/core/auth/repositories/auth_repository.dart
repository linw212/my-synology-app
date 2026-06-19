import 'package:shared_preferences/shared_preferences.dart';

import '../../api/synology_api.dart';
import '../models/login_result.dart';
import '../models/user.dart';

class AuthRepository {
  final SynologyApi _api;
  final SharedPreferences _prefs;

  User? _currentUser;
  String? _sessionId;
  String? _server;
  String? _username;

  AuthRepository(this._api, this._prefs);

  User? get currentUser => _currentUser;
  String? get sessionId => _sessionId;

  Future<bool> isAuthenticated() async {
    _sessionId = _prefs.getString('session_id');
    if (_sessionId == null) return false;

    try {
      // 先尝试从本地存储读取用户信息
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
      
      // 如果没有保存的用户信息，调用 API 获取
      final userInfo = await _api.getFileInfo(sid: _sessionId!, server: savedServer);
      _currentUser = User(
        id: '1',
        username: userInfo['username'] ?? '',
        server: savedServer ?? '',
        isAdmin: userInfo['is_manager'] ?? false,
      );
      return true;
    } catch (e) {
      await logout();
      return false;
    }
  }

  Future<LoginResult> login({
    required String server,
    required String username,
    required String password,
  }) async {
    _server = server;
    _username = username;
    _prefs.setString('server', server);
    _prefs.setString('username', username);

    final result = await _api.login(
      server: server,
      username: username,
      password: password,
      session: 'FileStation',
    );

    if (result['sid'] != null) {
      _sessionId = result['sid'];
      _prefs.setString('session_id', _sessionId!);

      _currentUser = User(
        id: '1',
        username: username,
        server: server,
      );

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
  }) async {
    final result = await _api.verifyOtp(
      server: _server!,
      token: token,
      otp: otp,
      session: 'FileStation',
    );

    _sessionId = result['sid'];
    _prefs.setString('session_id', _sessionId!);
    _prefs.setString('username', _username!);
    _prefs.setString('server', _server!);

    _currentUser = User(
      id: '1',
      username: _username!,
      server: _server!,
    );

    return _currentUser!;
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
    await _prefs.remove('session_id');
    await _prefs.remove('username');
    await _prefs.remove('server');
  }
}
