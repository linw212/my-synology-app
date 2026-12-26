import '../../../shared/widgets/glass.dart';
import 'package:flutter/cupertino.dart' show CupertinoIcons;
import '../../../app/l10n.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import '../../../core/auth/bloc/auth_bloc.dart';
import '../../../core/utils/session_error_helper.dart';
import 'package:flutter/services.dart';
import 'media_video.dart';

import '../../../core/gallery/models/photo_item.dart';
import '../../../core/api/web_proxy_helper.dart';
import '../../../core/utils/platform_download.dart';
import 'full_photo.dart';

/// 照片查看器页面
///
/// - 支持左右滑动切换照片（功能 4.6）
/// - 视频文件使用 video_player 播放（功能 4.14）
/// - 共享按钮创建限时共享链接（功能 4.15）
class PhotoViewerPage extends StatefulWidget {
  final List<PhotoItem> photos;
  final int initialIndex;
  final String Function(PhotoItem photo) buildOriginalUrl;

  /// 删除当前照片（由外层处理仓库调用与列表刷新），null 时隐藏删除入口
  final Future<void> Function(PhotoItem photo)? onDelete;

  final Future<String> Function(PhotoItem)? onShare;
  final Future<void> Function(PhotoItem, bool)? onFavorite;
  final Future<void> Function(PhotoItem, String)? onDescribe;
  const PhotoViewerPage({
    this.onShare,
    this.onFavorite,
    this.onDescribe,
    super.key,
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
  @override
  void initState() {
    super.initState();
    _currentIndex = widget.initialIndex;
    _pageController = PageController(initialPage: widget.initialIndex);
  }

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  PhotoItem get _currentPhoto => widget.photos[_currentIndex];

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Scaffold(
      backgroundColor: colors.surface,
      appBar: GlassBar(
        title: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              _currentPhoto.name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
            ),
            Text(
              '${_currentIndex + 1} / ${widget.photos.length}',
              style: TextStyle(fontSize: 12, color: colors.onSurfaceVariant),
            ),
          ],
        ),
        actions: [
          // 共享：创建限时共享链接（功能 4.15）
          if (widget.onShare != null)
            IconButton(
              tooltip: context.tr('共享'),
              icon: const Icon(CupertinoIcons.square_arrow_up),
              onPressed: () => _shareCurrentPhoto(context),
            ),
        ],
      ),
      body: ColoredBox(
          color: const Color(0xff050810),
          child: PageView.builder(
            controller: _pageController,
            itemCount: widget.photos.length,
            onPageChanged: (index) {
              setState(() => _currentIndex = index);
            },
            itemBuilder: (context, index) {
              final photo = widget.photos[index];
              if (index != _currentIndex && photo.isVideo) {
                return const SizedBox.shrink();
              }
              final url = widget.buildOriginalUrl(photo);
              return photo.isVideo
                  ? MediaVideo(key: ValueKey(index), url: url)
                  : FullPhoto(
                      key: ValueKey(index),
                      original: url,
                      preview: photo.thumbnailUrl);
            },
          )),
      bottomNavigationBar: SafeArea(
        top: false,
        minimum: const EdgeInsets.fromLTRB(14, 8, 14, 12),
        child: GlassPanel(
          blur: true,
          radius: 38,
          padding: const EdgeInsets.symmetric(vertical: 11),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceAround,
            children: [
              _buildActionButton(
                  CupertinoIcons.arrow_down_to_line_alt, context.tr('下载'),
                  onTap: (_) => _download()),
              if (widget.onFavorite != null)
                _buildActionButton(CupertinoIcons.heart, context.tr('收藏'),
                    onTap: (_) => _favorite()),
              if (widget.onDescribe != null)
                _buildActionButton(
                    CupertinoIcons.pencil_circle, context.tr('说明'),
                    onTap: (_) => _describe()),
              if (widget.onDelete != null)
                _buildActionButton(CupertinoIcons.trash, context.tr('删除'),
                    onTap: (ctx) => _confirmDelete(ctx)),
              _buildActionButton(CupertinoIcons.info_circle, context.tr('详情'),
                  onTap: (_) => _showPhotoInfo(context)),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _perform(Future<void> Function() action, String result) async {
    try {
      await action();
    } catch (e) {
      if (!mounted) return;
      if (SynologyErrorHelper.isSessionExpired(e)) {
        context.read<AuthBloc>().add(const AuthRefreshSession());
        return;
      }
      result = context.tr('操作失败，请检查 Photos 版本和访问权限');
    }
    if (mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(result)));
    }
  }

  Future<void> _download() async {
    final photo = _currentPhoto;
    await _perform(() async {
      await triggerDownload(
          url: WebProxyHelper.wrapIfWeb(widget.buildOriginalUrl(photo)),
          fileName: photo.name);
    }, context.tr('已提交下载'));
  }

  Future<void> _favorite() async {
    final photo = _currentPhoto;
    final value = await showModalBottomSheet<bool>(
        context: context,
        builder: (ctx) => SafeArea(
                child: Column(mainAxisSize: MainAxisSize.min, children: [
              ListTile(
                  title: Text(context.tr('加入收藏')),
                  onTap: () => Navigator.pop(ctx, true)),
              ListTile(
                  title: Text(context.tr('取消收藏')),
                  onTap: () => Navigator.pop(ctx, false)),
            ])));
    if (value != null && mounted) {
      await _perform(
          () => widget.onFavorite!(photo, value), context.tr('收藏已更新'));
    }
  }

  Future<void> _describe() async {
    final photo = _currentPhoto;
    var text = '';
    final value = await showDialog<String>(
        context: context,
        builder: (ctx) => GlassAlert(
                title: Text(context.tr('替换照片说明')),
                content: TextField(
                    decoration:
                        InputDecoration(hintText: context.tr('保存后将替换原说明')),
                    onChanged: (v) => text = v),
                actions: [
                  TextButton(
                      onPressed: () => Navigator.pop(ctx),
                      child: Text(context.tr('取消'))),
                  FilledButton(
                      onPressed: () {
                        if (text.trim().isNotEmpty) {
                          Navigator.pop(ctx, text.trim());
                        }
                      },
                      child: Text(context.tr('保存')))
                ]));
    if (value != null && mounted) {
      await _perform(
          () => widget.onDescribe!(photo, value), context.tr('说明已更新'));
    }
  }

  Future<void> _shareCurrentPhoto(BuildContext context) async {
    final photo = _currentPhoto;
    final ok = await showDialog<bool>(
        context: context,
        builder: (ctx) => GlassAlert(
                title: Text(context.tr('创建共享链接？')),
                content: Text(context.english
                    ? 'Anyone with the link can access “${photo.name}” for 7 days. You can revoke the link in Files.'
                    : '任何获得链接的人均可访问「${photo.name}」。有效期为 7 天，可在文件页撤销。'),
                actions: [
                  TextButton(
                      onPressed: () => Navigator.pop(ctx),
                      child: Text(context.tr('取消'))),
                  FilledButton(
                      onPressed: () => Navigator.pop(ctx, true),
                      child: Text(context.tr('创建并复制')))
                ]));
    if (ok != true || !context.mounted) return;
    final success = context.tr('已复制共享链接');
    await _perform(() async {
      final url = await widget.onShare!(photo);
      await Clipboard.setData(ClipboardData(text: url));
    }, success);
  }

  Widget _buildActionButton(IconData icon, String label,
      {void Function(BuildContext)? onTap}) {
    return Expanded(
        child: InkWell(
      borderRadius: BorderRadius.circular(22),
      onTap: onTap == null ? null : () => onTap(context),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon,
              color: icon == CupertinoIcons.trash
                  ? Theme.of(context).colorScheme.error
                  : Theme.of(context).colorScheme.onSurface,
              size: 23),
          const SizedBox(height: 4),
          Text(
            label,
            textAlign: TextAlign.center,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: Theme.of(context).textTheme.labelMedium,
          ),
        ],
      ),
    ));
  }

  Future<void> _confirmDelete(BuildContext context) async {
    final photo = _currentPhoto;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => GlassAlert(
        title: Text(context.tr('删除照片')),
        content: Text(context.english
            ? 'Permanently delete “${photo.name}”?'
            : '确定要删除「${photo.name}」吗？此操作不可恢复。'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(context.tr('取消')),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: const Color(0xFFEF4444),
            ),
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(context.tr('删除')),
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
        if (SynologyErrorHelper.isSessionExpired(e)) {
          context.read<AuthBloc>().add(const AuthRefreshSession());
          return;
        }
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('删除失败。${SynologyErrorHelper.message(e)}')),
        );
      }
    }
  }

  void _showPhotoInfo(BuildContext context) {
    final photo = _currentPhoto;
    final taken = photo.takenDate;
    showDialog(
      context: context,
      builder: (ctx) => GlassAlert(
        title: Text(context.tr('照片详情')),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _infoRow(context.tr('文件名'), photo.name),
            _infoRow(context.tr('类型'),
                photo.isVideo ? context.tr('视频') : context.tr('照片')),
            if (photo.fileSize != null)
              _infoRow(context.tr('大小'), _formatFileSize(photo.fileSize!)),
            if (photo.width != null && photo.height != null)
              _infoRow(context.tr('分辨率'), '${photo.width} × ${photo.height}'),
            if (taken != null)
              _infoRow(context.tr('拍摄时间'), taken.toString().split('.').first),
            _infoRow('ID', photo.id),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text(context.tr('关闭')),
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
