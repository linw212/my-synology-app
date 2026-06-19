import 'user.dart';

class LoginResult {
  final bool requiresOtp;
  final String? sessionId;
  final String? token;
  final List<dynamic>? otpTypes;
  final User? user;

  const LoginResult({
    required this.requiresOtp,
    this.sessionId,
    this.token,
    this.otpTypes,
    this.user,
  });
}
