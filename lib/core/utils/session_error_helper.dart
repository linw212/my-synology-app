/// 群晖 WebAPI 异常错误码统一解析工具。
///
/// 消除 FileBloc / GalleryBloc / SystemBloc / DownloadBloc 中重复的正则解析样板。
class SynologyErrorHelper {
  SynologyErrorHelper._();

  static final RegExp _codeRegex = RegExp(r'(?:code|错误码)?[：:\s]+(\d+)');

  /// 从异常文本中提取群晖数字错误码（如 119 / 105 / 600）
  static int? parseErrorCode(Object error) {
    final msg = error.toString();
    final match = _codeRegex.firstMatch(msg);
    if (match != null) {
      return int.tryParse(match.group(1)!);
    }
    return null;
  }

  /// 是否为群晖会话（SID）过期错误（错误码 119）
  static bool isSessionExpired(Object error) {
    return parseErrorCode(error) == 119 || error.toString().contains('119');
  }

  /// 是否为文件索引未就绪错误（错误码 600）
  static bool isIndexError(Object error) {
    return parseErrorCode(error) == 600;
  }

  /// 是否为权限不足错误（常见错误码 105 / 106 / 401）
  static bool isPermissionDenied(Object error) {
    final code = parseErrorCode(error);
    return code == 105 || code == 106 || code == 401;
  }
}
