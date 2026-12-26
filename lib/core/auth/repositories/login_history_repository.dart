import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../../api/synology_api.dart';
import '../../crypto/crypto_service.dart';
import '../models/login_history.dart';

class LoginHistoryRepository {
  static const _historyKey = 'synology_login_history';
  static const _legacyKey = 'login_history';
  static const _maxHistoryCount = 10;

  final SharedPreferences _prefs;

  LoginHistoryRepository(this._prefs);

  Future<void> migrateLegacyHistory() async {
    if (_prefs.containsKey(_legacyKey)) await getHistory();
  }

  // 旧版本保存的是展示地址，useHttps 对不带协议的地址并不可靠。
  // 和旧版 API 保持一致，缺省使用 HTTPS。
  Future<List<LoginHistory>> getHistory() async {
    final saved = await CryptoService.storage.read(key: _historyKey);
    if (saved != null) {
      final items = (jsonDecode(saved) as List)
          .map((item) => LoginHistory.fromJson(item))
          .toList();
      if (_prefs.containsKey(_legacyKey)) await _prefs.remove(_legacyKey);
      return items;
    }

    final legacy = _prefs.getStringList(_legacyKey);
    if (legacy == null) return [];
    final items = <LoginHistory>[];
    for (final raw in legacy) {
      try {
        final item = LoginHistory.fromJsonString(raw);
        final server = SynologyApi.normalizeServer(item.server);
        final password = CryptoService.decrypt(item.password);
        if (password.isEmpty || item.username.isEmpty) continue;
        items.add(item.copyWith(
          server: server,
          useHttps: server.startsWith('https://'),
          password: password,
        ));
      } on FormatException {
        // 跳过损坏的 JSON、时间或地址，其他账号仍可迁移。
      } on TypeError {
        // 部分旧记录字段类型不符合当前模型。
      }
    }
    items.sort((a, b) => b.loginTime.compareTo(a.loginTime));

    // 仅在安全存储写入成功后清除旧数据。新记录无需再进行 Base64 编码。
    await _save(items);
    await _prefs.remove(_legacyKey);
    return items;
  }

  Future<void> _save(List<LoginHistory> items) =>
      CryptoService.storage.write(key: _historyKey, value: jsonEncode(items));

  Future<void> addHistory(LoginHistory history) async {
    final items = await getHistory();
    items.removeWhere(
        (h) => h.server == history.server && h.username == history.username);
    items.insert(0, history);
    await _save(items.take(_maxHistoryCount).toList());
  }

  Future<void> removeHistory(LoginHistory history) => removeMany([history]);

  Future<void> removeMany(Iterable<LoginHistory> selected) async {
    final keys = selected.map((h) => (h.server, h.username)).toSet();
    final items = await getHistory();
    final count = items.length;
    items.removeWhere((h) => keys.contains((h.server, h.username)));
    if (items.length == count) return;
    if (items.isEmpty) return clearHistory();
    await _save(items);
  }

  // 迁移时仅携带地址和用户名。地址变化后必须重新输入密码并验证设备。
  static String exportAccounts(Iterable<LoginHistory> items) => jsonEncode([
        for (final item in items)
          {'server': item.server, 'username': item.username}
      ]);

  static LoginHistory _addressOnly(String server, String username) {
    final endpoint = SynologyApi.normalizeServer(server);
    if (username.trim().isEmpty ||
        username.length > 256 ||
        RegExp(r'[\x00-\x1F\x7F]').hasMatch(username)) {
      throw const FormatException('用户名无效');
    }
    return LoginHistory(
        server: endpoint,
        username: username.trim(),
        password: '',
        useHttps: endpoint.startsWith('https://'),
        loginTime: DateTime.now());
  }

  static List<LoginHistory> parseAccounts(String text) {
    if (text.length > 65536) throw const FormatException('导入内容过长');
    final data = jsonDecode(text);
    if (data is! List || data.isEmpty || data.length > _maxHistoryCount) {
      throw const FormatException('请导入 1 至 10 条记录');
    }
    return data.map((entry) {
      if (entry is! Map ||
          entry['server'] is! String ||
          entry['username'] is! String) {
        throw const FormatException('记录缺少地址或用户名');
      }
      return _addressOnly(entry['server'], entry['username']);
    }).toList();
  }

  Future<int> importAccounts(List<LoginHistory> accounts) async {
    final items = await getHistory();
    final before = items.length;
    final keys = items.map((h) => (h.server, h.username)).toSet();
    for (final entry in accounts) {
      final item = _addressOnly(entry.server, entry.username);
      if (keys.add((item.server, item.username))) items.add(item);
    }
    if (items.length > _maxHistoryCount) {
      throw const FormatException('最多保存 10 条记录，请先删除部分账号');
    }
    if (items.length > before) await _save(items);
    return items.length - before;
  }

  Future<void> editServer(LoginHistory history, String server) async {
    final updated = _addressOnly(server, history.username);
    if (updated.server == history.server) return;
    final items = await getHistory();
    final index = items.indexWhere(
        (h) => h.username == history.username && h.server == history.server);
    if (index < 0) throw const FormatException('账号已被删除');
    if (items.any(
        (h) => h.username == history.username && h.server == updated.server)) {
      throw const FormatException('该地址已有相同账号');
    }
    items[index] = updated;
    await _save(items);
  }

  Future<void> clearHistory() async {
    await _prefs.remove(_legacyKey);
    await CryptoService.storage.delete(key: _historyKey);
  }
}
