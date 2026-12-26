import 'dart:async';
import 'package:dio/dio.dart';
import 'package:my_synology_app/core/utils/session_error_helper.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:my_synology_app/core/utils/safe_log.dart';

void main() {
  group('SafeLog.mask', () {
    test('URL 查询参数中的 passwd 被掩码', () {
      final masked = SafeLog.mask(
        'https://nas:5001/webapi/entry.cgi?api=SYNO.API.Auth&passwd=secret123&account=devops',
      );
      expect(masked, contains('passwd=***'));
      expect(masked, isNot(contains('secret123')));
      // 非敏感参数保持不变
      expect(masked, contains('account=devops'));
    });

    test('JSON 字段中的 sid/token 被掩码', () {
      final masked = SafeLog.mask('{"sid":"abc123","token":"xyz"}');
      expect(masked, contains('"sid":"***"'));
      expect(masked, contains('"token":"***"'));
      expect(masked, isNot(contains('abc123')));
    });

    test('Dart 插值形态 token: value 被掩码', () {
      final masked = SafeLog.mask('[AuthBloc] 重登录 token: abc123 失败');
      expect(masked, contains('token: ***'));
      expect(masked, isNot(contains('abc123')));
    });

    test('无敏感字段的日志原样保留', () {
      const log = '[SystemBloc] getSystemInfo error: timeout';
      expect(SafeLog.mask(log), log);
    });

    test('大小写不敏感匹配（PassWd=）', () {
      expect(SafeLog.mask('PassWd=abc'), contains('PassWd=***'));
    });
  });

  test('错误提示和日志不暴露 URI、嵌套 URL、请求头或会话', () {
    const url =
        'https://private.invalid/webapi/entry.cgi?_sid=marker&passwd={{SECRET_btkh4knd}}';
    final e = DioException(
        requestOptions: RequestOptions(path: url),
        type: DioExceptionType.connectionError,
        error:
            'Connection closed before full header was received, uri=$url code:119');
    final logs = <String>[];
    runZoned(() {
      for (final message in [
        url,
        e.toString(),
        Uri.encodeComponent(url),
        'Cookie: id=marker',
        'Authorization: Bearer marker',
        '_sid: marker',
        '{"_sid":"marker"}'
      ]) {
        SafeLog.log(message);
      }
    },
        zoneSpecification:
            ZoneSpecification(print: (_, __, ___, text) => logs.add(text)));
    expect(SynologyErrorHelper.isSessionExpired(e), isFalse);
    expect(SynologyErrorHelper.message(e), contains('中断'));
    expect(
        SynologyErrorHelper.message(Exception(url)), isNot(contains('marker')));
    expect(logs, isNotEmpty);
    for (final text in [...logs, SynologyErrorHelper.message(e)]) {
      expect(text,
          isNot(matches(RegExp('private|marker|entry.cgi|DioException'))));
    }
  });
}
