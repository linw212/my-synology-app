import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:intl/intl.dart';

import '../../../core/file/bloc/file_bloc.dart';
import '../../../core/file/models/file_item.dart';

class FilesPage extends StatelessWidget {
  const FilesPage({super.key});

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<FileBloc, FileState>(
      builder: (context, state) {
        return Column(
          children: [
            // 顶部导航栏
            _buildHeader(context, state),

            // 面包屑（仅文件列表模式）
            if (state is FileListLoaded) _buildBreadcrumbs(context, state),

            // 搜索栏
            _buildSearchBar(context),

            // 工具栏
            if (state is FileSharesLoaded)
              _buildToolbar(context, state.total, showSort: false),
            if (state is FileListLoaded)
              _buildToolbar(context, state.total),

            // 内容区
            Expanded(child: _buildContent(context, state)),
          ],
        );
      },
    );
  }

  // ===== Header =====

  Widget _buildHeader(BuildContext context, FileState state) {
    final canGoBack = state is FileListLoaded;
    return Container(
      padding: const EdgeInsets.fromLTRB(20, 56, 20, 0),
      child: Row(
        children: [
          if (canGoBack)
            GestureDetector(
              onTap: () => context.read<FileBloc>().add(FileNavigateBack()),
              child: Container(
                width: 40,
                height: 40,
                margin: const EdgeInsets.only(right: 8),
                child: const Icon(Icons.arrow_back, size: 22),
              ),
            ),
          Expanded(
            child: Text(
              state is FileListLoaded ? state.currentName : '文件',
              style: const TextStyle(
                fontSize: 26,
                fontWeight: FontWeight.w700,
                letterSpacing: -0.5,
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
          _buildHeaderButton(context, Icons.notifications_outlined),
          _buildHeaderButton(context, Icons.swap_vert),
          _buildHeaderButton(context, Icons.more_vert),
        ],
      ),
    );
  }

  Widget _buildHeaderButton(BuildContext context, IconData icon) {
    return Container(
      width: 40,
      height: 40,
      margin: const EdgeInsets.only(left: 4),
      child: Icon(icon, color: Theme.of(context).colorScheme.onSurfaceVariant),
    );
  }

  // ===== Breadcrumbs =====

  Widget _buildBreadcrumbs(BuildContext context, FileListLoaded state) {
    return Container(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 0),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          children: [
            GestureDetector(
              onTap: () => context.read<FileBloc>().add(FileLoadShares()),
              child: Text(
                '共享文件夹',
                style: TextStyle(
                  fontSize: 12,
                  color: Theme.of(context).colorScheme.primary,
                ),
              ),
            ),
            ...state.breadcrumbs.skip(1).map((entry) => Row(
              children: [
                Text(' / ', style: TextStyle(
                  fontSize: 12,
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                )),
                GestureDetector(
                  onTap: () {
                    // 点击面包屑中的某一层：不断返回直到到达该层
                    final bloc = context.read<FileBloc>();
                    final idx = state.breadcrumbs.indexOf(entry);
                    for (int i = state.breadcrumbs.length - 1; i > idx; i--) {
                      bloc.add(FileNavigateBack());
                    }
                  },
                  child: Text(
                    entry.name,
                    style: TextStyle(
                      fontSize: 12,
                      color: Theme.of(context).colorScheme.primary,
                    ),
                  ),
                ),
              ],
            )),
            Text(
              ' / ${state.currentName}',
              style: TextStyle(
                fontSize: 12,
                color: Theme.of(context).colorScheme.onSurfaceVariant,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ===== Search Bar =====

  Widget _buildSearchBar(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        decoration: BoxDecoration(
          color: Theme.of(context).colorScheme.surface,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: Theme.of(context).colorScheme.outlineVariant,
            width: 1.5,
          ),
        ),
        child: Row(
          children: [
            Icon(Icons.search, color: Theme.of(context).colorScheme.onSurfaceVariant, size: 18),
            const SizedBox(width: 10),
            Expanded(
              child: TextField(
                decoration: InputDecoration(
                  hintText: '搜索文件和文件夹',
                  hintStyle: TextStyle(
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                    fontSize: 15,
                  ),
                  border: InputBorder.none,
                  isDense: true,
                  contentPadding: EdgeInsets.zero,
                ),
                style: const TextStyle(fontSize: 15),
                onSubmitted: (keyword) {
                  // TODO: 搜索功能（3.2）
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ===== Toolbar =====

  Widget _buildToolbar(BuildContext context, int total, {bool showSort = true}) {
    return Container(
      padding: const EdgeInsets.fromLTRB(20, 14, 20, 0),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            '共 $total 个项目',
            style: TextStyle(
              fontSize: 13,
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
          ),
          if (showSort)
            Row(
              children: [
                _buildToolbarBtn(context, Icons.sort, false, onTap: () {
                  _showSortMenu(context);
                }),
              ],
            ),
        ],
      ),
    );
  }

  Widget _buildToolbarBtn(BuildContext context, IconData icon, bool isActive,
      {VoidCallback? onTap}) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: 34,
        height: 34,
        margin: const EdgeInsets.only(left: 4),
        decoration: BoxDecoration(
          color: isActive ? const Color(0xFFEFF6FF) : Colors.transparent,
          borderRadius: BorderRadius.circular(8),
        ),
        child: Icon(
          icon,
          size: 18,
          color: isActive
              ? const Color(0xFF2563EB)
              : Theme.of(context).colorScheme.onSurfaceVariant,
        ),
      ),
    );
  }

  void _showSortMenu(BuildContext context) {
    final bloc = context.read<FileBloc>();
    showModalBottomSheet(
      context: context,
      builder: (ctx) => Container(
        padding: const EdgeInsets.all(20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('排序方式',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.w600)),
            const SizedBox(height: 16),
            _sortOption(ctx, bloc, '名称', 'name', 'asc'),
            _sortOption(ctx, bloc, '大小', 'size', 'asc'),
            _sortOption(ctx, bloc, '日期（新→旧）', 'mtime', 'desc'),
            _sortOption(ctx, bloc, '类型', 'type', 'asc'),
          ],
        ),
      ),
    );
  }

  Widget _sortOption(
      BuildContext ctx, FileBloc bloc, String label, String by, String dir) {
    return ListTile(
      title: Text(label),
      onTap: () {
        bloc.add(FileChangeSort(sortBy: by, direction: dir));
        Navigator.pop(ctx);
      },
    );
  }

  // ===== Content Router =====

  Widget _buildContent(BuildContext context, FileState state) {
    if (state is FileLoading) {
      return const Center(child: CircularProgressIndicator());
    }
    if (state is FileError) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.error_outline, size: 48, color: Theme.of(context).colorScheme.error),
            const SizedBox(height: 12),
            Text(state.message, textAlign: TextAlign.center),
            const SizedBox(height: 16),
            FilledButton.tonal(
              onPressed: () => context.read<FileBloc>().add(FileRefresh()),
              child: const Text('重试'),
            ),
          ],
        ),
      );
    }
    if (state is FileSharesLoaded) {
      return _buildShareList(context, state);
    }
    if (state is FileListLoaded) {
      return _buildFileList(context, state);
    }
    return const SizedBox.shrink();
  }

  // ===== Shared Folders List =====

  Widget _buildShareList(BuildContext context, FileSharesLoaded state) {
    if (state.shares.isEmpty) {
      return const Center(child: Text('没有共享文件夹'));
    }
    return RefreshIndicator(
      onRefresh: () async {
        context.read<FileBloc>().add(FileRefresh());
        await Future.delayed(const Duration(milliseconds: 500));
      },
      child: ListView.builder(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 100),
        itemCount: state.shares.length,
        itemBuilder: (context, index) {
          final share = state.shares[index];
          return _buildShareRow(context, share);
        },
      ),
    );
  }

  Widget _buildShareRow(BuildContext context, SharedFolder share) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: () {
          context.read<FileBloc>().add(FileNavigateTo(
            path: share.path,
            name: share.name,
          ));
        },
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 8),
          decoration: BoxDecoration(
            border: Border(
              bottom: BorderSide(
                color: Theme.of(context).colorScheme.outlineVariant.withAlpha(128),
              ),
            ),
          ),
          child: Row(
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: const Color(0xFFEFF6FF),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: const Icon(Icons.folder, color: Color(0xFF2563EB), size: 22),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(share.name,
                        style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w500),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis),
                    const SizedBox(height: 3),
                    Text(
                      [
                        if (share.realPath != null) share.realPath!,
                        if (share.shareRight != null) share.shareRight!,
                        if (share.owner != null) '所有者: ${share.owner}',
                      ].join(' · '),
                      style: TextStyle(
                        fontSize: 12,
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              Icon(Icons.chevron_right,
                  size: 20,
                  color: Theme.of(context).colorScheme.onSurfaceVariant),
            ],
          ),
        ),
      ),
    );
  }

  // ===== File List =====

  Widget _buildFileList(BuildContext context, FileListLoaded state) {
    if (state.files.isEmpty) {
      return const Center(child: Text('此文件夹为空'));
    }
    return RefreshIndicator(
      onRefresh: () async {
        context.read<FileBloc>().add(FileRefresh());
        await Future.delayed(const Duration(milliseconds: 500));
      },
      child: ListView.builder(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 100),
        itemCount: state.files.length + (state.hasMore ? 1 : 0),
        itemBuilder: (context, index) {
          if (index == state.files.length) {
            // 加载更多指示器
            context.read<FileBloc>().add(FileLoadMore());
            return const Padding(
              padding: EdgeInsets.all(16),
              child: Center(child: CircularProgressIndicator()),
            );
          }
          final file = state.files[index];
          return _buildFileRow(context, file);
        },
      ),
    );
  }

  Widget _buildFileRow(BuildContext context, FileItem file) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: () {
          if (file.isDir) {
            context.read<FileBloc>().add(FileNavigateTo(
              path: file.path,
              name: file.name,
            ));
          }
        },
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 8),
          decoration: BoxDecoration(
            border: Border(
              bottom: BorderSide(
                color: Theme.of(context).colorScheme.outlineVariant.withAlpha(128),
              ),
            ),
          ),
          child: Row(
            children: [
              // 文件图标
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: file.isDir
                      ? const Color(0xFFEFF6FF)
                      : _fileIconBg(file),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(
                  file.isDir ? Icons.folder : _fileIcon(file),
                  color: file.isDir
                      ? const Color(0xFF2563EB)
                      : _fileIconColor(file),
                  size: 22,
                ),
              ),
              const SizedBox(width: 14),

              // 文件信息
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      file.name,
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w500,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 3),
                    Text(
                      _fileSubtitle(file),
                      style: TextStyle(
                        fontSize: 12,
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),

              // 更多按钮
              GestureDetector(
                onTap: () => _showFileMenu(context, file),
                child: SizedBox(
                  width: 36,
                  height: 36,
                  child: Icon(
                    Icons.more_vert,
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                    size: 18,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // ===== File Menu =====

  void _showFileMenu(BuildContext context, FileItem file) {
    showModalBottomSheet(
      context: context,
      builder: (ctx) => Container(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 16),
              child: Text(file.name,
                  style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis),
            ),
            if (file.isDir)
              _menuItem(ctx, Icons.folder_open, '打开', () {
                Navigator.pop(ctx);
                context.read<FileBloc>().add(FileNavigateTo(
                  path: file.path,
                  name: file.name,
                ));
              }),
            _menuItem(ctx, Icons.download, '下载', () => Navigator.pop(ctx)),
            const Divider(height: 1),
            _menuItem(ctx, Icons.copy, '复制', () => Navigator.pop(ctx)),
            _menuItem(ctx, Icons.drive_file_move, '移动', () => Navigator.pop(ctx)),
            _menuItem(ctx, Icons.edit, '重命名', () => Navigator.pop(ctx)),
            _menuItem(ctx, Icons.share, '共享链接', () => Navigator.pop(ctx)),
            const Divider(height: 1),
            _menuItem(ctx, Icons.delete, '删除',
                () => Navigator.pop(ctx), isDestructive: true),
            _menuItem(ctx, Icons.info_outline, '属性', () => Navigator.pop(ctx)),
          ],
        ),
      ),
    );
  }

  Widget _menuItem(BuildContext ctx, IconData icon, String label,
      VoidCallback onTap, {bool isDestructive = false}) {
    return ListTile(
      leading: Icon(icon,
          color: isDestructive
              ? const Color(0xFFEF4444)
              : Theme.of(ctx).colorScheme.onSurfaceVariant,
          size: 22),
      title: Text(label,
          style: TextStyle(color: isDestructive ? const Color(0xFFEF4444) : null)),
      onTap: onTap,
    );
  }

  // ===== Helpers =====

  String _fileSubtitle(FileItem file) {
    final parts = <String>[];
    if (file.mtime != null) {
      final dt = DateTime.fromMillisecondsSinceEpoch(file.mtime! * 1000);
      parts.add(DateFormat('yyyy/MM/dd').format(dt));
    }
    if (file.isDir) {
      // 文件夹不显示大小
    } else if (file.size != null) {
      parts.add(_formatSize(file.size!));
    }
    return parts.join(' · ');
  }

  String _formatSize(int bytes) {
    if (bytes < 1000) return '$bytes B';
    if (bytes < 1000 * 1000) return '${(bytes / 1000).toStringAsFixed(0)} KB';
    if (bytes < 1000 * 1000 * 1000) {
      return '${(bytes / (1000 * 1000)).toStringAsFixed(1)} MB';
    }
    if (bytes < 1000 * 1000 * 1000 * 1000) {
      return '${(bytes / (1000 * 1000 * 1000)).toStringAsFixed(1)} GB';
    }
    return '${(bytes / (1000 * 1000 * 1000 * 1000)).toStringAsFixed(1)} TB';
  }

  IconData _fileIcon(FileItem file) {
    switch (file.extension) {
      case 'pdf':
        return Icons.picture_as_pdf;
      case 'doc':
      case 'docx':
        return Icons.description;
      case 'xls':
      case 'xlsx':
        return Icons.table_chart;
      case 'ppt':
      case 'pptx':
        return Icons.slideshow;
      case 'jpg':
      case 'jpeg':
      case 'png':
      case 'gif':
      case 'webp':
      case 'heic':
        return Icons.image;
      case 'mp4':
      case 'avi':
      case 'mkv':
      case 'mov':
        return Icons.video_file;
      case 'mp3':
      case 'wav':
      case 'flac':
        return Icons.audio_file;
      case 'zip':
      case 'rar':
      case '7z':
      case 'tar':
      case 'gz':
        return Icons.archive;
      default:
        return Icons.insert_drive_file;
    }
  }

  Color _fileIconBg(FileItem file) {
    switch (file.extension) {
      case 'pdf':
        return const Color(0xFFFEE2E2);
      case 'doc':
      case 'docx':
        return const Color(0xFFEFF6FF);
      case 'xls':
      case 'xlsx':
        return const Color(0xFFD1FAE5);
      case 'ppt':
      case 'pptx':
        return const Color(0xFFFEF3C7);
      case 'jpg':
      case 'jpeg':
      case 'png':
      case 'gif':
      case 'webp':
      case 'heic':
        return const Color(0xFFD1FAE5);
      case 'mp4':
      case 'avi':
      case 'mkv':
      case 'mov':
        return const Color(0xFFFEE2E2);
      case 'mp3':
      case 'wav':
      case 'flac':
        return const Color(0xFFFEF3C7);
      case 'zip':
      case 'rar':
      case '7z':
      case 'tar':
      case 'gz':
        return const Color(0xFFFEF3C7);
      default:
        return const Color(0xFFEFF6FF);
    }
  }

  Color _fileIconColor(FileItem file) {
    switch (file.extension) {
      case 'pdf':
        return const Color(0xFFDC2626);
      case 'doc':
      case 'docx':
        return const Color(0xFF2563EB);
      case 'xls':
      case 'xlsx':
        return const Color(0xFF059669);
      case 'ppt':
      case 'pptx':
        return const Color(0xFFD97706);
      case 'jpg':
      case 'jpeg':
      case 'png':
      case 'gif':
      case 'webp':
      case 'heic':
        return const Color(0xFF059669);
      case 'mp4':
      case 'avi':
      case 'mkv':
      case 'mov':
        return const Color(0xFFDC2626);
      case 'mp3':
      case 'wav':
      case 'flac':
        return const Color(0xFFD97706);
      case 'zip':
      case 'rar':
      case '7z':
      case 'tar':
      case 'gz':
        return const Color(0xFFD97706);
      default:
        return const Color(0xFF2563EB);
    }
  }
}
