import 'dart:typed_data';
import 'dart:math' as math;
import 'dart:ui' as ui;
import 'package:dio/dio.dart';
import 'package:flutter/cupertino.dart' show CupertinoIcons;
import 'package:flutter/material.dart';
import '../../../app/l10n.dart';
import '../../../core/api/nas_transport.dart';
import '../../../core/api/web_proxy_helper.dart';
import '../../../shared/widgets/syno_thumbnail.dart';

/// Decode the actual download separately from the grid's thumbnail cache.
class FullPhoto extends StatefulWidget {
  const FullPhoto({super.key, required this.original, this.preview});
  final String original;
  final String? preview;
  @override
  State<FullPhoto> createState() => _FullPhotoState();
}

class _FullPhotoState extends State<FullPhoto> {
  final _zoom = TransformationController();
  final _client = Dio(BaseOptions(
      connectTimeout: const Duration(seconds: 15),
      receiveTimeout: const Duration(seconds: 30),
      followRedirects: false,
      responseType: ResponseType.bytes));
  CancelToken? _token;
  ui.Image? _image;
  bool _loading = true;
  bool _preview = false;
  bool _scaled = false;
  Offset _tap = Offset.zero;

  @override
  void initState() {
    super.initState();
    installNasTransport(_client);
    _load();
  }

  @override
  void didUpdateWidget(FullPhoto oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.original != oldWidget.original) {
      _image?.dispose();
      _image = null;
      _zoom.value = Matrix4.identity();
      _load();
    }
  }

  @override
  void dispose() {
    _token?.cancel();
    _client.close(force: true);
    _image?.dispose();
    _zoom.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    _token?.cancel();
    final token = _token = CancelToken();
    _loading = true;
    final preview = Uri.tryParse(widget.preview ?? '');
    final urls = [
      widget.original,
      if (preview != null && preview.hasAuthority)
        preview.replace(queryParameters: {
          ...preview.queryParameters,
          'size': 'xl'
        }).toString(),
    ];
    for (final url in urls) {
      try {
        final response = await _client
            .get<List<int>>(WebProxyHelper.wrapIfWeb(url), cancelToken: token);
        if (token.isCancelled) return;
        if (response.statusCode != 200 || response.data == null) continue;
        final bytes = response.data!;
        final buffer = await ui.ImmutableBuffer.fromUint8List(
            bytes is Uint8List ? bytes : Uint8List.fromList(bytes));
        final ui.ImageDescriptor descriptor;
        try {
          descriptor = await ui.ImageDescriptor.encoded(buffer);
        } finally {
          buffer.dispose();
        }
        try {
          if (token.isCancelled) return;
          // Keep the decoded bitmap under ~92 MiB for very large panoramas.
          final pixels = descriptor.width * descriptor.height;
          final ratio = math.min(1.0, math.sqrt(24000000 / pixels));
          final codec = await descriptor.instantiateCodec(
              targetWidth: math.max(1, (descriptor.width * ratio).round()));
          try {
            final frame = await codec.getNextFrame();
            if (!mounted || token.isCancelled) {
              frame.image.dispose();
              return;
            }
            _image?.dispose();
            setState(() {
              _image = frame.image;
              _loading = false;
              _preview = url != widget.original;
              _scaled = ratio < 1;
            });
            return;
          } finally {
            codec.dispose();
          }
        } finally {
          descriptor.dispose();
        }
      } catch (_) {
        if (token.isCancelled) return;
      }
    }
    if (mounted && !token.isCancelled) setState(() => _loading = false);
  }

  @override
  Widget build(BuildContext context) {
    final image = _image;
    return Stack(fit: StackFit.expand, children: [
      if (image != null)
        GestureDetector(
            onDoubleTapDown: (event) => _tap = event.localPosition,
            onDoubleTap: () {
              _zoom.value = _zoom.value.getMaxScaleOnAxis() > 1.01
                  ? Matrix4.identity()
                  : (Matrix4.identity()
                    ..translateByDouble(-2 * _tap.dx, -2 * _tap.dy, 0, 1)
                    ..scaleByDouble(3, 3, 1, 1));
            },
            child: InteractiveViewer(
                transformationController: _zoom,
                maxScale: 8,
                child: RawImage(
                    image: image,
                    fit: BoxFit.contain,
                    filterQuality: FilterQuality.high)))
      else if (_loading && widget.preview != null)
        SynoThumbnail(
            thumbnailUrl: widget.preview!,
            fit: BoxFit.contain,
            placeholder: const SizedBox.shrink(),
            errorWidget: const SizedBox.shrink()),
      if (_loading)
        const Center(child: CircularProgressIndicator(color: Colors.white))
      else if (image == null)
        Center(
            child: TextButton.icon(
                onPressed: _retry,
                icon: const Icon(CupertinoIcons.arrow_clockwise),
                label: Text('${context.tr("无法加载图片")} · ${context.tr("重试")}',
                    style: const TextStyle(color: Colors.white))))
      else
        Positioned(
            bottom: 10,
            right: 16,
            child: Material(
                color: Colors.black54,
                borderRadius: BorderRadius.circular(24),
                child: InkWell(
                    onTap: _preview ? _retry : null,
                    borderRadius: BorderRadius.circular(24),
                    child: Padding(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 12, vertical: 8),
                        child: Text(
                            '${context.tr(_preview || _scaled ? "高清预览" : "原图")}  ${image.width} × ${image.height}${_preview ? " · ${context.tr('重试原图')}" : ""}',
                            style: const TextStyle(
                                fontSize: 12, color: Colors.white)))))),
    ]);
  }

  void _retry() {
    _load();
    setState(() {});
  }
}
