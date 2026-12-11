part of 'synology_api.dart';

mixin _SynologyAuthApiMixin on _SynologyApiBase {
  // ===== 认证接口 =====

  Future<Map<String, dynamic>> login({
    required String server,
    required String username,
    required String password,
    required String session,
  }) async {
    // 保存账号密码，用于 OTP 验证
    _username = username;
    _password = password;

    // 规范化 server URL：补全协议
    final normalizedServer = _normalizeServer(server);

    // 构建完整的 API URL
    final baseUrl = '$normalizedServer/webapi';
    
    // 手动构建查询参数，避免自动编码
    final queryParams = {
      'api': 'SYNO.API.Auth',
      'version': '3',
      'method': 'login',
      'account': username,
      'passwd': password,
      'session': session,
      'format': 'sid',
    };

    Response response;

    if (kIsWeb) {
      // Web 平台使用 CORS 代理
      // 手动构建 URL，避免 Dart 的自动编码
      final queryString = queryParams.entries
          .map((e) => '${Uri.encodeComponent(e.key)}=${Uri.encodeComponent(e.value)}')
          .join('&');
      final fullUrl = '$baseUrl/auth.cgi?$queryString';
      
      SafeLog.debug('[CORS Proxy] $fullUrl');
      
      response = await _dio.get('$_proxyUrl/?url=${Uri.encodeComponent(fullUrl)}');
    } else {
      // 移动端直接请求
      _dio.options.baseUrl = baseUrl;
      response = await _dio.get('/auth.cgi', queryParameters: queryParams);
    }

    if (response.data['success'] == true) {
      return {
        'sid': response.data['data']['sid'],
      };
    }

    // 检查是否需要 OTP 验证
    final errorCode = response.data['error']?['code'];
    SafeLog.debug('[Login Response] errorCode: $errorCode, data: ${response.data}');
    
    if (errorCode == 403) {
      final errors = response.data['error']?['errors'];
      if (errors != null && errors['types'] != null) {
        // 需要 OTP 验证
        SafeLog.debug('[Login OTP Required] token: ${errors['token']}');
        return {
          'requiresOtp': true,
          'token': errors['token'],
          'otpTypes': errors['types'],
        };
      }
    }

    // 解析群晖 API 错误码
    throw Exception(_getLoginErrorMessage(errorCode));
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
        return '登录失败（错误码: $errorCode）';
    }
  }

  Future<void> logout({required String sid}) async {
    await _dio.get(
      '/auth.cgi',
      queryParameters: {
        'api': 'SYNO.API.Auth',
        'version': '1',
        'method': 'logout',
        'session': 'FileStation',
        '_sid': sid,
      },
    );
  }

  Future<Map<String, dynamic>> verifyOtp({
    required String server,
    required String token,
    required String otp,
    required String session,
    required String deviceName,
    bool enableDeviceToken = true,
  }) async {
    final normalizedServer = _normalizeServer(server);
    // 构建完整的 API URL
    final baseUrl = '$normalizedServer/webapi';
    // 群晖 OTP 验证 API：
    // 第二次请求需要带上：account + passwd + otp_code + session + format
    // 同时需要 X-SYNO-TOKEN 头
    // enable_device_token=yes 让群晖记住这个设备，下次免 OTP
    final queryParams = <String, String>{
      'api': 'SYNO.API.Auth',
      'version': '3',
      'method': 'login',
      'account': _username ?? '',  // 需要保存 username
      'passwd': _password ?? '',  // 需要保存 password
      'otp_code': otp,
      'session': session,
      'format': 'sid',
      if (enableDeviceToken) ...{
        'enable_device_token': 'yes',
        'device_name': deviceName,
      },
    };

    Response response;

    if (kIsWeb) {
      // Web 平台使用 CORS 代理
      // 手动构建 URL，避免 Dart 的自动编码
      final queryString = queryParams.entries
          .map((e) => '${Uri.encodeComponent(e.key)}=${Uri.encodeComponent(e.value)}')
          .join('&');
      final fullUrl = '$baseUrl/auth.cgi?$queryString';
      
      SafeLog.debug('[CORS Proxy OTP] $fullUrl');
      
      // 创建新的 Dio 实例，避免使用旧的 baseUrl
      final proxyDio = Dio(BaseOptions(
        connectTimeout: const Duration(seconds: 30),
        receiveTimeout: const Duration(seconds: 30),
        headers: {
          'Content-Type': 'application/json',
          'Accept': 'application/json',
        },
      ))..transformer = JsonTransformer();
      
      response = await proxyDio.get(
        '$_proxyUrl/?url=${Uri.encodeComponent(fullUrl)}',
        options: Options(
          headers: {
            'X-SYNO-TOKEN': token,
          },
        ),
      );
    } else {
      // 移动端直接请求
      _dio.options.baseUrl = baseUrl;
      response = await _dio.get(
        '/auth.cgi',
        queryParameters: queryParams,
        options: Options(
          headers: {
            'X-SYNO-TOKEN': token,
          },
        ),
      );
    }

    SafeLog.debug('[CORS Proxy OTP Response] ${response.data}');

    if (response.data['success'] == true) {
      final data = response.data['data'] ?? {};
      // 群晖 DSM 7 响应字段是 device_id；老版本 (DSM 6) 是 did
      // 两个都读，兼容所有版本
      final deviceId = (data['device_id'] ?? data['did']) as String?;
      return {
        'sid': data['sid'],
        // 群晖"信任设备"机制：用同一个 did 作为登录时的 device_id 参数
        // 群晖内部只用一个 device_id 字段同时承担"标识"和"令牌"两种作用
        'did': deviceId,
        'device_token': deviceId, // 内部统一字段
        'device_name': deviceName, // 人类可读设备名
      };
    }

    // 解析错误码
    final errorCode = response.data['error']?['code'];
    throw Exception(_getOtpErrorMessage(errorCode));
  }

  /// 使用已保存的 device_token 登录（跳过 OTP 验证）
  /// 群晖官方推荐：在同一个 login 接口里加 device_id 参数，
  /// 如果该 device_id 还有效就直接返回 sid；如果失效了会返回 403/406 要求重新 OTP。
  ///
  /// 重要：必须使用 version=3 + 不传 enable_syno_token。
  /// - version=6 配合 enable_syno_token=yes 会触发群晖的 synotoken (CSRF) 机制，
  ///   服务器会返回 synotoken 并要求后续所有 API 调用带 X-SYNO-TOKEN 头，
  ///   否则会返回 119/102 错误（"无权限"），让 SID 看起来权限不足。
  /// - version=3 是普通登录协议，行为和手动输入密码完全一致。
  /// - device_id 仍然保留，让 DSM 在设备已信任时跳过 OTP 验证。
  Future<Map<String, dynamic>> loginByDevice({
    required String server,
    required String account,
    required String password,
    required String deviceId,
    required String deviceToken,
    required String session,
  }) async {
    final normalizedServer = _normalizeServer(server);
    final baseUrl = '$normalizedServer/webapi';
    // 保存账号密码：万一 device_id 失效需要回退到 OTP 流程
    // verifyOtp() 内部会用到 _username / _password
    _username = account;
    _password = password;
    // 关键：device_id 字段让 DSM 把这次登录识别为"信任设备登录"
    // 群晖 API: 在 login 接口加 device_id，设备有效就直接 sid，否则报 OTP 错误
    // device_name 必须是人类可读字符串，不能跟 device_id 一样
    final queryParams = {
      'api': 'SYNO.API.Auth',
      'version': '3', // 和 login 保持一致，避免 enable_syno_token 触发的权限问题
      'method': 'login',
      'account': account,
      'passwd': password,
      'device_id': deviceId,
      'device_name': 'MySynologyApp', // 人类可读的设备名
      'session': session,
      'format': 'sid',
      // 注意：故意不传 enable_syno_token / enable_device_token
      // 这两个参数会触发 synotoken (CSRF) 机制，要求后续 API 带 X-SYNO-TOKEN 头
    };

    Response response;

    if (kIsWeb) {
      final queryString = queryParams.entries
          .map((e) => '${Uri.encodeComponent(e.key)}=${Uri.encodeComponent(e.value)}')
          .join('&');
      final fullUrl = '$baseUrl/auth.cgi?$queryString';
      SafeLog.debug('[CORS Proxy loginByDevice] $fullUrl');
      response = await _dio.get('$_proxyUrl/?url=${Uri.encodeComponent(fullUrl)}');
    } else {
      _dio.options.baseUrl = baseUrl;
      response = await _dio.get('/auth.cgi', queryParameters: queryParams);
    }

    SafeLog.debug('[CORS Proxy loginByDevice Response] ${response.data}');

    if (response.data['success'] == true) {
      return {
        'sid': response.data['data']['sid'],
      };
    }

    // device_id 失效 → 群晖会返回 403 要求重新 OTP
    // 关键：把 403 的 token 和 types 也带回去，让上层直接进入 OTP 输入页
    final errorCode = response.data['error']?['code'];
    final errors = response.data['error']?['errors'];
    if ((errorCode == 403 || errorCode == 406) && errors != null) {
      // 抛出"需要 OTP"信号，让 AuthBloc 切到 AuthRequiresOtp 状态
      throw OtpRequiredException(
        token: errors['token'] ?? '',
        otpTypes: (errors['types'] as List?)?.cast<dynamic>() ?? const [],
      );
    }
    // 其他错误码
    throw Exception('DEVICE_TOKEN_INVALID: $errorCode');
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
        return '验证失败（错误码: $errorCode）';
    }
  }

}
