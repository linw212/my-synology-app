import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:dio/dio.dart';

import 'app/themes/app_theme.dart';
import 'app/routes/app_router.dart';
import 'core/api/synology_api.dart';
import 'core/auth/repositories/auth_repository.dart';
import 'core/auth/bloc/auth_bloc.dart';
import 'core/theme/bloc/theme_bloc.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // 初始化 SharedPreferences
  final prefs = await SharedPreferences.getInstance();

  // 初始化依赖
  final dio = Dio();
  final api = SynologyApi(dio);
  final authRepo = AuthRepository(api, prefs);

  runApp(SynologyApp(
    prefs: prefs,
    authRepo: authRepo,
  ));
}

class SynologyApp extends StatelessWidget {
  final SharedPreferences prefs;
  final AuthRepository authRepo;

  const SynologyApp({
    super.key,
    required this.prefs,
    required this.authRepo,
  });

  @override
  Widget build(BuildContext context) {
    return MultiBlocProvider(
      providers: [
        BlocProvider<ThemeBloc>(
          create: (context) => ThemeBloc(prefs)..add(const ThemeStarted()),
        ),
        BlocProvider<AuthBloc>(
          create: (context) => AuthBloc(authRepo)..add(const AuthStarted()),
        ),
      ],
      child: BlocBuilder<ThemeBloc, ThemeState>(
        builder: (context, themeState) {
          return MaterialApp.router(
            title: 'My Synology NAS',
            debugShowCheckedModeBanner: false,
            theme: themeState.lightTheme,
            darkTheme: themeState.darkTheme,
            themeMode: themeState.themeMode,
            routerConfig: appRouter,
          );
        },
      ),
    );
  }
}
