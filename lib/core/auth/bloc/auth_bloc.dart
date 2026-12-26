import '../../utils/session_error_helper.dart';
import 'package:dio/dio.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../models/login_history.dart';
import '../../api/nas_address.dart';
import '../../api/nas_connection.dart';
import '../models/login_result.dart';
import '../models/user.dart';
import '../repositories/auth_repository.dart';

abstract class AuthEvent {
  const AuthEvent();
}

class AuthStarted extends AuthEvent {
  const AuthStarted();
}

class AuthLoginRequested extends AuthEvent {
  final String server;
  final String? displayServer;
  final String? connectHost;
  final String username;
  final String password;
  final bool rememberPassword;

  const AuthLoginRequested({
    required this.server,
    required this.username,
    required this.password,
    this.displayServer,
    this.connectHost,
    this.rememberPassword = true,
  });
}

class AuthHistoryRequested extends AuthEvent {
  final LoginHistory history;
  const AuthHistoryRequested(this.history);
}

class AuthOtpVerified extends AuthEvent {
  final String otp;
  final bool trustDevice;

  const AuthOtpVerified({required this.otp, this.trustDevice = false});
}

class AuthOtpCancelled extends AuthEvent {
  const AuthOtpCancelled();
}

class AuthLogoutRequested extends AuthEvent {
  const AuthLogoutRequested();
}

class AuthResumed extends AuthEvent {
  const AuthResumed();
}

class AuthRefreshSession extends AuthEvent {
  const AuthRefreshSession();
}

abstract class AuthState {
  const AuthState();
}

class AuthInitial extends AuthState {
  const AuthInitial();
}

class AuthLoading extends AuthState {
  const AuthLoading();
}

class Authenticated extends AuthState {
  final User user;
  const Authenticated({required this.user});
}

class Unauthenticated extends AuthState {
  const Unauthenticated();
}

class AuthRequiresOtp extends AuthState {
  final String token;
  final List<dynamic> otpTypes;
  final bool rememberPassword;
  final bool verifying;
  final String? error;

  const AuthRequiresOtp({
    required this.token,
    required this.otpTypes,
    required this.rememberPassword,
    this.verifying = false,
    this.error,
  });

  AuthRequiresOtp withStatus({bool verifying = false, String? error}) =>
      AuthRequiresOtp(
        token: token,
        otpTypes: otpTypes,
        rememberPassword: rememberPassword,
        verifying: verifying,
        error: error,
      );
}

class AuthError extends AuthState {
  final String message;
  const AuthError({required this.message});
}

class AuthBloc extends Bloc<AuthEvent, AuthState> {
  final AuthRepository _repository;
  Future<LoginResult?>? _refresh;

  AuthBloc(this._repository) : super(const AuthInitial()) {
    on<AuthResumed>(_onResumed);
    on<AuthStarted>(_onStarted);
    on<AuthLoginRequested>((event, emit) => _login(
          emit,
          () => _repository.login(
            server: event.server,
            connectHost: event.connectHost,
            discover: true,
            username: event.username,
            password: event.password,
            displayServer: event.displayServer,
            rememberPassword: event.rememberPassword,
          ),
          rememberPassword: event.rememberPassword,
        ));
    on<AuthHistoryRequested>((event, emit) => _login(
          emit,
          () => _repository.loginFromHistory(event.history, discover: true),
          rememberPassword: true,
        ));
    on<AuthOtpVerified>(_onOtpVerified);
    on<AuthOtpCancelled>((event, emit) {
      final challenge = state;
      if (challenge is! AuthRequiresOtp || challenge.verifying) return;
      _repository.cancelOtp();
      final previous = _repository.currentUser;
      emit(previous == null
          ? const Unauthenticated()
          : Authenticated(user: previous));
    });
    on<AuthLogoutRequested>(_onLogoutRequested);
    on<AuthRefreshSession>(_onRefreshSession);
  }

