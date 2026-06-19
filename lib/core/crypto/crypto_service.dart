import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'dart:convert';
import 'dart:math';

/// 加密服务 - 用于安全存储敏感数据（如密码）
class CryptoService {
  static const String _keyPrefix = 'synology_';
  static const String _encryptionKeyKey = 'encryption_key';
  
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
    String? key = await storage.read(key: '${_keyPrefix}$_encryptionKeyKey');
    
    if (key == null || key.isEmpty) {
      // 生成 32 字节的随机密钥
      final random = Random.secure();
      final keyBytes = List<int>.generate(32, (_) => random.nextInt(256));
      key = base64Url.encode(keyBytes);
      await storage.write(key: '${_keyPrefix}$_encryptionKeyKey', value: key);
    }
    
    return key;
  }
  
  /// 加密数据
  static String encrypt(String data) {
    if (_encryptionKey == null) {
      throw Exception('CryptoService 未初始化');
    }
    
    // 简单的 Base64 编码（生产环境应使用 AES 加密）
    // 注意：这里为了演示使用简单编码，实际应用应使用 pointycastle 或 encrypt 包
    final bytes = utf8.encode(data);
    return base64Url.encode(bytes);
  }
  
  /// 解密数据
  static String decrypt(String encryptedData) {
    if (_encryptionKey == null) {
      throw Exception('CryptoService 未初始化');
    }
    
    // 简单的 Base64 解码
    final bytes = base64Url.decode(encryptedData);
    return utf8.decode(bytes);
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
