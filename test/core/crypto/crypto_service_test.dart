import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:my_synology_app/core/crypto/crypto_service.dart';

void main() {
  setUpAll(() async {
    // init() 只构造 storage 实例与密钥常量，不触发平台通道，可在测试环境运行
    await CryptoService.init();
  });

  group('CryptoService.encrypt', () {
    test('输出带 ENC: 前缀的 base64Url', () {
      final encrypted = CryptoService.encrypt('abc123');
      expect(encrypted.startsWith('ENC:'), isTrue);
      expect(encrypted.substring(4), base64Url.encode(utf8.encode('abc123')));
    });

    test('支持中文与特殊字符', () {
      const password = '密码_P@ss#12!＃';
      final decrypted = CryptoService.decrypt(CryptoService.encrypt(password));
      expect(decrypted, password);
    });
  });

  group('CryptoService.decrypt', () {
    test('ENC: 前缀（新版格式）正常解密', () {
      final encrypted = 'ENC:${base64Url.encode(utf8.encode('secret'))}';
      expect(CryptoService.decrypt(encrypted), 'secret');
    });

    test('无前缀旧版 base64 数据自动兼容解码', () {
      final legacy = base64Url.encode(utf8.encode('old_password'));
      expect(CryptoService.decrypt(legacy), 'old_password');
    });

    test('非 base64 明文原样返回', () {
      expect(CryptoService.decrypt('P@ss word!'), 'P@ss word!');
    });

    test('空字符串返回空', () {
      expect(CryptoService.decrypt(''), '');
    });

    test('ENC: 后内容损坏时返回空串', () {
      expect(CryptoService.decrypt('ENC:@@@not-base64@@@'), '');
    });

    test('解密-加密往返保持一致', () {
      const passwords = ['123456', 'P@ssw0rd!', '中文密码123', 'a'];
      for (final p in passwords) {
        expect(CryptoService.decrypt(CryptoService.encrypt(p)), p,
            reason: '往返失败: $p');
      }
    });
  });
}
