import 'package:shared_preferences/shared_preferences.dart';
import '../models/login_history.dart';

class LoginHistoryRepository {
  static const String _historyKey = 'login_history';
  static const int _maxHistoryCount = 10;

  final SharedPreferences _prefs;

  LoginHistoryRepository(this._prefs);

  /// 获取所有登录历史
  List<LoginHistory> getHistory() {
    final List<String> historyJsonList = _prefs.getStringList(_historyKey) ?? [];
    return historyJsonList
        .map((json) => LoginHistory.fromJsonString(json))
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
    
    // 添加新记录到列表开头
    historyList.insert(0, history);
    
    // 限制历史记录数量
    if (historyList.length > _maxHistoryCount) {
      historyList.removeRange(_maxHistoryCount, historyList.length);
    }
    
    // 保存到 SharedPreferences
    final List<String> jsonList = historyList.map((h) => h.toJsonString()).toList();
    await _prefs.setStringList(_historyKey, jsonList);
  }

  /// 删除指定历史记录
  Future<void> removeHistory(LoginHistory history) async {
    final List<LoginHistory> historyList = getHistory();
    historyList.removeWhere(
      (item) => item.server == history.server && item.username == history.username,
    );
    
    final List<String> jsonList = historyList.map((h) => h.toJsonString()).toList();
    await _prefs.setStringList(_historyKey, jsonList);
  }

  /// 清空所有历史记录
  Future<void> clearHistory() async {
    await _prefs.remove(_historyKey);
  }
}
