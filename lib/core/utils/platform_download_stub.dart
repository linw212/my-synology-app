/// 兜底实现：不支持的平台
Future<String> triggerDownload({
  required String url,
  required String fileName,
}) async {
  throw UnsupportedError('当前平台不支持文件下载');
}
