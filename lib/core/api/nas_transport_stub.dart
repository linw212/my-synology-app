import 'nas_trust.dart';
import 'package:dio/dio.dart';

void installNasTransport(Dio dio) {}
void setNasRoute(String server, String? host) {
  if (host != null) throw const FormatException('当前平台不支持指定 TLS 连接地址');
}

Future<NasCertificate?> inspectNasCertificate(Uri uri) async => null;
