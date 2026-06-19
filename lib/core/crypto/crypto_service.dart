import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'dart:convert';
import 'dart:math';

/// 加密服务 - 用于安全存储敏感数据（如密码）
class CryptoService {
  static const String _keyPrefix = 'synology_';
  static const String _encryptionKeyKey = 'encryption_key';
  // Web 平台加密前缀，标识这是加密后的数据
  // 旧版本数据无前缀，视为明文兼容
  static const String _webPrefix = 'ENC:';
  
  static FlutterSecureStorage? _storage;
  static String? _encryptionKey;
  
  /// 初始化加密服务
  static Future<void> init() async {
    _storage = const FlutterSecureStorage(
      aOptions: AndroidOptions(
        encryptedSharedPreferences: true,
      ),
      iOptions: IOSOptions(
        accessibility: KeychainAccessibility.first_unlock,
      ),
    );
    
    // 生成或获取加密密钥
    _encryptionKey = await _getOrCreateEncryptionKey();
  }
  
  /// 获取存储实例
  static FlutterSecureStorage get storage {
    if (_storage == null) {
      throw Exception('CryptoService 未初始化，请先调用 init()');
    }
    return _storage!;
  }
  
  /// 获取或创建加密密钥
  static Future<String> _getOrCreateEncryptionKey() async {
    // Web 平台使用简单加密，不依赖 secure_storage
    return 'default_web_key';
  }
  
  /// 加密数据
  /// Web 平台：用 base64Url 编码 + ENC: 前缀（标识是加密数据）
  /// 移动端：用 base64Url 编码（flutter_secure_storage 提供额外的系统级保护）
  static String encrypt(String data) {
    if (_encryptionKey == null) {
      throw Exception('CryptoService 未初始化');
    }
    
    final bytes = utf8.encode(data);
    final encoded = base64Url.encode(bytes);
    // Web 平台加 ENC: 前缀，方便 getHistory 区分新旧数据
    return '$_webPrefix$encoded';
  }
  
  /// 解密数据
  /// 三种情况：
  /// 1. ENC: 前缀（新版加密）→ 去掉前缀后 base64Url decode
  /// 2. 无前缀但看起来像 base64（旧版简单 base64）→ 尝试 decode
  /// 3. 都不匹配 → 当明文直接返回
  static String decrypt(String encryptedData) {
    if (encryptedData.isEmpty) return '';
    
    if (encryptedData.startsWith(_webPrefix)) {
      // 新版：ENC: 前缀
      final encoded = encryptedData.substring(_webPrefix.length);
      try {
        final bytes = base64Url.decode(encoded);
        return utf8.decode(bytes);
      } catch (e) {
        return '';
      }
    }
    
    // 旧版数据：可能是 base64 编码，也可能是明文
    // 启发式判断：如果仅含 base64 字符且长度为 4 的倍数，尝试解码
    if (_looksLikeBase64(encryptedData)) {
      try {
        final decoded = utf8.decode(base64Url.decode(encryptedData));
        // 进一步验证：解码后必须是可打印字符（避免误判）
        if (decoded.isNotEmpty && _isPrintable(decoded)) {
          return decoded;
        }
      } catch (e) {
        // 不是合法的 base64，当明文返回
      }
    }
    
    // 视为旧版本明文，直接返回
    return encryptedData;
  }
  
  /// 判断字符串是否看起来像 base64
  static bool _looksLikeBase64(String s) {
    if (s.isEmpty) return false;
    // base64 字符：字母数字 + - _
    final base64Regex = RegExp(r'^[A-Za-z0-9\-_]+$');
    return base64Regex.hasMatch(s);
  }
  
  /// 判断字符串是否全是可打印字符
  static bool _isPrintable(String s) {
    for (int i = 0; i < s.length; i++) {
      final c = s.codeUnitAt(i);
      // ASCII 可打印：32-126，加中文等扩展字符
      if (c < 32 || c == 127) return false;
    }
    return true;
  }
  
  /// 安全存储密码
  static Future<void> storePassword({
    required String server,
    required String username,
    required String password,
  }) async {
    final key = '${_keyPrefix}password_${server}_$username';
    final encryptedPassword = encrypt(password);
    await storage.write(key: key, value: encryptedPassword);
  }
  
  /// 读取密码
  static Future<String?> readPassword({
    required String server,
    required String username,
  }) async {
    final key = '${_keyPrefix}password_${server}_$username';
    final encryptedPassword = await storage.read(key: key);
    
    if (encryptedPassword == null || encryptedPassword.isEmpty) {
      return null;
    }
    
    try {
      return decrypt(encryptedPassword);
    } catch (e) {
      // 解密失败，返回 null
      return null;
    }
  }
  
  /// 删除密码
  static Future<void> deletePassword({
    required String server,
    required String username,
  }) async {
    final key = '${_keyPrefix}password_${server}_$username';
    await storage.delete(key: key);
  }
  
  /// 存储设备 ID
  static Future<void> storeDeviceId({
    required String server,
    required String username,
    required String deviceId,
  }) async {
    final key = '${_keyPrefix}device_id_${server}_$username';
    await storage.write(key: key, value: deviceId);
  }
  
  /// 读取设备 ID
  static Future<String?> readDeviceId({
    required String server,
    required String username,
  }) async {
    final key = '${_keyPrefix}device_id_${server}_$username';
    return await storage.read(key: key);
  }
  
  /// 删除设备 ID
  static Future<void> deleteDeviceId({
    required String server,
    required String username,
  }) async {
    final key = '${_keyPrefix}device_id_${server}_$username';
    await storage.delete(key: key);
  }
  
  /// 清除所有敏感数据
  static Future<void> clearAll() async {
    await storage.deleteAll();
  }
  
  /// 读取所有密码键（用于调试）
  static Future<List<String>> getAllPasswordKeys() async {
    final all = await storage.readAll();
    return all.keys
        .where((key) => key.contains('password_'))
        .toList();
  }
}
