import 'package:shared_preferences/shared_preferences.dart';
import '../models/login_history.dart';
import '../../crypto/crypto_service.dart';

class LoginHistoryRepository {
  static const String _historyKey = 'login_history';
  static const int _maxHistoryCount = 10;

  final SharedPreferences _prefs;

  LoginHistoryRepository(this._prefs);

  /// 读取底层原始记录（保持已加密态，避免写回时意外把旧记录落盘为明文）
  List<LoginHistory> _getRawHistory() {
    final List<String> historyJsonList = _prefs.getStringList(_historyKey) ?? [];
    return historyJsonList
        .map((json) => LoginHistory.fromJsonString(json))
        .toList()
      ..sort((a, b) => b.loginTime.compareTo(a.loginTime));
  }

  /// 确保记录中的密码为加密态
  LoginHistory _ensureEncrypted(LoginHistory item) {
    if (item.password.isEmpty || item.password.startsWith('ENC:')) {
      return item;
    }
    return item.copyWith(password: CryptoService.encrypt(item.password));
  }

  /// 获取所有登录历史（返回已解密密码的副本，供业务层使用）
  List<LoginHistory> getHistory() {
    return _getRawHistory().map((history) {
      if (history.password.isNotEmpty) {
        try {
          final decrypted = CryptoService.decrypt(history.password);
          return history.copyWith(password: decrypted);
        } catch (e) {
          return history;
        }
      }
      return history;
    }).toList();
  }

  /// 添加登录历史
  Future<void> addHistory(LoginHistory history) async {
    // 读取原始加密记录，并顺带迁移历史遗留的明文记录为加密态
    final List<LoginHistory> historyList =
        _getRawHistory().map(_ensureEncrypted).toList();

    // 检查是否已存在相同服务器和账号的记录
    historyList.removeWhere(
      (item) =>
          item.server == history.server && item.username == history.username,
    );

    // 加密新记录的密码后插入开头
    final encryptedHistory = _ensureEncrypted(history);
    historyList.insert(0, encryptedHistory);

    // 限制历史记录数量
    if (historyList.length > _maxHistoryCount) {
      historyList.removeRange(_maxHistoryCount, historyList.length);
    }

    // 保存到 SharedPreferences
    final List<String> jsonList =
        historyList.map((h) => h.toJsonString()).toList();
    await _prefs.setStringList(_historyKey, jsonList);
  }

  /// 删除指定历史记录
  Future<void> removeHistory(LoginHistory history) async {
    final List<LoginHistory> historyList =
        _getRawHistory().map(_ensureEncrypted).toList();
    historyList.removeWhere(
      (item) =>
          item.server == history.server && item.username == history.username,
    );

    final List<String> jsonList =
        historyList.map((h) => h.toJsonString()).toList();
    await _prefs.setStringList(_historyKey, jsonList);
  }

  /// 清空所有历史记录
  Future<void> clearHistory() async {
    await _prefs.remove(_historyKey);
  }

  /// 获取解密后的密码（密码已经在 getHistory 时解密了）
  Future<String> getDecryptedPassword(LoginHistory history) async {
    if (history.password.startsWith('ENC:')) {
      return CryptoService.decrypt(history.password);
    }
    return history.password;
  }
}
