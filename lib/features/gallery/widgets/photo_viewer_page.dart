import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:video_player/video_player.dart';

import '../../../core/gallery/models/photo_item.dart';
import '../../../shared/widgets/syno_thumbnail.dart';

/// 照片查看器页面
///
/// - 支持左右滑动切换照片（功能 4.6）
/// - 视频文件使用 video_player 播放（功能 4.14）
/// - 共享按钮复制照片直链到剪贴板（功能 4.15）
class PhotoViewerPage extends StatefulWidget {
  final List<PhotoItem> photos;
  final int initialIndex;
  final String Function(PhotoItem photo) buildOriginalUrl;

  /// 删除当前照片（由外层处理仓库调用与列表刷新），null 时隐藏删除入口
  final Future<void> Function(PhotoItem photo)? onDelete;

  const PhotoViewerPage({
    required this.photos,
    required this.initialIndex,
    required this.buildOriginalUrl,
    this.onDelete,
  });

  @override
  State<PhotoViewerPage> createState() => PhotoViewerPageState();
}

class PhotoViewerPageState extends State<PhotoViewerPage> {
  late PageController _pageController;
  late int _currentIndex;
  VideoPlayerController? _videoController;

  @override
  void initState() {
    super.initState();
    _currentIndex = widget.initialIndex;
    _pageController = PageController(initialPage: widget.initialIndex);
    // 首帧后再初始化视频，避免在 build 期间触发 setState
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _prepareVideo(_currentIndex);
    });
  }

  @override
  void dispose() {
    _videoController?.dispose();
    _pageController.dispose();
    super.dispose();
  }

  PhotoItem get _currentPhoto => widget.photos[_currentIndex];

  /// 当前页是视频时初始化播放器，否则清理上一个播放器
  Future<void> _prepareVideo(int index) async {
    await _videoController?.dispose();
    _videoController = null;
    if (!mounted) return;

    final photo = widget.photos[index];
    if (!photo.isVideo) {
      setState(() {});
      return;
    }

    final controller = VideoPlayerController.networkUrl(
      Uri.parse(widget.buildOriginalUrl(photo)),
    );
    _videoController = controller;
    try {
      await controller.initialize();
    } catch (e) {
      // 视频初始化失败时保留占位，不阻断界面
    }
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        foregroundColor: Colors.white,
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              _currentPhoto.name,
              style: const TextStyle(fontSize: 14),
            ),
            Text(
              '${_currentIndex + 1} / ${widget.photos.length}',
              style: const TextStyle(fontSize: 11, color: Colors.white70),
            ),
          ],
        ),
        actions: [
          // 共享：复制照片直链（功能 4.15）
          IconButton(
            icon: const Icon(Icons.share),
            onPressed: () => _shareCurrentPhoto(context),
          ),
        ],
      ),
      body: PageView.builder(
        controller: _pageController,
        itemCount: widget.photos.length,
        onPageChanged: (index) {
          setState(() => _currentIndex = index);
          _prepareVideo(index);
        },
        itemBuilder: (context, index) {
          final photo = widget.photos[index];
          if (photo.isVideo) {
            return _buildVideoView();
          }
          return Center(
            child: InteractiveViewer(
              minScale: 0.5,
              maxScale: 4.0,
              child: SynoThumbnail(
                thumbnailUrl: widget.buildOriginalUrl(photo),
                fit: BoxFit.contain,
                placeholder: const Center(
                  child: CircularProgressIndicator(color: Colors.white),
                ),
                errorWidget: const Center(
                  child: Icon(Icons.broken_image, color: Colors.white, size: 48),
                ),
              ),
            ),
          );
        },
      ),
      bottomNavigationBar: Container(
        color: Colors.black,
        padding: const EdgeInsets.all(16),
        child: SafeArea(
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceAround,
            children: [
              _buildActionButton(Icons.favorite_border, '收藏',
                  onTap: (_) => _showComingSoon(context, '收藏')),
              _buildActionButton(Icons.edit, '编辑',
                  onTap: (_) => _showComingSoon(context, '编辑')),
              if (widget.onDelete != null)
                _buildActionButton(Icons.delete_outline, '删除',
                    onTap: (ctx) => _confirmDelete(ctx)),
              _buildActionButton(Icons.info_outline, '详情',
                  onTap: (_) => _showPhotoInfo(context)),
            ],
          ),
        ),
      ),
    );
  }

  /// 视频播放视图（功能 4.14）
  Widget _buildVideoView() {
    final controller = _videoController;
    if (controller == null || !controller.value.isInitialized) {
      return const Center(
        child: CircularProgressIndicator(color: Colors.white),
      );
    }
    return Center(
      child: AspectRatio(
        aspectRatio: controller.value.aspectRatio,
        child: Stack(
          alignment: Alignment.center,
          children: [
            VideoPlayer(controller),
            IconButton(
              icon: Icon(
                controller.value.isPlaying
                    ? Icons.pause_circle_filled
                    : Icons.play_circle_filled,
                size: 56,
                color: Colors.white70,
              ),
              onPressed: () {
                setState(() {
                  if (controller.value.isPlaying) {
                    controller.pause();
                  } else {
                    controller.play();
                  }
                });
              },
            ),
          ],
        ),
      ),
    );
  }

  /// 共享当前照片：复制直链到剪贴板
  Future<void> _shareCurrentPhoto(BuildContext context) async {
    final url = widget.buildOriginalUrl(_currentPhoto);
    await Clipboard.setData(ClipboardData(text: url));
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('照片链接已复制到剪贴板')),
      );
    }
  }

  Widget _buildActionButton(IconData icon, String label,
      {void Function(BuildContext)? onTap}) {
    return InkWell(
      onTap: onTap == null ? null : () => onTap(context),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, color: Colors.white, size: 24),
          const SizedBox(height: 4),
          Text(
            label,
            style: const TextStyle(color: Colors.white, fontSize: 12),
          ),
        ],
      ),
    );
  }

  void _showComingSoon(BuildContext context, String feature) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('$feature 功能开发中')),
    );
  }

  Future<void> _confirmDelete(BuildContext context) async {
    final photo = _currentPhoto;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('删除照片'),
        content: Text('确定要删除「${photo.name}」吗？此操作不可恢复。'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('取消'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: const Color(0xFFEF4444),
            ),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('删除'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;

    try {
      await widget.onDelete!(photo);
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('已删除「${photo.name}」')),
        );
        Navigator.of(context).pop();
      }
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('删除失败: $e')),
        );
      }
    }
  }

  void _showPhotoInfo(BuildContext context) {
    final photo = _currentPhoto;
    final taken = photo.takenDate;
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('照片详情'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _infoRow('文件名', photo.name),
            _infoRow('类型', photo.isVideo ? '视频' : '照片'),
            if (photo.fileSize != null)
              _infoRow('大小', _formatFileSize(photo.fileSize!)),
            if (photo.width != null && photo.height != null)
              _infoRow('分辨率', '${photo.width} × ${photo.height}'),
            if (taken != null) _infoRow('拍摄时间', taken.toString().split('.').first),
            _infoRow('ID', photo.id),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('关闭'),
          ),
        ],
      ),
    );
  }

  Widget _infoRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 72,
            child: Text(label,
                style: const TextStyle(fontWeight: FontWeight.w500)),
          ),
          Expanded(child: Text(value)),
        ],
      ),
    );
  }

  String _formatFileSize(int bytes) {
    if (bytes < 1024) return '$bytes B';
    if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(1)} KB';
    if (bytes < 1024 * 1024 * 1024) {
      return '${(bytes / 1024 / 1024).toStringAsFixed(1)} MB';
    }
    return '${(bytes / 1024 / 1024 / 1024).toStringAsFixed(2)} GB';
  }
}

/// 月视图 / 年视图的聚合分组（由"按天分组"的数据二次聚合而来）
class PhotoSection {
  final String label;
  final List<PhotoItem> photos;

  const PhotoSection({
    required this.label,
    required this.photos,
  });
}
