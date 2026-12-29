import '../../utils/session_error_helper.dart';
import 'package:dio/dio.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../models/login_history.dart';
import '../../api/nas_address.dart';
import '../../api/nas_connection.dart';
import '../../api/synology_api.dart';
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
  final String? username;
  final String? target;
  final bool restoring;
  const AuthLoading({
    this.username,
    this.target,
    this.restoring = false,
  });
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
  final bool canRetryRestore;
  const AuthError({required this.message, this.canRetryRestore = false});
}

class AuthBloc extends Bloc<AuthEvent, AuthState> {
  final AuthRepository _repository;
  Future<LoginResult?>? _refresh;

  // 退出时先停止接受新任务，再等已经开始的存储操作完成。
  final _jobs = <Future<void>>{};
  bool _exiting = false;

  void _track<E extends AuthEvent>(
      Future<void> Function(E, Emitter<AuthState>) handler) {
    on<E>((event, emit) async {
      if (_exiting) return;
      final job = handler(event, emit);
      _jobs.add(job);
      try {
        await job;
      } finally {
        _jobs.remove(job);
      }
    });
  }

  AuthBloc(this._repository) : super(const AuthInitial()) {
    _track<AuthResumed>(_onResumed);
    _track<AuthStarted>(_onStarted);
    _track<AuthLoginRequested>((event, emit) => _login(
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
          username: event.username.trim(),
          target: _displayTarget(event.displayServer ?? event.server),
        ));
    _track<AuthHistoryRequested>((event, emit) => _login(
          emit,
          () => _repository.loginFromHistory(event.history, discover: true),
          rememberPassword: true,
          username: event.history.username.trim(),
          target: _displayTarget(event.history.server),
        ));
    _track<AuthOtpVerified>(_onOtpVerified);
    on<AuthOtpCancelled>((event, emit) {
      final challenge = state;
      if (_exiting || challenge is! AuthRequiresOtp || challenge.verifying) {
        return;
      }
      _repository.cancelOtp();
      final previous = _repository.currentUser;
      emit(previous == null
          ? const Unauthenticated()
          : Authenticated(user: previous));
    });
    on<AuthLogoutRequested>(_onLogoutRequested);
    _track<AuthRefreshSession>(_onRefreshSession);
  }

  Future<void> _onStarted(AuthStarted event, Emitter<AuthState> emit) async {
    if (state is! AuthInitial && state is! AuthError) return;
    if (_jobs.isNotEmpty) return;
    if (state is AuthError) {
      final preview = await _repository.peekSavedSession();
      if (_exiting) return;
      emit(AuthLoading(
        username: preview?.username,
        target: preview?.target,
        restoring: true,
      ));
    }
    try {
      final result = await _repository.restoreSession();
      if (_exiting) return;
      emit(result == null
          ? const Unauthenticated()
          : _loginState(result, rememberPassword: true));
    } catch (e) {
      if (_exiting) return;
      emit(_restoreError(e, canRetryRestore: isTransientNetworkError(e)));
    }
  }

  AuthError _restoreError(Object error, {bool canRetryRestore = false}) {
    final hint = SynologyErrorHelper.message(error);
    return AuthError(
      message: canRetryRestore || hint.contains('重新登录') ? hint : '$hint。请重新登录',
      canRetryRestore: canRetryRestore,
    );
  }

  bool _checking = false;
  Future<void> _onResumed(AuthResumed event, Emitter<AuthState> emit) async {
    final active = state;
    if (active is! Authenticated || _checking || _refresh != null) return;
    _checking = true;
    try {
      await _repository.verifySession();
    } on SessionExpiredException {
      if (emit.isDone || state != active || _refresh != null) return;
      final pending = _repository.refreshSession();
      _refresh = pending;
      try {
        final result = await pending;
        if (emit.isDone || state != active) return;
        emit(result == null
            ? _restoreError(const SessionExpiredException())
            : _loginState(result, rememberPassword: true));
      } catch (err) {
        if (emit.isDone || state != active) return;
        if (!isTransientNetworkError(err)) {
          emit(_restoreError(err));
        }
      } finally {
        if (identical(_refresh, pending)) _refresh = null;
      }
    } catch (e) {
      if (emit.isDone || state != active || _refresh != null) return;
      if (isTransientNetworkError(e)) return;
      emit(const AuthLoading());
      try {
        await _repository.discardSession();
        if (_exiting) return;
        emit(_restoreError(e));
      } catch (_) {
        if (_exiting) return;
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

  static String _displayTarget(String raw) {
    final text = raw.trim();
    if (text.isEmpty) return '';
    final quick = NasAddress.quickId(text);
    if (quick != null) return quick;
    final uri = Uri.tryParse(text);
    if (uri != null && uri.host.isNotEmpty) return uri.host;
    return text;
  }

  Future<void> _login(
    Emitter<AuthState> emit,
    Future<LoginResult> Function() request, {
    required bool rememberPassword,
    String? username,
    String? target,
  }) async {
    if (state is AuthLoading || state is AuthRequiresOtp) return;
    emit(AuthLoading(username: username, target: target));
    try {
      await _refresh;
      if (_exiting) return;
      final result = await request();
      if (_exiting) return;
      emit(_loginState(result, rememberPassword: rememberPassword));
    } catch (e) {
      if (!_exiting) emit(AuthError(message: _message(e)));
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
    if (_exiting || challenge is! AuthRequiresOtp || challenge.verifying) {
      return;
    }
    emit(challenge.withStatus(verifying: true));
    try {
      final user = await _repository.verifyOtp(
        token: challenge.token,
        otp: event.otp,
        trustDevice: event.trustDevice,
      );
      if (!_exiting) emit(Authenticated(user: user));
    } catch (e) {
      if (!_exiting) emit(challenge.withStatus(error: _message(e)));
    }
  }

  Future<void> _onLogoutRequested(
      AuthLogoutRequested event, Emitter<AuthState> emit) async {
    if (_exiting) return;
    _exiting = true;
    emit(const AuthLoading());
    try {
      _repository.cancelRequests();
      // 网络任务失败不能阻止本地退出。任务自身负责处理其错误。
      await Future.wait(_jobs.map((job) => job.catchError((Object _) {})));
      await _repository.logout();
      emit(const Unauthenticated());
    } catch (_) {
      emit(const AuthError(message: '无法清除本地会话，请检查安全存储'));
    } finally {
      _exiting = false;
    }
  }

  Future<void> _onRefreshSession(
      AuthRefreshSession event, Emitter<AuthState> emit) async {
    if (state is! Authenticated || _refresh != null || _checking) return;
    final pending = _repository.refreshSession();
    _refresh = pending;
    try {
      final result = await pending;
      if (state is! Authenticated) return;
      emit(result == null
          ? const Unauthenticated()
          : _loginState(result, rememberPassword: true));
    } catch (error) {
      if (state is! Authenticated) return;
      if (isTransientNetworkError(error)) return;
      emit(error is CredentialRejected
          ? _restoreError(error)
          : const Unauthenticated());
    } finally {
      if (identical(_refresh, pending)) _refresh = null;
    }
  }
}
