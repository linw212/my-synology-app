import 'dart:async';
import 'package:dio/dio.dart';
import '../api/nas_connection.dart';

/// 群晖 WebAPI 异常错误码统一解析工具。
///
/// 消除 FileBloc / GalleryBloc / SystemBloc / DownloadBloc 中重复的正则解析样板。
class SynologyErrorHelper {
  SynologyErrorHelper._();

  static final RegExp _codeRegex = RegExp(
      r'(?:code"?|错误码|失败|过期|错误|异常|Exception|^)[：:\s]*(\d+)(?=$|[）)\s,，}])');

  /// 从异常文本中提取群晖数字错误码（如 119 / 105 / 600）
  static int? parseErrorCode(Object error) {
    if (error is DioException || error is Error || error is FormatException) {
      return null;
    }
    final msg = error.toString();
    if (msg.contains('://') || msg.contains('DioException')) return null;
    final match = _codeRegex.firstMatch(msg);
    if (match != null) {
      return int.tryParse(match.group(1)!);
    }
    return null;
  }

  /// 是否为群晖会话（SID）过期错误（超时、重复登录、SID 不存在）
  static bool isSessionExpired(Object error) {
    return const {106, 107, 119}.contains(parseErrorCode(error));
  }

  /// 是否为文件索引未就绪错误（错误码 600）
  static bool isIndexError(Object error) {
    return parseErrorCode(error) == 600;
  }

  /// 是否为权限不足错误（常见错误码 105 / 1006 / 文件接口 401）
  static bool isPermissionDenied(Object error) {
    final code = parseErrorCode(error);
    return code == 105 || code == 1006 || code == 401;
  }

  /// 只返回固定文案。请求地址、异常文本和响应正文均不进入状态或日志。
  static String message(Object error) {
    if (error is DioException) return connectionHint(error);
    if (error is TimeoutException) return '服务器响应超时，请检查网络后重试';
    if (error is NasNotice) return error.message;
    if (isSessionExpired(error)) return '登录已失效，请重新登录';
    return switch (parseErrorCode(error)) {
      105 || 1006 => '当前账号没有访问权限，请检查 NAS 授权',
      102 || 103 || 104 => '接口不可用，请检查 DSM 或套件版本及启用状态',
      101 => '请求参数不兼容，请检查 DSM 或套件版本',
      _ => '未能读取有效响应，请稍后重试',
    };
  }
}
