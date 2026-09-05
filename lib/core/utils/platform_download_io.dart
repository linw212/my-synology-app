import 'dart:io';

import 'package:dio/dio.dart';
import 'package:path_provider/path_provider.dart';

/// IO 平台（Android/iOS/macOS/Windows/Linux）：使用 dio 下载到本地目录
///
/// 目录优先级：系统下载目录 → 应用文档目录（iOS 无公共下载目录时兜底）
/// 返回文件保存的绝对路径，交由上层提示用户。
Future<String> triggerDownload({
  required String url,
  required String fileName,
}) async {
  Directory? dir;
  try {
    dir = await getDownloadsDirectory();
  } catch (_) {
    dir = null;
  }
  // iOS 上 getDownloadsDirectory 返回 null，兜底用应用文档目录
  dir ??= await getApplicationDocumentsDirectory();

  final savePath = '${dir.path}${Platform.pathSeparator}$fileName';

  await Dio().download(
    url,
    savePath,
    options: Options(
      // 群晖为自签名证书时放宽校验，避免下载失败
      validateStatus: (status) => status != null && status < 400,
    ),
  );

  return savePath;
}
