import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:freezed_annotation/freezed_annotation.dart';
import 'package:injectable/injectable.dart';

import '../models/auth_state.dart';
import '../repositories/auth_repository.dart';

part 'auth_bloc.freezed.dart';
part 'auth_event.dart';
part 'auth_state.dart';

@injectable
class AuthBloc extends Bloc<AuthEvent, AuthState> {
  final AuthRepository _authRepository;

  AuthBloc(this._authRepository) : super(const AuthState.initial()) {
    on<_Started>(_onStarted);
    on<_LoginRequested>(_onLoginRequested);
    on<_LogoutRequested>(_onLogoutRequested);
    on<_OtpVerified>(_onOtpVerified);
  }

  void _onStarted(_Started event, Emitter<AuthState> emit) async {
    final isAuthenticated = await _authRepository.isAuthenticated();
    if (isAuthenticated) {
      emit(AuthState.authenticated(user: _authRepository.currentUser!));
    } else {
      emit(const AuthState.unauthenticated());
    }
  }

  void _onLoginRequested(_LoginRequested event, Emitter<AuthState> emit) async {
    emit(const AuthState.loading());
    try {
      final result = await _authRepository.login(
        server: event.server,
        username: event.username,
        password: event.password,
      );
      if (result.requiresOtp) {
        emit(AuthState.requiresOtp(sessionId: result.sessionId));
      } else {
        emit(AuthState.authenticated(user: result.user));
      }
    } catch (e) {
      emit(AuthState.error(message: e.toString()));
    }
  }

  void _onOtpVerified(_OtpVerified event, Emitter<AuthState> emit) async {
    emit(const AuthState.loading());
    try {
      final user = await _authRepository.verifyOtp(
        sessionId: event.sessionId,
        otp: event.otp,
      );
      emit(AuthState.authenticated(user: user));
    } catch (e) {
      emit(AuthState.error(message: e.toString()));
    }
  }

  void _onLogoutRequested(_LogoutRequested event, Emitter<AuthState> emit) async {
    await _authRepository.logout();
    emit(const AuthState.unauthenticated());
  }
}
