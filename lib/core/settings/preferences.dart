import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:shared_preferences/shared_preferences.dart';

class AppPreferences extends Cubit<int> {
  final SharedPreferences _prefs;
  final void Function(int)? onTimeout;
  AppPreferences(this._prefs, {this.onTimeout}) : super(0) {
    onTimeout?.call(timeout);
  }
  int get timeout => _prefs.getInt('timeout') ?? 30;
  Future<void> setTimeout(int seconds) async {
    await _prefs.setInt('timeout', seconds);
    onTimeout?.call(seconds);
    if (!isClosed) emit(state + 1);
  }

  int get idleMinutes => _prefs.getInt('idleMinutes') ?? 0;
  bool get biometrics => enabled('biometrics');
  bool enabled(String key) => _prefs.getBool(key) ?? false;
  String get language => _prefs.getString('language') ?? 'zh';
  Future<void> toggle(String key, bool value) async {
    await _prefs.setBool(key, value);
    if (!isClosed) emit(state + 1);
  }

  void touched(DateTime time) {
    if (idleMinutes <= 0) return;
    final previous = _prefs.getInt('lastActivity') ?? 0;
    // 限制持久化频率，拖动和滚动时不逐帧写入。
    if (time.millisecondsSinceEpoch - previous >= 5000) {
      _prefs.setInt('lastActivity', time.millisecondsSinceEpoch);
    }
  }

  Future<void> setIdle(int minutes) async {
    if (minutes > 0) {
      await _prefs.setInt(
          'lastActivity', DateTime.now().millisecondsSinceEpoch);
    }
    await _prefs.setInt('idleMinutes', minutes);
    if (!isClosed) emit(state + 1);
  }

  Future<void> setLanguage(String value) async {
    await _prefs.setString('language', value);
    if (!isClosed) emit(state + 1);
  }
}
