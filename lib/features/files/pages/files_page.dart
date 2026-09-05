import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:intl/intl.dart';
import 'package:file_picker/file_picker.dart';

import '../../../core/file/bloc/file_bloc.dart';
import '../../../core/file/models/file_item.dart';
import '../../../shared/widgets/syno_thumbnail.dart';
import '../../../core/utils/platform_download.dart';

class FilesPage extends StatelessWidget {
  const FilesPage({super.key});

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<FileBloc, FileState>(
      builder: (context, state) {
        return Scaffold(
          floatingActionButton: (state is FileListLoaded && !state.isMultiSelectMode)
              ? Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    FloatingActionButton.small(
                      heroTag: 'upload',
                      onPressed: () => _pickAndUploadFile(context, state),
                      child: const Icon(Icons.upload_file, size: 20),
                    ),
                    const SizedBox(height: 8),
                    FloatingActionButton(
                      heroTag: 'createFolder',
                      onPressed: () => _showCreateFolderDialog(context),
                      child: const Icon(Icons.create_new_folder),
                    ),
                  ],
                )
              : null,
          body: Column(
            children: [
              // 顶部导航栏
              _buildHeader(context, state),

              // 面包屑（仅文件列表模式）
              if (state is FileListLoaded && !state.isMultiSelectMode)
                _buildBreadcrumbs(context, state),

              // 搜索栏
              if (state is! FileListLoaded || !state.isMultiSelectMode)
                _buildSearchBar(context),

              // 工具栏
              if (state is FileSharesLoaded)
                _buildToolbar(context, state.total, showSort: false),
              if (state is FileListLoaded && !state.isMultiSelectMode)
                _buildToolbar(context, state.total),
              if (state is FileListLoaded && state.isMultiSelectMode)
                _buildMultiSelectToolbar(context, state),

              // 内容区
              Expanded(child: _buildContent(context, state)),
            ],
          ),
        );
      },
    );
  }

  // ===== Header =====

  Widget _buildHeader(BuildContext context, FileState state) {
    final canGoBack = state is FileListLoaded;
    final isSearchMode = state is FileSearching || state is FileSearchLoaded;
    final isMultiSelectMode = state is FileListLoaded && state.isMultiSelectMode;
    return Container(
      padding: const EdgeInsets.fromLTRB(20, 56, 20, 0),
      child: Row(
        children: [
          if (canGoBack || isSearchMode || isMultiSelectMode)
            GestureDetector(
              onTap: () {
                if (isMultiSelectMode) {
                  context.read<FileBloc>().add(FileToggleMultiSelect());
                } else if (isSearchMode) {
                  context.read<FileBloc>().add(FileSearchClear());
                } else {
                  context.read<FileBloc>().add(FileNavigateBack());
                }
              },
              child: Container(
                width: 40,
                height: 40,
                margin: const EdgeInsets.only(right: 8),
                child: Icon(
                  isMultiSelectMode ? Icons.close : Icons.arrow_back,
                  size: 22,
                ),
              ),
            ),
          Expanded(
            child: Text(
              isSearchMode
                  ? '搜索结果'
                  : (state is FileListLoaded ? state.currentName : '文件'),
              style: const TextStyle(
                fontSize: 26,
                fontWeight: FontWeight.w700,
                letterSpacing: -0.5,
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
          if (!isMultiSelectMode) ...[
            if (state is FileListLoaded)
              _buildHeaderButton(
                context,
                state.isGridView ? Icons.view_list : Icons.grid_view,
                onTap: () => context.read<FileBloc>().add(FileToggleViewMode()),
              ),
            if (state is FileListLoaded)
              _buildHeaderButton(
                context,
                Icons.checklist,
                onTap: () => context.read<FileBloc>().add(FileToggleMultiSelect()),
              ),
          ],
          _buildHeaderButton(context, Icons.notifications_outlined),
          _buildHeaderButton(context, Icons.more_vert),
        ],
      ),
    );
  }

  Widget _buildHeaderButton(BuildContext context, IconData icon, {VoidCallback? onTap}) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: 40,
        height: 40,
        margin: const EdgeInsets.only(left: 4),
        child: Icon(icon, color: Theme.of(context).colorScheme.onSurfaceVariant),
      ),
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
                textInputAction: TextInputAction.search,
                onSubmitted: (keyword) {
                  if (keyword.trim().isNotEmpty) {
                    context.read<FileBloc>().add(
                      FileSearchStart(keyword: keyword.trim()),
                    );
                  }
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

  // ===== Multi-Select Toolbar =====

  Widget _buildMultiSelectToolbar(BuildContext context, FileListLoaded state) {
    final selectedCount = state.selectedPaths.length;
    return Container(
      padding: const EdgeInsets.fromLTRB(20, 14, 20, 0),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          // 取消按钮
          GestureDetector(
            onTap: () {
              context.read<FileBloc>().add(FileToggleMultiSelect());
            },
            child: const Row(
              children: [
                Icon(Icons.close, size: 20),
                SizedBox(width: 8),
                Text('取消', style: TextStyle(fontSize: 15)),
              ],
            ),
          ),
          // 选中数量
          Text(
            '已选择 $selectedCount 项',
            style: const TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w600,
            ),
          ),
          // 全选按钮
          GestureDetector(
            onTap: () {
              context.read<FileBloc>().add(FileSelectAll());
            },
            child: Text(
              '全选',
              style: TextStyle(
                fontSize: 15,
                color: Theme.of(context).colorScheme.primary,
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ===== Bottom Action Bar (Multi-Select) =====

  Widget _buildMultiSelectActions(BuildContext context, FileListLoaded state) {
    if (!state.isMultiSelectMode || state.selectedPaths.isEmpty) {
      return const SizedBox.shrink();
    }
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surface,
        border: Border(
          top: BorderSide(
            color: Theme.of(context).colorScheme.outlineVariant,
          ),
        ),
      ),
      child: SafeArea(
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceAround,
          children: [
            _buildActionButton(
              context,
              icon: Icons.copy,
              label: '复制',
              onTap: () => _showCopyMoveDialog(context, state, isMove: false),
            ),
            _buildActionButton(
              context,
              icon: Icons.drive_file_move,
              label: '移动',
              onTap: () => _showCopyMoveDialog(context, state, isMove: true),
            ),
            _buildActionButton(
              context,
              icon: Icons.download,
              label: '下载',
              onTap: () => _batchDownload(context, state),
            ),
            _buildActionButton(
              context,
              icon: Icons.delete,
              label: '删除',
              onTap: () => _showBatchDeleteDialog(context, state),
              isDestructive: true,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildActionButton(
    BuildContext context, {
    required IconData icon,
    required String label,
    required VoidCallback onTap,
    bool isDestructive = false,
  }) {
    final color = isDestructive
        ? const Color(0xFFEF4444)
        : Theme.of(context).colorScheme.onSurface;
    return GestureDetector(
      onTap: onTap,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, color: color, size: 24),
          const SizedBox(height: 4),
          Text(
            label,
            style: TextStyle(fontSize: 12, color: color),
          ),
        ],
      ),
    );
  }

  void _showBatchDeleteDialog(BuildContext context, FileListLoaded state) {
    final count = state.selectedPaths.length;
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('确认删除'),
        content: Text('确定要删除选中的 $count 个项目吗？此操作不可撤销。'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () {
              context.read<FileBloc>().add(FileDelete(
                paths: state.selectedPaths.toList(),
              ));
              context.read<FileBloc>().add(FileToggleMultiSelect());
              Navigator.pop(ctx);
            },
            style: FilledButton.styleFrom(
              backgroundColor: const Color(0xFFEF4444),
            ),
            child: const Text('删除'),
          ),
        ],
      ),
    );
  }

  void _showFolderPicker(BuildContext context, List<String> paths, {required bool isMove}) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => _FolderPickerPage(
          onSelected: (destFolder) {
            final bloc = context.read<FileBloc>();
            if (isMove) {
              bloc.add(FileMoveTo(paths: paths, destFolder: destFolder));
            } else {
              bloc.add(FileCopy(paths: paths, destFolder: destFolder));
            }
          },
        ),
      ),
    );
  }

  void _showCopyMoveDialog(BuildContext context, FileListLoaded state, {required bool isMove}) {
    _showFolderPicker(context, state.selectedPaths.toList(), isMove: isMove);
  }

  // ===== Content Router =====

  Widget _buildContent(BuildContext context, FileState state) {
    if (state is FileLoading) {
      return const Center(child: CircularProgressIndicator());
    }
    if (state is FileMessage) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(state.message)),
        );
      });
      return const SizedBox.shrink();
    }
    if (state is FileUploading) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const CircularProgressIndicator(),
            const SizedBox(height: 12),
            Text('正在上传: ${state.fileName}'),
            const SizedBox(height: 8),
            LinearProgressIndicator(value: state.progress),
          ],
        ),
      );
    }
    if (state is FileSearching) {
      return const Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            CircularProgressIndicator(),
            SizedBox(height: 12),
            Text('搜索中...'),
          ],
        ),
      );
    }
    if (state is FileSearchLoaded) {
      return _buildSearchResults(context, state);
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
      return Column(
        children: [
          Expanded(
            child: state.isGridView
                ? _buildGridList(context, state)
                : _buildFileList(context, state),
          ),
          _buildMultiSelectActions(context, state),
        ],
      );
    }
    return const SizedBox.shrink();
  }

  // ===== Search Results =====

  Widget _buildSearchResults(BuildContext context, FileSearchLoaded state) {
    return Column(
      children: [
        // 搜索结果头部
        Container(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
          child: Row(
            children: [
              Icon(Icons.search, size: 16, color: Theme.of(context).colorScheme.onSurfaceVariant),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  '搜索 "${state.keyword}" - ${state.total} 个结果',
                  style: TextStyle(
                    fontSize: 13,
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
              TextButton.icon(
                onPressed: () {
                  context.read<FileBloc>().add(FileSearchClear());
                },
                icon: const Icon(Icons.close, size: 16),
                label: const Text('清除搜索'),
                style: TextButton.styleFrom(
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  minimumSize: Size.zero,
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
              ),
            ],
          ),
        ),
        // 搜索结果列表
        Expanded(
                child: state.files.isEmpty
              ? Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.search_off, size: 48, color: Theme.of(context).colorScheme.onSurfaceVariant),
                      const SizedBox(height: 12),
                      Text('没有找到 "${state.keyword}" 相关文件'),
                    ],
                  ),
                )
              : RefreshIndicator(
                  onRefresh: () async {
                    context.read<FileBloc>().add(FileSearchClear());
                  },
                  child: ListView.builder(
                    padding: const EdgeInsets.fromLTRB(20, 12, 20, 100),
                    itemCount: state.files.length,
                    itemBuilder: (context, index) {
                      final file = state.files[index];
                      return _buildSimpleFileRow(context, file);
                    },
                  ),
                ),
        ),
      ],
    );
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
          return _buildFileRow(context, file, state);
        },
      ),
    );
  }

  // ===== Grid View =====

  Widget _buildGridList(BuildContext context, FileListLoaded state) {
    if (state.files.isEmpty) {
      return const Center(child: Text('此文件夹为空'));
    }
    return RefreshIndicator(
      onRefresh: () async {
        context.read<FileBloc>().add(FileRefresh());
        await Future.delayed(const Duration(milliseconds: 500));
      },
      child: GridView.builder(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 100),
        gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: 3,
          mainAxisSpacing: 8,
          crossAxisSpacing: 8,
          childAspectRatio: 0.8,
        ),
        itemCount: state.files.length + (state.hasMore ? 1 : 0),
        itemBuilder: (context, index) {
          if (index == state.files.length) {
            context.read<FileBloc>().add(FileLoadMore());
            return const Center(child: CircularProgressIndicator());
          }
          final file = state.files[index];
          return _buildGridItem(context, file, state);
        },
      ),
    );
  }

  Widget _buildGridItem(BuildContext context, FileItem file, FileListLoaded state) {
    final isSelected = state.selectedPaths.contains(file.path);
    return GestureDetector(
      onTap: () {
        if (state.isMultiSelectMode) {
          context.read<FileBloc>().add(FileToggleSelection(path: file.path));
        } else if (file.isDir) {
          context.read<FileBloc>().add(FileNavigateTo(
            path: file.path,
            name: file.name,
          ));
        }
      },
      onLongPress: () {
        if (!state.isMultiSelectMode) {
          context.read<FileBloc>().add(FileToggleMultiSelect());
          context.read<FileBloc>().add(FileToggleSelection(path: file.path));
        }
      },
      child: Container(
        decoration: BoxDecoration(
          color: isSelected
              ? Theme.of(context).colorScheme.primaryContainer
              : Theme.of(context).colorScheme.surface,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: isSelected
                ? Theme.of(context).colorScheme.primary
                : Theme.of(context).colorScheme.outlineVariant,
            width: isSelected ? 2 : 1,
          ),
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            // 缩略图或图标
            Expanded(
              child: Container(
                margin: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: file.isDir ? const Color(0xFFEFF6FF) : _fileIconBg(file),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: file.isDir
                    ? const Icon(Icons.folder, color: Color(0xFF2563EB), size: 32)
                    : _buildThumbnail(context, file),
              ),
            ),
            // 文件名
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8),
              child: Text(
                file.name,
                style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w500),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
              ),
            ),
            const SizedBox(height: 4),
          ],
        ),
      ),
    );
  }

  Widget _buildThumbnail(BuildContext context, FileItem file) {
    final ext = file.extension.toLowerCase();
    final isImage = ['jpg', 'jpeg', 'png', 'gif', 'webp', 'heic'].contains(ext);

    if (isImage) {
      final bloc = context.read<FileBloc>();
      final thumbnailUrl = bloc.repository.getThumbnailUrl(
        server: bloc.server,
        sid: bloc.sid,
        path: file.path,
        size: 'medium',
      );
      
      return SynoThumbnail(
        thumbnailUrl: thumbnailUrl,
        width: 48,
        height: 48,
        fit: BoxFit.cover,
        placeholder: Container(
          width: 48,
          height: 48,
          decoration: BoxDecoration(
            color: _fileIconBg(file),
            borderRadius: BorderRadius.circular(8),
          ),
          child: Icon(_fileIcon(file), color: _fileIconColor(file), size: 24),
        ),
        errorWidget: Container(
          width: 48,
          height: 48,
          decoration: BoxDecoration(
            color: _fileIconBg(file),
            borderRadius: BorderRadius.circular(8),
          ),
          child: Icon(_fileIcon(file), color: _fileIconColor(file), size: 24),
        ),
      );
    }
    
    return Icon(_fileIcon(file), color: _fileIconColor(file), size: 32);
  }

  Widget _buildFileIconOrThumbnail(BuildContext context, FileItem file) {
    if (file.isDir) {
      return Container(
        width: 44,
        height: 44,
        decoration: BoxDecoration(
          color: const Color(0xFFEFF6FF),
          borderRadius: BorderRadius.circular(10),
        ),
        child: const Icon(Icons.folder, color: Color(0xFF2563EB), size: 22),
      );
    }

    final ext = file.extension.toLowerCase();
    final isImage = ['jpg', 'jpeg', 'png', 'gif', 'webp', 'heic'].contains(ext);

    if (isImage) {
      final bloc = context.read<FileBloc>();
      final thumbnailUrl = bloc.repository.getThumbnailUrl(
        server: bloc.server,
        sid: bloc.sid,
        path: file.path,
        size: 'small',
      );

      return ClipRRect(
        borderRadius: BorderRadius.circular(10),
        child: SynoThumbnail(
          thumbnailUrl: thumbnailUrl,
          width: 44,
          height: 44,
          fit: BoxFit.cover,
          placeholder: Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              color: _fileIconBg(file),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(_fileIcon(file), color: _fileIconColor(file), size: 22),
          ),
          errorWidget: Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              color: _fileIconBg(file),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(_fileIcon(file), color: _fileIconColor(file), size: 22),
          ),
        ),
      );
    }

    return Container(
      width: 44,
      height: 44,
      decoration: BoxDecoration(
        color: _fileIconBg(file),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Icon(_fileIcon(file), color: _fileIconColor(file), size: 22),
    );
  }

  Widget _buildFileRow(BuildContext context, FileItem file, FileListLoaded state) {
    final isSelected = state.selectedPaths.contains(file.path);
    return Material(
      color: isSelected
          ? Theme.of(context).colorScheme.primaryContainer.withAlpha(128)
          : Colors.transparent,
      child: InkWell(
        onTap: () {
          if (state.isMultiSelectMode) {
            context.read<FileBloc>().add(FileToggleSelection(path: file.path));
          } else if (file.isDir) {
            context.read<FileBloc>().add(FileNavigateTo(
              path: file.path,
              name: file.name,
            ));
          }
        },
        onLongPress: () {
          if (!state.isMultiSelectMode) {
            context.read<FileBloc>().add(FileToggleMultiSelect());
            context.read<FileBloc>().add(FileToggleSelection(path: file.path));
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
              // 多选模式下显示复选框
              if (state.isMultiSelectMode) ...[
                Icon(
                  isSelected ? Icons.check_circle : Icons.radio_button_unchecked,
                  color: isSelected
                      ? Theme.of(context).colorScheme.primary
                      : Theme.of(context).colorScheme.onSurfaceVariant,
                  size: 22,
                ),
                const SizedBox(width: 12),
              ],

              // 文件图标/缩略图
              _buildFileIconOrThumbnail(context, file),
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

              // 非多选模式下显示更多按钮
              if (!state.isMultiSelectMode)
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

  // ===== Simple File Row (for search results) =====

  Widget _buildSimpleFileRow(BuildContext context, FileItem file) {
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
              // 文件图标/缩略图
              _buildFileIconOrThumbnail(context, file),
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
            _menuItem(ctx, Icons.download, '下载', () {
              Navigator.pop(ctx);
              _downloadFile(context, file);
            }),
            const Divider(height: 1),
            _menuItem(ctx, Icons.copy, '复制', () {
              Navigator.pop(ctx);
              _showFolderPicker(context, [file.path], isMove: false);
            }),
            _menuItem(ctx, Icons.drive_file_move, '移动', () {
              Navigator.pop(ctx);
              _showFolderPicker(context, [file.path], isMove: true);
            }),
            _menuItem(ctx, Icons.edit, '重命名', () {
              Navigator.pop(ctx);
              _showRenameDialog(context, file);
            }),
            _menuItem(ctx, Icons.share, '共享链接', () {
              Navigator.pop(ctx);
              _showCreateSharingLinkDialog(context, file);
            }),
            const Divider(height: 1),
            _menuItem(ctx, Icons.delete, '删除', () {
              Navigator.pop(ctx);
              _showDeleteConfirmDialog(context, file);
            }, isDestructive: true),
            _menuItem(ctx, Icons.info_outline, '属性', () {
              Navigator.pop(ctx);
              _showFileDetails(context, file);
            }),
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

  // ===== 共享链接 =====

  void _showCreateSharingLinkDialog(BuildContext context, FileItem file) {
    final passwordController = TextEditingController();
    int validDays = 0;

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setState) => AlertDialog(
          title: const Text('创建共享链接'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('文件: ${file.name}',
                  style: const TextStyle(fontWeight: FontWeight.w500)),
              const SizedBox(height: 16),
              TextField(
                controller: passwordController,
                decoration: const InputDecoration(
                  labelText: '密码保护（可选）',
                  border: OutlineInputBorder(),
                ),
                obscureText: true,
              ),
              const SizedBox(height: 16),
              DropdownButtonFormField<int>(
                initialValue: validDays,
                decoration: const InputDecoration(
                  labelText: '有效期',
                  border: OutlineInputBorder(),
                ),
                items: const [
                  DropdownMenuItem(value: 0, child: Text('永久有效')),
                  DropdownMenuItem(value: 1, child: Text('1 天')),
                  DropdownMenuItem(value: 7, child: Text('7 天')),
                  DropdownMenuItem(value: 30, child: Text('30 天')),
                ],
                onChanged: (value) {
                  setState(() => validDays = value ?? 0);
                },
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('取消'),
            ),
            FilledButton(
              onPressed: () {
                context.read<FileBloc>().add(FileCreateSharingLink(
                  path: file.path,
                  password: passwordController.text.isNotEmpty
                      ? passwordController.text
                      : null,
                  validDays: validDays,
                ));
                Navigator.pop(ctx);
              },
              child: const Text('创建'),
            ),
          ],
        ),
      ),
    );
  }

  // ===== 文件详情 =====

  void _showFileDetails(BuildContext context, FileItem file) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => DraggableScrollableSheet(
        initialChildSize: 0.5,
        minChildSize: 0.3,
        maxChildSize: 0.8,
        expand: false,
        builder: (ctx, scrollController) => Container(
          padding: const EdgeInsets.all(20),
          child: ListView(
            controller: scrollController,
            children: [
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: Theme.of(ctx).colorScheme.outlineVariant,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              const SizedBox(height: 20),
              Text(
                file.name,
                style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w600),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 24),
              _buildDetailRow('类型', file.isDir ? '文件夹' : _getFileType(file)),
              _buildDetailRow('路径', file.path),
              if (file.size != null) _buildDetailRow('大小', _formatSize(file.size!)),
              if (file.mtime != null)
                _buildDetailRow('修改时间', _formatDateTime(file.mtime!)),
              if (file.crtime != null)
                _buildDetailRow('创建时间', _formatDateTime(file.crtime!)),
              if (file.ownerUser != null) _buildDetailRow('所有者', file.ownerUser!),
              if (file.ownerGroup != null) _buildDetailRow('用户组', file.ownerGroup!),
              if (file.posix != null)
                _buildDetailRow('权限', _formatPermissions(file.posix!)),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildDetailRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 80,
            child: Text(
              label,
              style: TextStyle(
                color: Colors.grey[600],
                fontSize: 14,
              ),
            ),
          ),
          Expanded(
            child: Text(
              value,
              style: const TextStyle(fontSize: 14),
            ),
          ),
        ],
      ),
    );
  }

  String _getFileType(FileItem file) {
    final ext = file.extension;
    if (ext.isEmpty) return '未知类型';
    return '${ext.toUpperCase()} 文件';
  }

  String _formatDateTime(int timestamp) {
    final dt = DateTime.fromMillisecondsSinceEpoch(timestamp * 1000);
    return DateFormat('yyyy-MM-dd HH:mm:ss').format(dt);
  }

  String _formatPermissions(int posix) {
    // 转换 POSIX 权限为 rwxrwxrwx 格式
    final owner = ((posix >> 6) & 7);
    final group = ((posix >> 3) & 7);
    final other = posix & 7;
    return '${_permToString(owner)}${_permToString(group)}${_permToString(other)}';
  }

  String _permToString(int perm) {
    final r = (perm & 4) != 0 ? 'r' : '-';
    final w = (perm & 2) != 0 ? 'w' : '-';
    final x = (perm & 1) != 0 ? 'x' : '-';
    return '$r$w$x';
  }

  void _showRenameDialog(BuildContext context, FileItem file) {
    final controller = TextEditingController(text: file.name);
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('重命名'),
        content: TextField(
          controller: controller,
          autofocus: true,
          decoration: const InputDecoration(
            labelText: '新名称',
            border: OutlineInputBorder(),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () {
              final newName = controller.text.trim();
              if (newName.isNotEmpty && newName != file.name) {
                context.read<FileBloc>().add(FileRename(
                  path: file.path,
                  newName: newName,
                ));
              }
              Navigator.pop(ctx);
            },
            child: const Text('确定'),
          ),
        ],
      ),
    );
  }

  void _showDeleteConfirmDialog(BuildContext context, FileItem file) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('确认删除'),
        content: Text('确定要删除 "${file.name}" 吗？此操作不可撤销。'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () {
              context.read<FileBloc>().add(FileDelete(paths: [file.path]));
              Navigator.pop(ctx);
            },
            style: FilledButton.styleFrom(
              backgroundColor: const Color(0xFFEF4444),
            ),
            child: const Text('删除'),
          ),
        ],
      ),
    );
  }

  Future<void> _pickAndUploadFile(BuildContext context, FileListLoaded state) async {
    try {
      final result = await FilePicker.platform.pickFiles(
        allowMultiple: false,
        // withData: 保证所有平台（含 Web）都能拿到文件字节，
        // 避免依赖 dart:io 读取本地路径导致 Web 编译失败
        withData: true,
      );

      if (result == null || result.files.isEmpty) return;

      final file = result.files.first;
      final fileName = file.name;

      // 显示上传确认对话框
      if (context.mounted) {
        showDialog(
          context: context,
          builder: (ctx) => AlertDialog(
            title: const Text('上传文件'),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('文件名: $fileName'),
                const SizedBox(height: 8),
                Text('目标位置: ${state.currentName}'),
              ],
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('取消'),
              ),
              FilledButton(
                onPressed: () async {
                  Navigator.pop(ctx);
                  // 读取文件字节：withData: true 已保证所有平台都能拿到 bytes
                  final fileBytes = file.bytes;
                  if (fileBytes == null) {
                    if (context.mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(content: Text('读取文件失败')),
                      );
                    }
                    return;
                  }

                  if (context.mounted) {
                    context.read<FileBloc>().add(FileUpload(
                      destFolderPath: state.currentPath,
                      fileName: fileName,
                      fileBytes: fileBytes,
                    ));
                  }
                },
                child: const Text('上传'),
              ),
            ],
          ),
        );
      }
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('选择文件失败: $e')),
        );
      }
    }
  }

  Future<void> _downloadFile(BuildContext context, FileItem file) async {
    if (file.isDir) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('文件夹暂不支持下载')),
      );
      return;
    }

    final bloc = context.read<FileBloc>();

    // 构建下载 URL
    final downloadUrl = bloc.repository.getDownloadUrl(
      server: bloc.server,
      sid: bloc.sid,
      path: file.path,
    );

    try {
      // 真实下载：Web 用浏览器下载，移动端/桌面用 dio 保存到本地目录
      final result = await triggerDownload(
        url: downloadUrl,
        fileName: file.name,
      );
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              kIsWeb ? '已开始下载: ${file.name}' : '已保存到: $result',
            ),
          ),
        );
      }
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('下载失败: $e')),
        );
      }
    }
  }

  Future<void> _batchDownload(BuildContext context, FileListLoaded state) async {
    final files = state.files
        .where((f) => state.selectedPaths.contains(f.path) && !f.isDir)
        .toList();

    if (files.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('所选项目中没有可下载的文件')),
      );
      return;
    }

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('正在下载 ${files.length} 个文件...')),
    );

    // 逐个触发下载（await 顺序执行，确保每个都真实下载并有结果提示）
    for (final file in files) {
      await _downloadFile(context, file);
    }
  }

  void _showCreateFolderDialog(BuildContext context) {
    final controller = TextEditingController();
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('新建文件夹'),
        content: TextField(
          controller: controller,
          autofocus: true,
          decoration: const InputDecoration(
            labelText: '文件夹名称',
            border: OutlineInputBorder(),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () {
              final name = controller.text.trim();
              if (name.isNotEmpty) {
                context.read<FileBloc>().add(FileCreateFolder(name: name));
              }
              Navigator.pop(ctx);
            },
            child: const Text('创建'),
          ),
        ],
      ),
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

