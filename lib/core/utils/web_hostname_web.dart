import 'package:web/web.dart' as web;

/// Web 平台实现：读取当前页面 hostname
String? getBrowserHostname() => web.window.location.hostname;
