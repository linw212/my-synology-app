@TestOn('vm')
library;

import 'dart:convert';
import 'dart:io';
import 'package:crypto/crypto.dart';
import 'package:dio/dio.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:my_synology_app/core/api/json_transformer.dart';
import 'package:my_synology_app/core/api/nas_address.dart';
import 'package:my_synology_app/core/api/nas_connection.dart';
import 'package:my_synology_app/core/api/nas_transport_io.dart';
import 'package:my_synology_app/core/api/synology_api.dart';
import 'package:my_synology_app/core/auth/repositories/auth_repository.dart';
import 'package:my_synology_app/core/auth/repositories/login_history_repository.dart';
import 'package:my_synology_app/core/crypto/crypto_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  test('本地 HTTPS 登录、会话恢复与刷新，证书名错误时不发出任何 HTTP 请求', () async {
    // 证书仅存在于本测试的临时目录，信任范围限定在当前测试隔离区。
    final dir = await Directory.systemTemp.createTemp('nas-route-');
    addTearDown(() => dir.delete(recursive: true));
    final key = '${dir.path}/key.pem';
    final cert = '${dir.path}/cert.pem';
    try {
      await File('${dir.path}/server.ext').writeAsString(
          'subjectAltName=DNS:nas.test,DNS:localhost\nextendedKeyUsage=serverAuth\nbasicConstraints=CA:FALSE\n');
      for (final args in [
        'req -x509 -newkey rsa:2048 -nodes -days 1 -keyout ca.key -out ca.pem -subj /CN=TestCA -addext basicConstraints=critical,CA:TRUE',
        'req -new -newkey rsa:2048 -nodes -keyout key.pem -out server.csr -subj /CN=nas.test',
        'x509 -req -in server.csr -CA ca.pem -CAkey ca.key -CAcreateserial -days 1 -extfile server.ext -out cert.pem'
      ]) {
        final result = await Process.run('openssl', args.split(' '),
            workingDirectory: dir.path);
        if (result.exitCode != 0 &&
            result.stderr.toString().contains('addext')) {
          markTestSkipped('需要支持 req -addext 的 OpenSSL');
          return;
        }
        expect(result.exitCode, 0, reason: result.stderr.toString());
      }
    } on ProcessException {
      markTestSkipped('需要安装 OpenSSL');
      return;
    }
    final context = SecurityContext()
      ..useCertificateChain(cert)
      ..usePrivateKey(key);
    final server =
        await HttpServer.bindSecure(InternetAddress.loopbackIPv4, 0, context);
    addTearDown(() => server.close(force: true));
    final seen = <String>[];
    server.listen((request) async {
      seen.add(request.uri.path);
      expect(request.headers.host, 'nas.test');
      expect(request.uri.query, isNot(contains('passwd')));
      final query = request.uri.path == '/webapi/query.cgi';
      if (!query) {
        final form =
            Uri.splitQueryString(await utf8.decoder.bind(request).join());
        if (form['method'] == 'info') {
          expect(form['_sid'], 'mock-session');
          expect(form.containsKey('passwd'), isFalse);
        } else {
          expect(form['method'], 'login');
          expect(form['passwd'], 'local-test-only');
        }
      }
      request.response.headers.contentType = ContentType.json;
      request.response.write(jsonEncode({
        'success': true,
        'data': query
            ? {
                'SYNO.API.Auth': {'path': 'entry.cgi'}
              }
            : {'sid': 'mock-session'}
      }));
      await request.response.close();
    });
    SecurityContext.defaultContext.setTrustedCertificates('${dir.path}/ca.pem');
    FlutterSecureStorage.setMockInitialValues({});
    SharedPreferences.setMockInitialValues({});
    await CryptoService.init();
    final prefs = await SharedPreferences.getInstance();
    AuthRepository createRepository() {
      final dio = createApiDio();
      addTearDown(() => dio.close(force: true));
      return AuthRepository(SynologyApi(dio), prefs);
    }

    addTearDown(() => setNasRoute('', null));
    final repo = createRepository();
    Future<void> login(String name) async {
      final address =
          NasAddress.parse('127.0.0.1:${server.port}', tlsName: name);
      await repo.login(
          server: address.server,
          connectHost: address.connectHost,
          username: 'local-test',
          password: 'local-test-only',
          discover: true);
    }

    await expectLater(
        login('wrong.test'),
        throwsA(isA<DioException>()
            .having(connectionError, '证书校验', contains('证书'))));
    expect(seen, isEmpty);
    await login('nas.test');
    expect(repo.sessionId, 'mock-session');
    expect(
        (await LoginHistoryRepository(prefs).getHistory()).single.connectHost,
        '127.0.0.1');
    setNasRoute('', null);
    final restored = createRepository();
    expect(await restored.isAuthenticated(), isTrue);
    await restored.refreshSession();
    expect(restored.sessionId, 'mock-session');
    expect(seen, [
      '/webapi/query.cgi',
      '/webapi/entry.cgi',
      '/webapi/entry.cgi',
      '/webapi/query.cgi',
      '/webapi/entry.cgi'
    ]);
    final remote = Uri.parse('https://localhost:${server.port}');
    final local = remote.replace(host: '127.0.0.1');
    final socket = await connectNasSocket(remote, '127.0.0.2', fallback: true);
    final digest = sha256.convert(socket.peerCertificate!.der).toString();
    socket.destroy();
    final pinned = await connectNasSocket(local, local.host, pin: digest);
    pinned.destroy();
    for (final address in [local, remote]) {
      await expectLater(connectNasSocket(address, local.host, pin: '00' * 32),
          throwsA(isA<HandshakeException>()));
    }
    expect(seen, hasLength(5));
  });
}
