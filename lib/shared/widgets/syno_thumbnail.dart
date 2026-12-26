import '../../core/api/nas_transport.dart';
import 'dart:collection';

import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';
import 'package:dio/dio.dart';

import '../../core/api/web_proxy_helper.dart';

/// 有界 LRU 内存缓存，防止图库/大图浏览时无限制占用内存导致 OOM
class _ThumbnailLruCache {
  static const int maxEntries = 150;
  static const int maxBytes = 50 * 1024 * 1024; // 50 MB 上限

  final LinkedHashMap<String, Uint8List> _map = LinkedHashMap();
  int _currentBytes = 0;

  Uint8List? get(String key) {
    final value = _map.remove(key);
    if (value != null) {
      _map[key] = value; // 移到队尾表示最近使用
    }
    return value;
  }

  void put(String key, Uint8List bytes) {
    // 单张超大图（超过总上限一半）不入常驻缓存，避免一次驱逐全部缩略图
    if (bytes.lengthInBytes > maxBytes ~/ 2) return;

    final existing = _map.remove(key);
    if (existing != null) {
      _currentBytes -= existing.lengthInBytes;
    }

    _map[key] = bytes;
    _currentBytes += bytes.lengthInBytes;

    while (_map.length > maxEntries || _currentBytes > maxBytes) {
      final oldestKey = _map.keys.first;
      final removed = _map.remove(oldestKey);
      if (removed != null) {
        _currentBytes -= removed.lengthInBytes;
      }
    }
  }

  void clear() {
    _map.clear();
    _currentBytes = 0;
  }
}

/// 群晖文件缩略图组件
/// 自动从 Synology File Station API 加载缩略图
class SynoThumbnail extends StatefulWidget {
  final String thumbnailUrl;

  /// 显式尺寸。null 时不约束（跟随父级约束或按图片固有尺寸 +
  /// fit 缩放）——大图查看器依赖该行为展示原图
  final double? width;
  final double? height;
  final BoxFit fit;
  final Widget? placeholder;
  final Widget? errorWidget;

  const SynoThumbnail({
    super.key,
    required this.thumbnailUrl,
    this.width,
    this.height,
    this.fit = BoxFit.cover,
    this.placeholder,
    this.errorWidget,
  });

  /// 手动清理缩略图内存缓存（如切换账号/登出时）
  static void clearCache() => _SynoThumbnailState._cache.clear();

  @override
  State<SynoThumbnail> createState() => _SynoThumbnailState();
}

class _SynoThumbnailState extends State<SynoThumbnail> {
  static final _ThumbnailLruCache _cache = _ThumbnailLruCache();
  static final Dio _dio = _createDio();
  static Dio _createDio() {
    final dio = Dio(
      BaseOptions(
        connectTimeout: const Duration(seconds: 10),
        receiveTimeout: const Duration(seconds: 15),
      ),
    );

    installNasTransport(dio);
    return dio;
  }

  CancelToken? _cancelToken;
  Uint8List? _imageBytes;
  bool _isLoading = true;
  bool _hasError = false;

  @override
  void initState() {
    super.initState();
    _loadThumbnail();
  }

  @override
  void didUpdateWidget(SynoThumbnail oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.thumbnailUrl != widget.thumbnailUrl) {
      _loadThumbnail();
    }
  }

  @override
  void dispose() {
    _cancelToken?.cancel('widget disposed');
    super.dispose();
  }

  Future<void> _loadThumbnail() async {
    final targetUrl = widget.thumbnailUrl;

    // 取消前一个尚未完成的请求，防止快速滚动时竞态覆盖
    _cancelToken?.cancel('url changed');
    final token = CancelToken();
    _cancelToken = token;

    // 检查 LRU 缓存
    final cached = _cache.get(targetUrl);
    if (cached != null) {
      if (mounted) {
        setState(() {
          _imageBytes = cached;
          _isLoading = false;
          _hasError = false;
        });
      }
      return;
    }

    if (mounted) {
      setState(() {
        _isLoading = true;
        _hasError = false;
      });
    }

    try {
      final url = WebProxyHelper.wrapIfWeb(targetUrl);

      final response = await _dio.get(
        url,
        cancelToken: token,
        options: Options(
          responseType: ResponseType.bytes,
        ),
      );

      // 若在等待期间组件已切换 URL 或销毁，则丢弃过期响应
      if (!mounted || widget.thumbnailUrl != targetUrl) return;

      if (response.statusCode == 200 && response.data is List<int>) {
        final bytes = Uint8List.fromList(response.data);
        _cache.put(targetUrl, bytes);

        setState(() {
          _imageBytes = bytes;
          _isLoading = false;
          _hasError = false;
        });
      } else {
        setState(() {
          _isLoading = false;
          _hasError = true;
        });
      }
    } on DioException catch (e) {
      if (CancelToken.isCancel(e)) return;
      if (mounted && widget.thumbnailUrl == targetUrl) {
        setState(() {
          _isLoading = false;
          _hasError = true;
        });
      }
    } catch (_) {
      if (mounted && widget.thumbnailUrl == targetUrl) {
        setState(() {
          _isLoading = false;
          _hasError = true;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading) {
      return widget.placeholder ??
          SizedBox(
            width: widget.width ?? 48,
            height: widget.height ?? 48,
            child: const Center(
              child: SizedBox(
                width: 24,
                height: 24,
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
            ),
          );
    }

    if (_hasError || _imageBytes == null) {
      return widget.errorWidget ??
          SizedBox(
            width: widget.width ?? 48,
            height: widget.height ?? 48,
            child: const Icon(Icons.broken_image, size: 24),
          );
    }

    return Image.memory(
      _imageBytes!,
      width: widget.width,
      height: widget.height,
      fit: widget.fit,
      errorBuilder: (context, error, stackTrace) {
        return widget.errorWidget ??
            SizedBox(
              width: widget.width ?? 48,
              height: widget.height ?? 48,
              child: const Icon(Icons.broken_image, size: 24),
            );
      },
    );
  }
}
