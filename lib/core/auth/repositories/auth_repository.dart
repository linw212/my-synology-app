import 'package:injectable/injectable.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../api/synology_api.dart';
import '../models/login_result.dart';
import '../models/user.dart';

@injectable
class AuthRepository {
  final SynologyApi _api;
  final SharedPreferences _prefs;

  User? _currentUser;
  String? _sessionId;

  AuthRepository(this._api, this._prefs);

  User? get currentUser => _currentUser;
  String? get sessionId => _sessionId;

  Future<bool> isAuthenticated() async {
    _sessionId = _prefs.getString('session_id');
    if (_sessionId == null) return false;

    try {
      final userInfo = await _api.getFileInfo(sid: _sessionId!);
      _currentUser = User(
        id: '1',
        username: userInfo['username'] ?? '',
        server: _prefs.getString('server') ?? '',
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
    _prefs.setString('server', server);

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
        sessionId: result['sessionId'],
      );
    }

    throw Exception('登录失败');
  }

  Future<User> verifyOtp({
    required String sessionId,
    required String otp,
  }) async {
    final result = await _api.verifyOtp(
      sessionId: sessionId,
      otp: otp,
    );

    _sessionId = result['sid'];
    _prefs.setString('session_id', _sessionId!);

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
    await _prefs.remove('session_id');
  }
}
