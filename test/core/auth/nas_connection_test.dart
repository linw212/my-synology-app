import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:my_synology_app/core/api/nas_address.dart';
import 'package:my_synology_app/core/api/nas_connection.dart';
import 'package:my_synology_app/core/api/synology_api.dart';
import 'package:my_synology_app/core/api/web_proxy_helper.dart';

Uri destination(RequestOptions r) => WebProxyHelper.isProxyUri(r.uri)
    ? Uri.parse(r.uri.queryParameters['url']!)
    : r.uri;

void main() {
  test('直连支持 IPv6、IPv4、端口、反向代理路径和独立证书域名', () {
    expect(NasAddress.normalize('fd00::1'), 'https://[fd00::1]:5001');
    expect(NasAddress.normalize('[fd00::1]:8443/dsm/'),
        'https://[fd00::1]:8443/dsm');
    expect(NasAddress.normalize('nas.example:443'), 'https://nas.example:443');
    expect(NasAddress.normalize('nas.example', https: false),
        'http://nas.example:5000');
    expect(
        NasAddress.normalize('http://nas.example:80'), 'http://nas.example:80');
    for (final host in [
      '192.168.1.5',
      '100.64.0.1',
      'fd00::1',
      'nas.example.ts.net'
    ]) {
      final plan = NasAddress.parse(host, tlsName: 'nas.example.com');
      expect(plan.connectHost, host);
      expect(plan.server, 'https://nas.example.com:5001');
    }
    for (final name in [
      'https://nas.example',
      'example.com:5001',
      'a@nas.example',
      '192.168.1.1'
    ]) {
      expect(() => NasAddress.parse('100.64.0.1', tlsName: name),
          throwsFormatException);
    }
    for (final input in [
      'x:0',
      'x:65536',
      'ftp://nas.example',
      'http://abc@host',
      'nas.example?data'
    ]) {
      expect(() => NasAddress.normalize(input), throwsFormatException);
    }
  });

  test('短主机名可显式直连，QuickConnect ID 和 URL 指向同一个逻辑地址', () {
    expect(NasAddress.parse('demo').server, 'https://demo:5001');
    final id = NasAddress.parse('demo', quick: true).server;
    expect(NasAddress.quickId(id), 'demo');
    expect(NasAddress.parse('https://quickconnect.to/demo').server, id);
    expect(NasAddress.parse('demo.quickconnect.cn').server, id);
    expect(NasAddress.quickId('demo.quickconnect.to.example.com'), isNull);
  });

  late Dio dio;
  late List<RequestOptions> calls;
  late String relay, region, authPath;
  setUp(() {
    calls = [];
    region = 'cnc.quickconnect.cn';
    relay = 'synr-cn3.demo.direct.quickconnect.cn';
    authPath = 'entry.cgi';
    dio = Dio()
      ..interceptors.add(InterceptorsWrapper(onRequest: (r, h) {
        calls.add(r);
        final target = destination(r);
        Object body;
        if (target.host == 'global.quickconnect.to') {
          body = [
            {
              'errno': 4,
              'sites': [region]
            }
          ];
        } else if (target.path == '/Serv.php') {
          body = [
            {
              'errno': 0,
              'service': {'relay_dn': relay, 'relay_port': 34567}
            }
          ];
        } else if (target.path.endsWith('query.cgi')) {
          body = {
            'success': true,
            'data': {
              'SYNO.API.Auth': {'path': authPath}
            }
          };
        } else {
          body = {
            'success': true,
            'data': {'sid': 'test-session'}
          };
        }
        h.resolve(Response(requestOptions: r, data: body, statusCode: 200));
      }));
  });
  tearDown(() => dio.close(force: true));

  test('区域重定向、中继和 DSM 探测完成后，只向已验证的 DSM 入口发送表单', () async {
    final api = SynologyApi(dio);
    final server = await api
        .prepareConnection(NasAddress.parse('demo', quick: true).server);
    expect(server, 'https://synr-cn3.demo.direct.quickconnect.cn:34567');
    expect(calls.length, 4);
    expect(calls.take(3).map((r) => r.data.single['command']),
        ['get_server_info', 'get_server_info', 'request_tunnel']);
    for (final r in calls.take(3)) {
      expect(r.data.single['serverID'], 'demo');
      expect(r.data.single.containsKey('passwd'), isFalse);
      expect(r.data.single.containsKey('account'), isFalse);
    }
    expect(calls.last.method, 'GET');
    expect(destination(calls.last).queryParameters['query'], 'SYNO.API.Auth');
    await api.login(
        server: server, username: 'demo', password: 'dummy', session: 'webui');
    expect(destination(calls.last).toString(), '$server/webapi/entry.cgi');
    expect(calls.last.data['passwd'], 'dummy');
    expect(calls.every((r) => !r.followRedirects), isTrue);
  });

  test('拒绝外部区域主机、错误 ID 的中继及非 DSM 登录路径', () async {
    final connection = NasConnection(dio);
    region = 'cnc.quickconnect.cn.example.com';
    await expectLater(connection.resolve('demo'), throwsFormatException);
    expect(calls.length, 1);
    region = 'cnc.quickconnect.cn';
    relay = 'synr-cn3.other.direct.quickconnect.cn';
    await expectLater(connection.resolve('demo'), throwsException);
    expect(calls.length, 4);
    authPath = '../invalid.cgi';
    await expectLater(
        connection.discover('https://nas.example:5001'), throwsException);
    expect(calls.last.method, 'GET');
  });

  test('连接错误区分证书、域名、路由、拒绝、超时与 HTTP 状态，隐藏查询参数', () {
    final options = RequestOptions(
        path: 'https://nas.example:5001/webapi/query.cgi?secret=hidden');
    for (final pair in {
      'CERTIFICATE_VERIFY_FAILED: IP address mismatch': '证书与地址不匹配',
      'CERTIFICATE_VERIFY_FAILED: expired': '证书已过期',
      'HandshakeException': 'TLS 握手失败',
      'Failed host lookup': '域名解析失败',
      'Network unreachable': '无可用网络路由',
      'Connection refused': '连接被拒绝',
      'Connection timed out': '连接超时',
    }.entries) {
      final msg = connectionError(
          DioException(requestOptions: options, error: pair.key));
      expect(msg, contains(pair.value));
      expect(msg, contains('nas.example:5001'));
      expect(msg, isNot(contains('hidden')));
    }
    expect(
        connectionError(DioException(
            requestOptions: options,
            response: Response(requestOptions: options, statusCode: 403))),
        contains('HTTP 403'));
  });
}
