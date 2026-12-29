import '../api/web_proxy_helper.dart';

class StreamSource {
  final Uri uri;
  StreamSource._(this.uri);
  static Future<StreamSource> open(String url, {bool hls = false}) async =>
      StreamSource._(Uri.parse(WebProxyHelper.wrapIfWeb(url)));
  Map<String, String> get headers => const {};
  String? get error => null;
  Future<void> close() async {}
}
