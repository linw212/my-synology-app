import 'package:web/web.dart' as web;

/// Web 平台：通过 <a download> 触发浏览器下载
///
/// 群晖下载接口返回 Content-Disposition: attachment，
/// 即使跨域导致 download 属性被忽略，也会自动触发下载或在新标签打开。
Future<String> triggerDownload({
  required String url,
  required String fileName,
}) async {
  final anchor = web.HTMLAnchorElement()
    ..href = url
    ..setAttribute('download', fileName)
    ..target = '_blank';
  web.document.body?.appendChild(anchor);
  anchor.click();
  anchor.remove();
  return '浏览器下载已触发';
}
