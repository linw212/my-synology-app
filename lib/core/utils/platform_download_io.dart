import '../api/nas_transport.dart';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:path_provider/path_provider.dart';

/// 独占创建目标，避免覆盖同名下载或跟随已有符号链接。
Future<File> reserveDownload(Directory dir, String fileName) async {
  await dir.create(recursive: true);
  final name = fileName
      .replaceAll(RegExp(r'[/\\:*?"<>|\x00-\x1f]'), '_')
      .trim()
      .replaceFirst(RegExp(r'[. ]+$'), '');
  final safe = name.isEmpty ? 'download' : name;
  final dot = safe.lastIndexOf('.');
  final stem = dot > 0 ? safe.substring(0, dot) : safe;
  final ext = dot > 0 ? safe.substring(dot) : '';
  for (var i = 0; i < 10000; i++) {
    final suffix = i == 0 ? '' : ' ($i)';
    final file = File('${dir.path}${Platform.pathSeparator}$stem$suffix$ext');
    try {
      return await file.create(exclusive: true);
    } on FileSystemException {
      if (await FileSystemEntity.type(file.path, followLinks: false) ==
          FileSystemEntityType.notFound) {
        rethrow;
      }
    }
  }
  throw const FileSystemException('同名文件过多');
}

Future<String> triggerDownload(
    {required String url, required String fileName}) async {
  Directory? dir;
  try {
    dir = await getDownloadsDirectory();
  } on UnsupportedError {
    dir = null;
  }
  dir ??= await getApplicationDocumentsDirectory();
  final target = await reserveDownload(dir, fileName);
  final dio = Dio();
  installNasTransport(dio);
  try {
    final response = await dio.download(url, target.path,
        options: Options(followRedirects: false));
    final type =
        response.headers.value('content-type')?.split(';').first.toLowerCase();
    if (RegExp(r'api=SYNO\.Foto(?:Team)?\.Download').hasMatch(url) &&
        (type == 'application/json' ||
            type == 'text/html' ||
            await target.length() == 0)) {
      throw const FormatException('未收到媒体文件');
    }
    return target.path;
  } catch (_) {
    if (await target.exists()) await target.delete();
    rethrow;
  } finally {
    dio.close();
  }
}