// ===== Folder Picker Page =====

class _FolderPickerPage extends StatefulWidget {
  final Function(String destFolder) onSelected;

  const _FolderPickerPage({required this.onSelected});

  @override
  State<_FolderPickerPage> createState() => _FolderPickerPageState();
}

class _FolderPickerPageState extends State<_FolderPickerPage> {
  late FileBloc _fileBloc;
  String? _currentPath;
  String _currentName = '选择目标文件夹';
  List<PathEntry> _breadcrumbs = [];

  @override
  void initState() {
    super.initState();
    _fileBloc = context.read<FileBloc>();
    _loadShares();
  }

  void _loadShares() {
    _fileBloc.add(FileLoadShares());
  }

  void _navigateTo(String path, String name) {
    if (_currentPath == null) {
      _breadcrumbs = [const PathEntry(path: '', name: '共享文件夹')];
    } else {
      _breadcrumbs.add(PathEntry(path: _currentPath!, name: _currentName));
    }
    _currentPath = path;
    _currentName = name;
    _fileBloc.add(FileNavigateTo(path: path, name: name));
  }

  void _navigateBack() {
    if (_breadcrumbs.isEmpty) {
      Navigator.pop(context);
      return;
    }
    final prev = _breadcrumbs.removeLast();
    _currentPath = prev.path.isEmpty ? null : prev.path;
    _currentName = prev.name;
    if (_currentPath == null) {
      _loadShares();
    } else {
      _fileBloc.add(FileNavigateTo(path: _currentPath!, name: _currentName));
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(_currentName),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          onPressed: () {
            if (_breadcrumbs.isNotEmpty) {
              setState(() => _navigateBack());
            } else {
              Navigator.pop(context);
            }
          },
        ),
      ),
      body: BlocBuilder<FileBloc, FileState>(
        builder: (context, state) {
          if (state is FileLoading) {
            return const Center(child: CircularProgressIndicator());
          }
          if (state is FileSharesLoaded) {
            return _buildShareList(state);
          }
          if (state is FileListLoaded) {
            return _buildFolderList(state);
          }
          return const Center(child: Text('加载中...'));
        },
      ),
      bottomNavigationBar: Container(
        padding: const EdgeInsets.all(16),
        child: FilledButton(
          onPressed: () {
            if (_currentPath != null) {
              widget.onSelected(_currentPath!);
              Navigator.pop(context);
            }
          },
          child: const Text('选择此处'),
        ),
      ),
    );
  }

  Widget _buildShareList(FileSharesLoaded state) {
    return ListView.builder(
      itemCount: state.shares.length,
      itemBuilder: (context, index) {
        final share = state.shares[index];
        return ListTile(
          leading: const Icon(Icons.folder, color: Color(0xFF2563EB)),
          title: Text(share.name),
          subtitle: Text(share.realPath ?? share.path),
          trailing: const Icon(Icons.chevron_right),
          onTap: () => setState(() => _navigateTo(share.path, share.name)),
        );
      },
    );
  }

  Widget _buildFolderList(FileListLoaded state) {
    final folders = state.files.where((f) => f.isDir).toList();
    if (folders.isEmpty) {
      return const Center(child: Text('此文件夹内没有子文件夹'));
    }
    return ListView.builder(
      itemCount: folders.length,
      itemBuilder: (context, index) {
        final folder = folders[index];
        return ListTile(
          leading: const Icon(Icons.folder, color: Color(0xFF2563EB)),
          title: Text(folder.name),
          trailing: const Icon(Icons.chevron_right),
          onTap: () => setState(() => _navigateTo(folder.path, folder.name)),
        );
      },
    );
  }
}
