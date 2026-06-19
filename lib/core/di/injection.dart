import 'package:get_it/get_it.dart';
import 'package:dio/dio.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../api/synology_api.dart';
import '../auth/repositories/auth_repository.dart';
import '../auth/bloc/auth_bloc.dart';
import '../theme/bloc/theme_bloc.dart';

final getIt = GetIt.instance;

void configureDependencies() {
  // Dio
  getIt.registerSingleton<Dio>(Dio());

  // SharedPreferences (同步注册，假设已初始化)
  getIt.registerSingleton<SharedPreferences>(
    SharedPreferences.getInstance() as SharedPreferences,
  );

  // API
  getIt.registerSingleton<SynologyApi>(SynologyApi(getIt<Dio>()));

  // Repositories
  getIt.registerSingleton<AuthRepository>(
    AuthRepository(getIt<SynologyApi>(), getIt<SharedPreferences>()),
  );

  // BLoCs
  getIt.registerFactory<ThemeBloc>(
    () => ThemeBloc(getIt<SharedPreferences>()),
  );
  getIt.registerFactory<AuthBloc>(
    () => AuthBloc(getIt<AuthRepository>()),
  );
}
