import 'package:dio/dio.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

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
  final String username;
  final String password;

  const AuthLoginRequested({
    required this.server,
    required this.username,
    required this.password,
  });
}

class AuthOtpVerified extends AuthEvent {
  final String token;
  final String otp;

  const AuthOtpVerified({
    required this.token,
    required this.otp,
  });
}

class AuthLogoutRequested extends AuthEvent {
  const AuthLogoutRequested();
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

  AuthBloc(this._authRepository) : super(const AuthInitial()) {
    on<AuthStarted>(_onStarted);
    on<AuthLoginRequested>(_onLoginRequested);
    on<AuthLogoutRequested>(_onLogoutRequested);
    on<AuthOtpVerified>(_onOtpVerified);
  }

  void _onStarted(AuthStarted event, Emitter<AuthState> emit) async {
    final isAuthenticated = await _authRepository.isAuthenticated();
    if (isAuthenticated) {
      emit(Authenticated(user: _authRepository.currentUser!));
    } else {
      emit(const Unauthenticated());
    }
  }

  void _onLoginRequested(AuthLoginRequested event, Emitter<AuthState> emit) async {
    emit(const AuthLoading());
    try {
      final result = await _authRepository.login(
        server: event.server,
        username: event.username,
        password: event.password,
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
      // 网络错误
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
}
