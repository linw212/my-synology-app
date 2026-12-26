import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:my_synology_app/core/api/json_transformer.dart';
import 'package:my_synology_app/core/api/nas_address.dart';
import 'package:my_synology_app/core/api/nas_connection.dart';
import 'package:my_synology_app/core/api/nas_transport.dart';
import 'package:my_synology_app/core/api/synology_api.dart';

void main() {
  const server = String.fromEnvironment('TEST_NAS_ADDRESS');
  const name = String.fromEnvironment('TEST_TLS_NAME');
  test('只读连接检查，不发送账号密码', () async {
    final dio = createApiDio();
    final api = SynologyApi(dio);
    final address = NasAddress.parse(server, tlsName: name);
    setNasRoute(address.server, address.connectHost);
    try {
      final target = await api.prepareConnection(address.server);
      expect(target, startsWith('https://'));
    } on DioException catch (e) {
      fail(connectionError(e));
    } finally {
      dio.close(force: true);
      setNasRoute('', null);
    }
  }, skip: server.isEmpty ? '需要显式指定 TEST_NAS_ADDRESS' : false);
}
