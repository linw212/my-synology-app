import 'package:flutter/material.dart';

import '../../features/dashboard/pages/dashboard_page.dart';
import '../../features/files/pages/files_page.dart';
import '../../features/gallery/pages/gallery_page.dart';
import '../../features/downloads/pages/downloads_page.dart';
import '../../features/performance/pages/performance_page.dart';
import '../../features/settings/pages/settings_page.dart';
import '../../features/auth/pages/login_page.dart';

class AppRouter {
  static Route<dynamic> generateRoute(RouteSettings settings) {
    switch (settings.name) {
      case '/':
        return MaterialPageRoute(builder: (_) => const DashboardPage());
      case '/files':
        return MaterialPageRoute(builder: (_) => const FilesPage());
      case '/gallery':
        return MaterialPageRoute(builder: (_) => const GalleryPage());
      case '/downloads':
        return MaterialPageRoute(builder: (_) => const DownloadsPage());
      case '/profile':
        return MaterialPageRoute(builder: (_) => const SettingsPage());
      case '/login':
        return MaterialPageRoute(builder: (_) => const LoginPage());
      case '/performance':
        final args = settings.arguments as Map<String, dynamic>?;
        final tab = args?['tab'] ?? 'cpu';
        return MaterialPageRoute(
          builder: (_) => PerformancePage(initialTab: tab),
        );
      default:
        return MaterialPageRoute(
          builder: (_) => Scaffold(
            body: Center(child: Text('未找到页面: ${settings.name}')),
          ),
        );
    }
  }
}
