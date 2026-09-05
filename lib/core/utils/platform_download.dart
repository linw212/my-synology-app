/// 跨平台文件下载入口
///
/// 通过 Dart 的条件导出（conditional export）自动选择平台实现：
/// - Web：使用 <a download> 触发浏览器下载
/// - IO（Android/iOS/桌面）：使用 dio 下载到本地目录
///
/// 这样可避免在移动端编译 web 库导致的失败。
library;

export 'platform_download_stub.dart'
    if (dart.library.html) 'platform_download_web.dart'
    if (dart.library.io) 'platform_download_io.dart';
