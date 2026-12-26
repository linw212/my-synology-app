import 'package:flutter/material.dart';

/// 所有入口先挂载同一个认证与会话容器。功能页面依赖登录后的 BLoC，
/// 不能在根 Navigator 直接构造。启动时只生成一个路由，避免重复请求。
class AppRouter {
  final Widget Function(String path) sessionPage;
  const AppRouter(this.sessionPage);

  static const tabs = {
    '/': 0,
    '/files': 1,
    '/gallery': 2,
    '/downloads': 3,
    '/profile': 4
  };
  static String destination(RouteSettings route) {
    final uri = Uri.tryParse(route.name ?? '/');
    if (uri?.path == '/performance') {
      final args = route.arguments;
      final tab = args is Map ? args['tab'] : uri?.queryParameters['tab'];
      if (tab == 'storage' || tab == 'network') return '/performance/$tab';
      return '/performance';
    }
    return tabs.containsKey(uri?.path) ? uri!.path : '/';
  }

  Route<dynamic> generateRoute(RouteSettings settings) {
    final path = destination(settings);
    return MaterialPageRoute(
        settings: settings, builder: (_) => sessionPage(path));
  }

  List<Route<dynamic>> initialRoutes(String name) =>
      [generateRoute(RouteSettings(name: name))];
}
