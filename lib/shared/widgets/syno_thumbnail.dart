import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';
import 'package:dio/dio.dart';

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

  @override
  State<SynoThumbnail> createState() => _SynoThumbnailState();
}

class _SynoThumbnailState extends State<SynoThumbnail> {
  static final Map<String, Uint8List> _cache = {};
  static final Dio _dio = Dio();
  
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

  Future<void> _loadThumbnail() async {
    // 检查缓存
    if (_cache.containsKey(widget.thumbnailUrl)) {
      setState(() {
        _imageBytes = _cache[widget.thumbnailUrl];
        _isLoading = false;
      });
      return;
    }

    setState(() {
      _isLoading = true;
      _hasError = false;
    });

    try {
      String url = widget.thumbnailUrl;
      
      // Web 平台需要通过代理访问
      if (kIsWeb) {
        // 获取当前页面的 hostname
        // ignore: avoid_web_libraries_in_flutter
        final hostname = _getWebHostname();
        url = 'http://$hostname:3001/?url=${Uri.encodeComponent(widget.thumbnailUrl)}';
      }

      final response = await _dio.get(
        url,
        options: Options(
          responseType: ResponseType.bytes,
          receiveTimeout: const Duration(seconds: 10),
        ),
      );

      if (response.statusCode == 200 && response.data is List<int>) {
        final bytes = Uint8List.fromList(response.data);
        _cache[widget.thumbnailUrl] = bytes;
        
        if (mounted) {
          setState(() {
            _imageBytes = bytes;
            _isLoading = false;
          });
        }
      } else {
        if (mounted) {
          setState(() {
            _isLoading = false;
            _hasError = true;
          });
        }
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _isLoading = false;
          _hasError = true;
        });
      }
    }
  }

  // ignore: avoid_web_libraries_in_flutter
  static String _getWebHostname() {
    try {
      // ignore: avoid_web_libraries_in_flutter
      return (Uri.base.host.isNotEmpty ? Uri.base.host : 'localhost');
    } catch (_) {
      return 'localhost';
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading) {
      return widget.placeholder ?? SizedBox(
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
      return widget.errorWidget ?? SizedBox(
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
        return widget.errorWidget ?? SizedBox(
          width: widget.width ?? 48,
          height: widget.height ?? 48,
          child: const Icon(Icons.broken_image, size: 24),
        );
      },
    );
  }
}
