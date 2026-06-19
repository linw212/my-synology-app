import 'package:shared_preferences/shared_preferences.dart';
import '../models/login_history.dart';
import '../../crypto/crypto_service.dart';

class LoginHistoryRepository {
  static const String _historyKey = 'login_history';
  static const int _maxHistoryCount = 10;

  final SharedPreferences _prefs;

  LoginHistoryRepository(this._prefs);

  /// 获取所有登录历史
  List<LoginHistory> getHistory() {
    final List<String> historyJsonList = _prefs.getStringList(_historyKey) ?? [];
    return historyJsonList
        .map((json) {
          final history = LoginHistory.fromJsonString(json);
          // 解密密码（如果存在）
          return history;
        })
        .toList()
      ..sort((a, b) => b.loginTime.compareTo(a.loginTime));
  }

  /// 添加登录历史
  Future<void> addHistory(LoginHistory history) async {
    final List<LoginHistory> historyList = getHistory();
    
    // 检查是否已存在相同服务器和账号的记录
    historyList.removeWhere(
      (item) => item.server == history.server && item.username == history.username,
    );
    
    // 加密密码后存储
    final encryptedHistory = history.copyWith(
      password: history.password.isNotEmpty
          ? CryptoService.encrypt(history.password)
          : '',
    );
    
    // 添加新记录到列表开头
    historyList.insert(0, encryptedHistory);
    
    // 限制历史记录数量
    if (historyList.length > _maxHistoryCount) {
      historyList.removeRange(_maxHistoryCount, historyList.length);
    }
    
    // 保存到 SharedPreferences
    final List<String> jsonList = historyList.map((h) => h.toJsonString()).toList();
    await _prefs.setStringList(_historyKey, jsonList);
    
    // 单独存储密码到安全存储（可选，双重保险）
    if (history.password.isNotEmpty) {
      await CryptoService.storePassword(
        server: history.server,
        username: history.username,
        password: history.password,
      );
    }
  }

  /// 删除指定历史记录
  Future<void> removeHistory(LoginHistory history) async {
    final List<LoginHistory> historyList = getHistory();
    historyList.removeWhere(
      (item) => item.server == history.server && item.username == history.username,
    );
    
    final List<String> jsonList = historyList.map((h) => h.toJsonString()).toList();
    await _prefs.setStringList(_historyKey, jsonList);
    
    // 同时删除安全存储的密码
    await CryptoService.deletePassword(
      server: history.server,
      username: history.username,
    );
  }

  /// 清空所有历史记录
  Future<void> clearHistory() async {
    await _prefs.remove(_historyKey);
    // 清除所有安全存储的密码
    await CryptoService.clearAll();
  }
  
  /// 获取解密后的密码
  Future<String> getDecryptedPassword(LoginHistory history) async {
    // 首先尝试从安全存储读取
    final securePassword = await CryptoService.readPassword(
      server: history.server,
      username: history.username,
    );
    
    if (securePassword != null && securePassword.isNotEmpty) {
      return securePassword;
    }
    
    // 如果安全存储没有，尝试从历史记录中解密
    if (history.password.isNotEmpty) {
      try {
        return CryptoService.decrypt(history.password);
      } catch (e) {
        // 解密失败，返回空
        return '';
      }
    }
    
    return '';
  }
}
