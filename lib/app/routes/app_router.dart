import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../core/di/injection.dart';
import '../../core/auth/bloc/auth_bloc.dart';
import '../../features/dashboard/pages/dashboard_page.dart';
import '../../features/files/pages/files_page.dart';
import '../../features/gallery/pages/gallery_page.dart';
import '../../features/downloads/pages/downloads_page.dart';
import '../../features/performance/pages/performance_page.dart';
import '../../features/settings/pages/settings_page.dart';
import '../widgets/main_scaffold.dart';

final appRouter = GoRouter(
  initialLocation: '/',
  redirect: (context, state) {
    final authBloc = getIt<AuthBloc>();
    final isAuthenticated = authBloc.state is _Authenticated;
    final isLoginRoute = state.matchedLocation == '/login';

    if (!isAuthenticated && !isLoginRoute) {
      return '/login';
    }

    if (isAuthenticated && isLoginRoute) {
      return '/';
    }

    return null;
  },
  routes: [
    // 登录路由
    GoRoute(
      path: '/login',
      builder: (context, state) => const LoginPage(),
    ),

    // 主页面（带底部导航）
    ShellRoute(
      builder: (context, state, child) => MainScaffold(child: child),
      routes: [
        GoRoute(
          path: '/',
          pageBuilder: (context, state) => const NoTransitionPage(
            child: DashboardPage(),
          ),
        ),
        GoRoute(
          path: '/files',
          pageBuilder: (context, state) => const NoTransitionPage(
            child: FilesPage(),
          ),
          routes: [
            GoRoute(
              path: 'browse',
              builder: (context, state) => const FilesBrowsePage(),
            ),
          ],
        ),
        GoRoute(
          path: '/gallery',
          pageBuilder: (context, state) => const NoTransitionPage(
            child: GalleryPage(),
          ),
        ),
        GoRoute(
          path: '/downloads',
          pageBuilder: (context, state) => const NoTransitionPage(
            child: DownloadsPage(),
          ),
        ),
        GoRoute(
          path: '/profile',
          pageBuilder: (context, state) => const NoTransitionPage(
            child: SettingsPage(),
          ),
        ),
      ],
    ),

    // 性能监控页面（独立路由）
    GoRoute(
      path: '/performance',
      builder: (context, state) {
        final tab = state.uri.queryParameters['tab'] ?? 'cpu';
        return PerformancePage(initialTab: tab);
      },
    ),
  ],
);
