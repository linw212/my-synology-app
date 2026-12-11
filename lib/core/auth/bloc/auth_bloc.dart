import 'package:dio/dio.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../api/synology_api.dart';
import '../../utils/safe_log.dart';
import '../models/login_history.dart';
import '../models/user.dart';
import '../repositories/auth_repository.dart';

// Events
abstract class AuthEvent {
  const AuthEvent();
}

class AuthStarted extends AuthEvent {
  const AuthStarted();
}

class AuthLoginRequested extends AuthEvent {
  final String server;
  final String? displayServer; // 用户原始输入（用于展示）
  final String username;
  final String password;

  const AuthLoginRequested({
    required this.server,
    required this.username,
    required this.password,
    this.displayServer,
  });
}

/// 用已保存的 device_token 直接登录（跳过 OTP）
class AuthLoginByDeviceRequested extends AuthEvent {
  final LoginHistory history;
  const AuthLoginByDeviceRequested(this.history);
}

class AuthOtpVerified extends AuthEvent {
  final String token;
  final String otp;
  final bool trustDevice;

  const AuthOtpVerified({
    required this.token,
    required this.otp,
    this.trustDevice = true,
  });
}

class AuthLogoutRequested extends AuthEvent {
  const AuthLogoutRequested();
}

/// SID 过期后静默重登录（不跳转登录页）
/// 优先用 device_token，失败再用存储的密码
class AuthRefreshSession extends AuthEvent {
  const AuthRefreshSession();
}

// States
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
  const AuthRequiresOtp({required this.token, required this.otpTypes});
}

class AuthError extends AuthState {
  final String message;
  const AuthError({required this.message});
}

class AuthBloc extends Bloc<AuthEvent, AuthState> {
  final AuthRepository _authRepository;
  bool _isRefreshing = false;

  AuthBloc(this._authRepository) : super(const AuthInitial()) {
    on<AuthStarted>(_onStarted);
    on<AuthLoginRequested>(_onLoginRequested);
    on<AuthLoginByDeviceRequested>(_onLoginByDeviceRequested);
    on<AuthLogoutRequested>(_onLogoutRequested);
    on<AuthOtpVerified>(_onOtpVerified);
    on<AuthRefreshSession>(_onRefreshSession);
  }

  void _onStarted(AuthStarted event, Emitter<AuthState> emit) async {
    final isAuthenticated = await _authRepository.isAuthenticated();
    if (isAuthenticated) {
      emit(Authenticated(user: _authRepository.currentUser!));
    } else {
      emit(const Unauthenticated());
    }
  }

  /// 用 device_token 登录：先尝试，失败 fallback 到账号密码
  Future<void> _onLoginByDeviceRequested(
    AuthLoginByDeviceRequested event,
    Emitter<AuthState> emit,
  ) async {
    emit(const AuthLoading());
    try {
      final result = await _authRepository.loginByDevice(event.history);
      emit(Authenticated(user: result.user!));
    } on OtpRequiredException catch (e) {
      // device_id 失效或被撤销 → 群晖返回 403 要求重新 OTP
      // 直接切到 OTP 输入页（用户体验上跟首次登录走 OTP 一样）
      SafeLog.debug('[AuthBloc] device_id 失效，需要重新 OTP');
      emit(AuthRequiresOtp(
        token: e.token,
        otpTypes: e.otpTypes,
      ));
    } catch (e) {
      // 其他错误（网络等）
      SafeLog.debug('[AuthBloc] device_token 登录失败: $e');
      emit(AuthError(
        message: '登录失败：${e.toString()}',
      ));
    }
  }

  void _onLoginRequested(AuthLoginRequested event, Emitter<AuthState> emit) async {
    emit(const AuthLoading());
    try {
      final result = await _authRepository.login(
        server: event.server,
        username: event.username,
        password: event.password,
        displayServer: event.displayServer,
      );

      if (result.requiresOtp) {
        emit(AuthRequiresOtp(
          token: result.token!,
          otpTypes: result.otpTypes ?? [],
        ));
      } else {
        emit(Authenticated(user: result.user!));
      }
    } on DioException catch (e) {
      final message = e.error?.toString() ?? '网络错误，请稍后重试';
      emit(AuthError(message: message));
    } catch (e) {
      emit(AuthError(message: e.toString()));
    }
  }

  void _onOtpVerified(AuthOtpVerified event, Emitter<AuthState> emit) async {
    emit(const AuthLoading());
    try {
      final user = await _authRepository.verifyOtp(
        token: event.token,
        otp: event.otp,
        trustDevice: event.trustDevice,
      );
      emit(Authenticated(user: user));
    } catch (e) {
      emit(AuthError(message: e.toString()));
    }
  }

  void _onLogoutRequested(AuthLogoutRequested event, Emitter<AuthState> emit) async {
    await _authRepository.logout();
    emit(const Unauthenticated());
  }

  /// SID 过期后静默重登录
  /// 不显示 loading（避免闪烁），成功后直接 emit Authenticated
  /// 失败则 emit Unauthenticated 让用户手动登录
  Future<void> _onRefreshSession(
    AuthRefreshSession event,
    Emitter<AuthState> emit,
  ) async {
    // 防并发去重：多个 BLoC 同时收到 119 过期时，仅执行一次静默重登录
    if (_isRefreshing) {
      SafeLog.debug('[AuthBloc] 静默重登录正在进行中，跳过重复请求');
      return;
    }
    _isRefreshing = true;
    SafeLog.debug('[AuthBloc] 尝试静默重登录...');
    try {
      final success = await _authRepository.refreshSession();
      if (success && _authRepository.currentUser != null) {
        SafeLog.debug('[AuthBloc] 静默重登录成功');
        emit(Authenticated(user: _authRepository.currentUser!));
      } else {
        SafeLog.debug('[AuthBloc] 静默重登录失败，需要手动登录');
        emit(const Unauthenticated());
      }
    } catch (e) {
      SafeLog.debug('[AuthBloc] 静默重登录异常: $e');
      emit(const Unauthenticated());
    } finally {
      _isRefreshing = false;
    }
  }
}
