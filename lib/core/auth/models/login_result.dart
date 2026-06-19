import 'package:freezed_annotation/freezed_annotation.dart';

import 'user.dart';

part 'login_result.freezed.dart';

@freezed
class LoginResult with _$LoginResult {
  const factory LoginResult({
    required bool requiresOtp,
    String? sessionId,
    User? user,
  }) = _LoginResult;
}
