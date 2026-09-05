import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:my_synology_app/core/api/json_transformer.dart';

void main() {
  late JsonTransformer transformer;

  setUp(() {
    transformer = JsonTransformer();
  });

  RequestOptions options() => RequestOptions(path: '/test');

  group('JsonTransformer', () {
    test('text/plain 的 JSON 响应被解析为 Map', () async {
      // 群晖 DownloadStation/task.cgi 返回 text/plain 的 JSON
      final body = ResponseBody.fromString(
        '{"success":true,"data":{"sid":"abc"}}',
        200,
        headers: {
          Headers.contentTypeHeader: ['text/plain'],
        },
      );

      final result = await transformer.transformResponse(options(), body);

      expect(result, isA<Map<dynamic, dynamic>>());
      expect((result as Map)['success'], isTrue);
      expect(result['data']['sid'], 'abc');
    });

    test('标准 application/json 响应正常解析', () async {
      final body = ResponseBody.fromString(
        '{"success":false,"error":{"code":403}}',
        200,
        headers: {
          Headers.contentTypeHeader: ['application/json'],
        },
      );

      final result = await transformer.transformResponse(options(), body);

      expect((result as Map)['error']['code'], 403);
    });

    test('非 JSON 的纯文本原样返回字符串', () async {
      final body = ResponseBody.fromString(
        'Internal Server Error',
        500,
        headers: {
          Headers.contentTypeHeader: ['text/plain'],
        },
      );

      final result = await transformer.transformResponse(options(), body);

      expect(result, isA<String>());
      expect(result, 'Internal Server Error');
    });
  });

  group('createApiDio', () {
    test('返回的 Dio 已配置 JsonTransformer', () {
      final dio = createApiDio();
      expect(dio.transformer, isA<JsonTransformer>());
    });
  });
}
