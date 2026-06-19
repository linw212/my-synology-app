import 'user.dart';

class LoginResult {
  final bool requiresOtp;
  final String? sessionId;
  final User? user;

  const LoginResult({
    required this.requiresOtp,
    this.sessionId,
    this.user,
  });
}
