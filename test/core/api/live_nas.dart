import 'package:flutter_test/flutter_test.dart';
import 'package:my_synology_app/core/api/json_transformer.dart';
import 'package:my_synology_app/core/api/synology_api.dart';

/// 只有显式开启的集成测试才能连接 NAS，默认测试不读取本机凭据。
const runNasTests = bool.fromEnvironment('RUN_NAS_TESTS');
const nasServer = String.fromEnvironment('DSM_DOMAIN');

Future<String> loginToTestNas({required String session}) async {
  const username = String.fromEnvironment('DSM_USER');
  const password = String.fromEnvironment('DSM_PWD');
  if (nasServer.isEmpty || username.isEmpty || password.isEmpty) {
    fail('真机测试需要通过 --dart-define-from-file=.env 指定 NAS 测试账号');
  }
  final dio = createApiDio();
  try {
    final result = await SynologyApi(dio).login(
      server: nasServer,
      username: username,
      password: password,
      session: session,
    );
    if (result['sid'] == null) fail('真机测试未取得有效 SID，请检查测试账号和双重验证设置');
    return result['sid'] as String;
  } finally {
    dio.close();
  }
}
