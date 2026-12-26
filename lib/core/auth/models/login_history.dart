import 'dart:convert';

class LoginHistory {
  final String server;
  final String username;
  final String? connectHost;
  final String password;
  final bool useHttps;
  final DateTime loginTime;

  // 群晖"信任设备"机制字段
  // 第一次 OTP 验证通过后，服务器返回 did + device_token
  // 下次登录可以用 login_by_device method 跳过 OTP
  final String? deviceId;
  final String? deviceToken;
  final String? deviceName;

  LoginHistory({
    required this.server,
    required this.username,
    this.connectHost,
    required this.password,
    required this.useHttps,
    required this.loginTime,
    this.deviceId,
    this.deviceToken,
    this.deviceName,
  });

  /// 是否已记住此设备（可以跳过 OTP）
  bool get isTrustedDevice =>
      deviceId != null &&
      deviceId!.isNotEmpty &&
      deviceToken != null &&
      deviceToken!.isNotEmpty;

  LoginHistory copyWith({
    String? server,
    String? username,
    String? password,
    bool? useHttps,
    DateTime? loginTime,
    String? deviceId,
    String? deviceToken,
    String? deviceName,
  }) {
    return LoginHistory(
      server: server ?? this.server,
      username: username ?? this.username,
      connectHost: connectHost,
      password: password ?? this.password,
      useHttps: useHttps ?? this.useHttps,
      loginTime: loginTime ?? this.loginTime,
      deviceId: deviceId ?? this.deviceId,
      deviceToken: deviceToken ?? this.deviceToken,
      deviceName: deviceName ?? this.deviceName,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'server': server,
      'username': username,
      if (connectHost != null) 'connectHost': connectHost,
      'password': password,
      'useHttps': useHttps,
      'loginTime': loginTime.toIso8601String(),
      'deviceId': deviceId,
      'deviceToken': deviceToken,
      'deviceName': deviceName,
    };
  }

  factory LoginHistory.fromJson(Map<String, dynamic> json) {
    return LoginHistory(
      server: json['server'] ?? '',
      username: json['username'] ?? '',
      connectHost: json['connectHost'],
      password: json['password'] ?? '',
      useHttps: json['useHttps'] ?? false,
      loginTime: DateTime.parse(json['loginTime']),
      deviceId: json['deviceId'],
      deviceToken: json['deviceToken'],
      deviceName: json['deviceName'],
    );
  }

  String toJsonString() => jsonEncode(toJson());

  factory LoginHistory.fromJsonString(String jsonString) {
    return LoginHistory.fromJson(jsonDecode(jsonString));
  }
}
