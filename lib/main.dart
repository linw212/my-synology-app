import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'app/app.dart';
import 'core/di/injection.dart';
import 'core/api/synology_api.dart';
import 'core/auth/repositories/auth_repository.dart';
import 'core/auth/bloc/auth_bloc.dart';
import 'core/theme/bloc/theme_bloc.dart';
import 'package:dio/dio.dart';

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
          return MaterialApp(
            title: 'My Synology NAS',
            debugShowCheckedModeBanner: false,
            theme: themeState.lightTheme,
            darkTheme: themeState.darkTheme,
            themeMode: themeState.themeMode,
            home: const MainApp(),
          );
        },
      ),
    );
  }
}

class MainApp extends StatelessWidget {
  const MainApp({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('My Synology NAS'),
      ),
      body: Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              Icons.cloud_outlined,
              size: 80,
              color: Theme.of(context).colorScheme.primary,
            ),
            const SizedBox(height: 16),
            Text(
              'My Synology NAS',
              style: Theme.of(context).textTheme.headlineMedium,
            ),
            const SizedBox(height: 8),
            Text(
              '跨平台群晖管理应用',
              style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 32),
            FilledButton(
              onPressed: () {
                // TODO: 导航到登录页面
              },
              child: const Text('开始使用'),
            ),
          ],
        ),
      ),
    );
  }
}
