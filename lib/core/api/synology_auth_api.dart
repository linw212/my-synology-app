part of 'synology_api.dart';

class CredentialRejected extends NasNotice {
  const CredentialRejected(super.message);
}

class SessionExpiredException extends NasNotice {
  const SessionExpiredException([super.message = '登录已失效，请重新登录']);
}

mixin _SynologyAuthApiMixin on _SynologyApiBase {
  /// 用保存的 SID 作只读验证。权限受限并不等于会话无效。
  Future<void> checkSession(
      String server, String sid, CancelToken cancel) async {
    if (sid.isEmpty) throw const SessionExpiredException();
    try {
      await _checkSessionOnce(server, sid, cancel);
    } catch (e) {
      if (cancel.isCancelled || !isTransientNetworkError(e)) rethrow;
      await Future<void>.delayed(const Duration(milliseconds: 350));
      if (cancel.isCancelled) rethrow;
      await _checkSessionOnce(server, sid, cancel);
    }
  }

  Future<void> _checkSessionOnce(
      String server, String sid, CancelToken cancel) async {
    for (final (api, method, version) in const [
      ('SYNO.Core.System', 'info', '3'),
      ('SYNO.FileStation.Info', 'get', '2'),
    ]) {
      final response = await _dio.post(
        WebProxyHelper.wrapIfWeb(
            '${_normalizeServer(server)}/webapi/entry.cgi'),
        cancelToken: cancel,
        data: {'api': api, 'version': version, 'method': method, '_sid': sid},
        options: Options(
            contentType: Headers.formUrlEncodedContentType,
            followRedirects: false,
            persistentConnection: false,
            receiveTimeout: const Duration(seconds: 10)),
      );
      final body = response.data;
      if (body is! Map) break;
      if (body['success'] == true && body['data'] is Map) return;
      final error = body['error'];
      final code = error is Map ? int.tryParse(error['code'].toString()) : null;
      if (SynologyErrorHelper.isSessionExpired(code ?? -1)) {
        throw const SessionExpiredException();
      }
      if (code == 105 || code == 1006 || code == 401) return;
      if (!const {102, 103, 104}.contains(code)) break;
    }
    throw const NasNotice('无法确认登录状态，请核对 DSM 地址和端口后重新登录');
  }

  // 凭据只放在表单中。使用完整地址，避免共享 Dio 的 baseUrl 被其他模块覆盖。
  Future<Map<String, dynamic>> _authRequest(
    String server,
    Map<String, String> fields, {
    String? token,
    CancelToken? cancelToken,
  }) async {
    final base = _normalizeServer(server);
    final url = '$base/webapi/${_authPaths[base] ?? 'auth.cgi'}';
    final response = await _dio.post(
      WebProxyHelper.wrapIfWeb(url),
      cancelToken: cancelToken,
      data: {'api': 'SYNO.API.Auth', ...fields},
      options: Options(
        followRedirects: false,
        contentType: Headers.formUrlEncodedContentType,
        headers: {if (token != null && token.isNotEmpty) 'X-SYNO-TOKEN': token},
      ),
    );
    if (response.data is! Map<String, dynamic>) {
      throw const NasNotice('服务器响应异常，请检查 NAS 地址');
    }
    return response.data as Map<String, dynamic>;
  }

  Future<Map<String, dynamic>> login({
    required String server,
    required String username,
    required String password,
    required String session,
    String? deviceId,
    CancelToken? cancelToken,
  }) async {
    final version =
        (_authVersions[_normalizeServer(server)] ?? 0) >= 6 ? '6' : '3';
    final result = await _authRequest(
        server,
        {
          'version': version,
          'method': 'login',
          'account': username,
          'passwd': password,
          'session': session,
          'format': 'sid',
          if (deviceId != null) ...{
            'device_id': deviceId,
            'device_name': 'MySynologyApp',
          },
        },
        cancelToken: cancelToken);

    if (result['success'] == true) {
      return {'sid': result['data']['sid']};
    }
    // 普通登录或设备信任失效时，DSM 都可能要求补充 OTP。
    final code = result['error']?['code'];
    if (code == 403 || code == 406) {
      final details = result['error']?['errors'];
      return {
        'requiresOtp': true,
        'token': details is Map ? details['token'] ?? '' : '',
        'otpTypes': details is Map ? details['types'] ?? const [] : const [],
      };
    }
    if (const {101, 102, 400, 401, 407, 409, 410}.contains(code)) {
      throw CredentialRejected(_getLoginErrorMessage(code));
    }
    throw NasNotice(_getLoginErrorMessage(code));
  }

  Future<void> logout({required String server, required String sid}) async {
    await _authRequest(server, {
      'version': '1',
      'method': 'logout',
      'session': 'webui',
      '_sid': sid,
    });
  }

  Future<Map<String, dynamic>> verifyOtp({
    required String server,
    required String username,
    required String password,
    required String token,
    required String otp,
    required String session,
    required String deviceName,
    bool enableDeviceToken = false,
    CancelToken? cancelToken,
  }) async {
    final version =
        (_authVersions[_normalizeServer(server)] ?? 0) >= 6 ? '6' : '3';
    final result = await _authRequest(
        server,
        {
          'version': version,
          'method': 'login',
          'account': username,
          'passwd': password,
          'otp_code': otp,
          'session': session,
          'format': 'sid',
          if (enableDeviceToken) ...{
            'enable_device_token': 'yes',
            'device_name': deviceName,
          },
        },
        token: token,
        cancelToken: cancelToken);
    if (result['success'] != true) {
      final code = result['error']?['code'];
      if (const {402, 404, 406, 407}.contains(code)) {
        throw CredentialRejected(_getOtpErrorMessage(code));
      }
      throw NasNotice(_getOtpErrorMessage(code));
    }
    final data = result['data'];
    // DSM 7 使用 device_id，旧版返回 did。
    final id = data['device_id'] ?? data['did'];
    return {
      'sid': data['sid'],
      if (enableDeviceToken) ...{
        'did': id,
        'device_token': data['device_token'] ?? id,
      },
    };
  }

  /// 群晖登录错误码映射
  String _getLoginErrorMessage(dynamic errorCode) {
    switch (errorCode) {
      case 100:
        return '未知错误';
      case 101:
        return '账号或密码错误';
      case 102:
        return '账号或密码错误';
      case 103:
        return '账号已被禁用';
      case 104:
        return '账号已被锁定';
      case 105:
        return '账号已过期';
      case 400:
        return '账号或密码错误';
      case 401:
        return '账号或密码错误';
      case 402:
        return '账号已被禁用';
      case 403:
        return '需要双重验证';
      case 404:
        return '需要双重验证（OTP）';
      case 406:
        return '需要双重验证（OTP）';
      case 407:
        return '双重验证代码错误';
      case 408:
        return '双重验证代码已过期';
      case 409:
        return '账号或密码错误';
      case 410:
        return '登录失败，账号或密码错误';
      default:
        return '登录失败，请检查账号和验证设置';
    }
  }

  /// OTP 错误码映射
  String _getOtpErrorMessage(dynamic errorCode) {
    switch (errorCode) {
      case 100:
        return '未知错误';
      case 101:
        return '账号或密码错误';
      case 102:
        return '账号或密码错误';
      case 103:
        return '账号已被禁用';
      case 104:
        return '账号已被锁定';
      case 105:
        return '账号已过期';
      case 400:
        return '参数错误';
      case 401:
        return 'Token 无效';
      case 402:
        return '验证码错误';
      case 403:
        return '验证码已过期';
      case 404:
        return '验证码错误';
      case 405:
        return '验证码已过期';
      case 406:
        return '验证码错误';
      default:
        return '验证失败，请检查账号和验证设置';
    }
  }
}