  Future<void> _onStarted(AuthStarted event, Emitter<AuthState> emit) async {
    try {
      final signedIn = await _repository.isAuthenticated();
      emit(signedIn
          ? Authenticated(user: _repository.currentUser!)
          : const Unauthenticated());
    } catch (e) {
      emit(_restoreError(e));
    }
  }

  AuthError _restoreError(Object error) {
    final hint = SynologyErrorHelper.message(error);
    return AuthError(message: hint.contains('重新登录') ? hint : '$hint。请重新登录');
  }

  bool _checking = false;
  Future<void> _onResumed(AuthResumed event, Emitter<AuthState> emit) async {
    final active = state;
    if (active is! Authenticated || _checking || _refresh != null) return;
    _checking = true;
    try {
      await _repository.verifySession();
    } catch (e) {
      if (emit.isDone || state != active || _refresh != null) return;
      emit(const AuthLoading());
      try {
        await _repository.discardSession();
        emit(_restoreError(e));
      } catch (_) {
        emit(const AuthError(message: '无法清除本地会话，请检查安全存储'));
      }
    } finally {
      _checking = false;
    }
  }

  Future<({bool success, String message})> probe(NasAddress address) async {
    try {
      final target = await _repository.testConnection(address);
      return (success: true, message: target);
    } catch (e) {
      return (success: false, message: _message(e));
    }
  }

  String _message(Object error) {
    if (error is DioException) return connectionError(error);
    if (error is FormatException) return '请检查服务器地址和本地登录信息';
    if (error is NasNotice) return error.message;
    return '登录失败，请检查本地安全存储和 NAS 设置';
  }

  Future<void> _login(
    Emitter<AuthState> emit,
    Future<LoginResult> Function() request, {
    required bool rememberPassword,
  }) async {
    if (state is AuthLoading || state is AuthRequiresOtp) return;
    emit(const AuthLoading());
    try {
      await _refresh;
      final result = await request();
      emit(_loginState(result, rememberPassword: rememberPassword));
    } catch (e) {
      emit(AuthError(message: _message(e)));
    }
  }

  AuthState _loginState(LoginResult result, {required bool rememberPassword}) {
    if (!result.requiresOtp) return Authenticated(user: result.user!);
    return AuthRequiresOtp(
      token: result.token ?? '',
      otpTypes: result.otpTypes ?? const [],
      rememberPassword: rememberPassword,
    );
  }

  Future<void> _onOtpVerified(
      AuthOtpVerified event, Emitter<AuthState> emit) async {
    final challenge = state;
    if (challenge is! AuthRequiresOtp || challenge.verifying) return;
    emit(challenge.withStatus(verifying: true));
    try {
      final user = await _repository.verifyOtp(
        token: challenge.token,
        otp: event.otp,
        trustDevice: event.trustDevice,
      );
      emit(Authenticated(user: user));
    } catch (e) {
      emit(challenge.withStatus(error: _message(e)));
    }
  }

  Future<void> _onLogoutRequested(
      AuthLogoutRequested event, Emitter<AuthState> emit) async {
    emit(const AuthLoading());
    try {
      // 等待正在写入的刷新结果，避免退出后又恢复会话。
      await _refresh;
      await _repository.logout();
      emit(const Unauthenticated());
    } catch (_) {
      emit(const AuthError(message: '无法清除本地会话，请检查安全存储'));
    }
  }

  Future<void> _onRefreshSession(
      AuthRefreshSession event, Emitter<AuthState> emit) async {
    if (state is! Authenticated || _refresh != null || _checking) return;
    _refresh = _repository.refreshSession().catchError((_) => null);
    try {
      final result = await _refresh;
      if (state is! Authenticated) return;
      emit(result == null
          ? const Unauthenticated()
          : _loginState(result, rememberPassword: true));
    } finally {
      _refresh = null;
    }
  }
}
