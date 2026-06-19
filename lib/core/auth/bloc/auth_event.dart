part of 'auth_bloc.dart';

@freezed
class AuthEvent with _$AuthEvent {
  const factory AuthEvent.started() = _Started;
  const factory AuthEvent.loginRequested({
    required String server,
    required String username,
    required String password,
  }) = _LoginRequested;
  const factory AuthEvent.otpVerified({
    required String sessionId,
    required String otp,
  }) = _OtpVerified;
  const factory AuthEvent.logoutRequested() = _LogoutRequested;
}
