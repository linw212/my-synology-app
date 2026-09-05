/// 获取浏览器端 hostname 的跨平台入口
///
/// 通过 Dart 条件导出自动选择平台实现：
/// - Web：用 package:web 读 window.location.hostname
/// - IO（Android/iOS/桌面）：返回 null（无浏览器环境）
///
/// 避免 dart:html / package:web 在非 Web 平台编译失败。
library;

export 'web_hostname_stub.dart'
    if (dart.library.js_interop) 'web_hostname_web.dart';
