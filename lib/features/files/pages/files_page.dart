import '../../../shared/widgets/nas_problem.dart';
import '../../../shared/widgets/glass.dart';
import 'package:flutter/cupertino.dart' show CupertinoIcons;
import '../../../app/l10n.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show Clipboard, ClipboardData;
import '../../../core/activity/activity_cubit.dart';
import '../widgets/background_tasks_page.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:intl/intl.dart';
import 'package:file_picker/file_picker.dart';

import '../../../core/file/bloc/file_bloc.dart';
import '../../../core/file/models/file_item.dart';
import '../../../shared/widgets/syno_thumbnail.dart';
import '../widgets/folder_picker_page.dart';
import '../../../core/utils/platform_download.dart';

class FilesPage extends StatefulWidget {
  const FilesPage({super.key});
  @override
  State<FilesPage> createState() => FilesPageState();
}

class FilesPageState extends State<FilesPage> {
  final _query = TextEditingController();
  @override
  void dispose() {
    _query.dispose();
    super.dispose();
  }

  bool handleBack() {
    FocusScope.of(context).unfocus();
    final bloc = context.read<FileBloc>();
    final state = bloc.state;
    if (state is FileListLoaded && state.isMultiSelectMode) {
      bloc.add(FileToggleMultiSelect());
    } else if (state is FileSearchLoaded || state is FileSearching) {
      _query.clear();
      bloc.add(FileSearchClear());
    } else if (state is FileListLoaded) {
      bloc.add(FileNavigateBack());
    } else if (state is FileSharingLinksLoaded || state is FileError) {
      _query.clear();
      bloc.add(FileRefresh());
    } else {
      return false;
    }
    return true;
  }

  @override
  Widget build(BuildContext context) {
    return BlocConsumer<FileBloc, FileState>(
      listenWhen: (_, state) => state is FileMessage,
      listener: (context, state) {
        final message = state as FileMessage;
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            content: Text(message.message),
            action: message.link == null
                ? null
                : SnackBarAction(
                    label: context.tr('复制链接'),
                    onPressed: () => Clipboard.setData(
                        ClipboardData(text: message.link!)))));
      },
      buildWhen: (_, state) => state is! FileMessage,
      builder: (context, state) {
        return Scaffold(
          backgroundColor: Colors.transparent,
          resizeToAvoidBottomInset: false,
          body: Column(
            children: [
              // 顶部导航栏
              _buildHeader(context, state),

              // 搜索栏
              if ((state is! FileListLoaded || !state.isMultiSelectMode) &&
                  state is! FileSharingLinksLoaded)
                _buildSearchBar(context),

              // 面包屑（仅文件列表模式）
              if (state is FileListLoaded && !state.isMultiSelectMode)
                _buildBreadcrumbs(context, state),

              if (state is FileSharesLoaded) _locations(context, state),
              // 工具栏
              if (state is FileSharesLoaded)
                _buildToolbar(context, state.total),
              if (state is FileListLoaded && !state.isMultiSelectMode)
                _buildToolbar(context, state.total, directory: state),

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
    final search = state is FileSearching || state is FileSearchLoaded;
    final multi = state is FileListLoaded && state.isMultiSelectMode;
    final links = state is FileSharingLinksLoaded;
    final back = state is FileListLoaded || search || links;
    if (multi) return _buildMultiSelectToolbar(context, state);
    return GlassHeading(
        search
            ? context.tr('搜索结果')
            : links
                ? context.tr('共享链接')
                : state is FileListLoaded
                    ? state.currentName
                    : context.tr('文件'),
        leading: !back
            ? null
            : GlassPanel(
                radius: 26,
                child: IconButton(
                    onPressed: handleBack,
                    tooltip:
                        MaterialLocalizations.of(context).backButtonTooltip,
                    icon: const Icon(CupertinoIcons.chevron_back))),
        actions: search || links
            ? []
            : [
                if (state is FileListLoaded)
                  PopupMenuButton<String>(
                      tooltip: context.tr('新建'),
                      icon: const Icon(CupertinoIcons.plus),
                      onSelected: (v) {
                        if (v == 'upload') {
                          _pickAndUploadFile(context, state);
                        } else {
                          _showCreateFolderDialog(context);
                        }
                      },
                      itemBuilder: (_) => [
                            _choice('upload', CupertinoIcons.cloud_upload,
                                context.english ? 'Upload file' : '上传文件'),
                            _choice('folder', CupertinoIcons.folder_badge_plus,
                                context.english ? 'New folder' : '新建文件夹')
                          ]),
                PopupMenuButton<String>(
                    icon: const Icon(CupertinoIcons.ellipsis),
                    tooltip: context.english ? 'More' : '更多操作',
                    onSelected: (v) async {
                      final bloc = context.read<FileBloc>();
                      switch (v) {
                        case 'select':
                          bloc.add(FileToggleMultiSelect());
                        case 'links':
                          bloc.add(FileLoadSharingLinks());
                        case 'tasks':
                          await Navigator.push(
                              context,
                              MaterialPageRoute(
                                  builder: (_) =>
                                      BackgroundTasksPage(bloc: bloc)));
                          if (mounted && bloc.state is FileListLoaded) {
                            bloc.add(FileRefresh());
                          }
                      }
                    },
                    itemBuilder: (_) => [
                          if (state is FileListLoaded) ...[
                            _choice('select', CupertinoIcons.checkmark_circle,
                                context.english ? 'Select' : '多选')
                          ],
                          _choice(
                              'links', CupertinoIcons.link, context.tr('共享链接')),
                          _choice(
                              'tasks', CupertinoIcons.clock, context.tr('后台任务'))
                        ])
              ]);
  }

  PopupMenuItem<String> _choice(String value, IconData icon, String label) =>
      PopupMenuItem(
          value: value,
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            Icon(icon, size: 21),
            const SizedBox(width: 12),
            Text(label)
          ]));

  // ===== Breadcrumbs =====

  Widget _buildBreadcrumbs(BuildContext context, FileListLoaded state) {
    return Container(
      alignment: Alignment.centerLeft,
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 0),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          children: [
            GestureDetector(
              onTap: () => context.read<FileBloc>().add(FileLoadShares()),
              child: Text(
                context.tr('共享文件夹'),
                style: TextStyle(
                  fontSize: 12,
                  color: Theme.of(context).colorScheme.primary,
                ),
              ),
            ),
            ...state.breadcrumbs.skip(1).map((entry) => Row(
                  children: [
                    Text(' / ',
                        style: TextStyle(
                          fontSize: 12,
                          color: Theme.of(context).colorScheme.onSurfaceVariant,
                        )),
                    GestureDetector(
                      onTap: () {
                        context.read<FileBloc>().add(
                            FileNavigateTo(path: entry.path, name: entry.name));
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
    return Padding(
        padding: const EdgeInsets.fromLTRB(18, 0, 18, 4),
        child: ValueListenableBuilder(
            valueListenable: _query,
            builder: (context, text, _) => TextField(
                controller: _query,
                textInputAction: TextInputAction.search,
                decoration: InputDecoration(
                    prefixIcon: const Icon(CupertinoIcons.search, size: 20),
                    hintText: context.tr('搜索文件和文件夹'),
                    contentPadding: const EdgeInsets.symmetric(
                        horizontal: 12, vertical: 11),
                    suffixIcon: text.text.isEmpty
                        ? null
                        : IconButton(
                            tooltip: context.tr('清空'),
                            icon: const Icon(CupertinoIcons.xmark_circle_fill,
                                size: 19),
                            onPressed: () {
                              _query.clear();
                              final state = context.read<FileBloc>().state;
                              if (state is FileSearching ||
                                  state is FileSearchLoaded) {
                                handleBack();
                              }
                            })),
                onSubmitted: (value) {
                  if (value.trim().isNotEmpty) {
                    context
                        .read<FileBloc>()
                        .add(FileSearchStart(keyword: value.trim()));
                  }
                })));
  }

  // ===== Toolbar =====

  Widget _locations(BuildContext context, FileSharesLoaded state) {
    final labels = {
      'home': context.english ? 'Personal' : '个人空间',
      'photo': context.english ? 'Photos' : '照片',
      'music': context.english ? 'Music' : '音乐',
      'video': context.english ? 'Videos' : '视频',
      'downloads': context.english ? 'Downloads' : '下载',
    };
    final locations = state.shares
        .where((share) => labels.containsKey(share.name.toLowerCase()));
    if (locations.isEmpty) return const SizedBox.shrink();
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.fromLTRB(18, 8, 10, 0),
      child: Row(children: [
        for (final share in locations)
          GlassPanel(
              radius: 22,
              margin: const EdgeInsets.only(right: 8),
              child: TextButton.icon(
                icon: const Icon(CupertinoIcons.folder, size: 18),
                label: Text(labels[share.name.toLowerCase()]!),
                onPressed: () => context
                    .read<FileBloc>()
                    .add(FileNavigateTo(path: share.path, name: share.name)),
              )),
      ]),
    );
  }

  Widget _buildToolbar(BuildContext context, int total,
      {FileListLoaded? directory}) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 4, 12, 0),
      child: Row(children: [
        Expanded(
            child: Text(context.english ? '$total items' : '共 $total 个项目',
                style: TextStyle(
                    fontSize: 13,
                    color: Theme.of(context).colorScheme.onSurfaceVariant))),
        if (directory != null) ...[
          IconButton(
              tooltip: context.english ? 'Sort' : '排序',
              icon: const Icon(CupertinoIcons.arrow_up_arrow_down, size: 20),
              onPressed: () => _showSortMenu(context)),
          IconButton(
              tooltip: directory.isGridView
                  ? (context.english ? 'List' : '列表视图')
                  : (context.english ? 'Grid' : '网格视图'),
              icon: Icon(
                  directory.isGridView
                      ? CupertinoIcons.list_bullet
                      : CupertinoIcons.square_grid_2x2,
                  size: 20),
              onPressed: () =>
                  context.read<FileBloc>().add(FileToggleViewMode())),
        ] else
          const SizedBox(height: 38),
      ]),
    );
  }

  void _showSortMenu(BuildContext context) {
    final bloc = context.read<FileBloc>();
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(context.tr('排序方式'),
                style:
                    const TextStyle(fontSize: 18, fontWeight: FontWeight.w600)),
            const SizedBox(height: 16),
            _sortOption(ctx, bloc, context.tr('名称'), 'name', 'asc'),
            _sortOption(ctx, bloc, context.tr('大小'), 'size', 'asc'),
            _sortOption(ctx, bloc, context.tr('日期（新→旧）'), 'mtime', 'desc'),
            _sortOption(ctx, bloc, context.tr('类型'), 'type', 'asc'),
            _sortOption(ctx, bloc, context.tr('名称（倒序）'), 'name', 'desc'),
            _sortOption(ctx, bloc, context.tr('大小（大→小）'), 'size', 'desc'),
            _sortOption(ctx, bloc, context.tr('日期（旧→新）'), 'mtime', 'asc'),
            _sortOption(ctx, bloc, context.tr('类型（倒序）'), 'type', 'desc'),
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
    return Padding(
        padding: const EdgeInsets.fromLTRB(18, 14, 18, 12),
        child: Row(children: [
          GlassPanel(
              radius: 24,
              child: IconButton(
                  tooltip: context.tr('取消'),
                  onPressed: handleBack,
                  icon: const Icon(CupertinoIcons.xmark))),
          Expanded(
              child: Text(
                  context.english
                      ? '$selectedCount selected'
                      : '已选择 $selectedCount 项',
                  textAlign: TextAlign.center,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.titleMedium)),
          TextButton(
              onPressed: () => context.read<FileBloc>().add(FileSelectAll()),
              child: Text(context.tr('全选')))
        ]));
  }

  // ===== Bottom Action Bar (Multi-Select) =====

  Widget _buildMultiSelectActions(BuildContext context, FileListLoaded state) {
    if (!state.isMultiSelectMode || state.selectedPaths.isEmpty) {
      return const SizedBox.shrink();
    }
    return GlassPanel(
      blur: true,
      radius: 34,
      margin: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 8),
      child: SafeArea(
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceAround,
          children: [
            _buildActionButton(
              context,
              icon: CupertinoIcons.doc_on_doc,
              label: context.tr('复制'),
              onTap: () => _showCopyMoveDialog(context, state, isMove: false),
            ),
            _buildActionButton(
              context,
              icon: CupertinoIcons.folder,
              label: context.tr('移动'),
              onTap: () => _showCopyMoveDialog(context, state, isMove: true),
            ),
            _buildActionButton(
              context,
              icon: CupertinoIcons.arrow_down_to_line_alt,
              label: context.tr('下载'),
              onTap: () => _batchDownload(context, state),
            ),
            _buildActionButton(
              context,
              icon: CupertinoIcons.trash,
              label: context.tr('删除'),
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
    return Expanded(
        child: InkWell(
      borderRadius: BorderRadius.circular(20),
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
    ));
  }

  void _showBatchDeleteDialog(BuildContext context, FileListLoaded state) {
    final count = state.selectedPaths.length;
    showDialog(
      context: context,
      builder: (ctx) => GlassAlert(
        title: Text(context.tr('确认删除')),
        content: Text(context.english
            ? 'Permanently delete $count items?'
            : '确定要删除选中的 $count 个项目吗？此操作不可撤销。'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text(context.tr('取消')),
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
            child: Text(context.tr('删除')),
          ),
        ],
      ),
    );
  }

  void _showFolderPicker(BuildContext context, List<String> paths,
      {required bool isMove}) {
    final source = context.read<FileBloc>();
    Navigator.push(
        context,
        MaterialPageRoute(
            builder: (_) => BlocProvider(
                create: (_) => FileBloc(
                    repository: source.repository,
                    server: source.server,
                    sid: source.sid),
                child: FolderPickerPage(onSelected: (destFolder) {
                  if (source.isClosed) return;
                  source.add(isMove
                      ? FileMoveTo(paths: paths, destFolder: destFolder)
                      : FileCopy(paths: paths, destFolder: destFolder));
                }))));
  }

  void _showCopyMoveDialog(BuildContext context, FileListLoaded state,
      {required bool isMove}) {
    _showFolderPicker(context, state.selectedPaths.toList(), isMove: isMove);
  }

  // ===== Content Router =====

  Widget _buildContent(BuildContext context, FileState state) {
    if (state is FileLoading) {
      return const Center(child: CircularProgressIndicator());
    }
    if (state is FileSharingLinksLoaded) {
      if (state.links.isEmpty) return Center(child: Text(context.tr('暂无共享链接')));
      return ListView(children: [
        ListTile(title: Text(context.tr('共享链接'))),
        for (final link in state.links)
          ListTile(
            title: Text(link.path, overflow: TextOverflow.ellipsis),
            subtitle: Text(
                [
                  if (link.hasPassword)
                    context.english ? 'Password protected' : '密码保护',
                  if (link.isExpired)
                    context.english ? 'Expired' : '已过期'
                  else if (link.isPermanent)
                    context.tr('永久有效')
                  else if (link.expireDate != null)
                    '${context.tr('有效期')} ${DateFormat('yyyy-MM-dd').format(link.expireDate!)}',
                  if (link.expireTime == null && link.url != null) link.url!,
                ].join(' · '),
                maxLines: 2,
                overflow: TextOverflow.ellipsis),
            trailing: Row(mainAxisSize: MainAxisSize.min, children: [
              IconButton(
                  tooltip: context.tr('复制链接'),
                  onPressed: link.url == null || link.isExpired
                      ? null
                      : () {
                          Clipboard.setData(ClipboardData(text: link.url!));
                          ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(content: Text(context.tr('链接已复制'))));
                        },
                  icon: const Icon(CupertinoIcons.doc_on_doc)),
              IconButton(
                  tooltip: context.tr('撤销共享'),
                  onPressed: () async {
                    final ok = await showDialog<bool>(
                        context: context,
                        builder: (ctx) => GlassAlert(
                                title: Text(context.tr('撤销共享？')),
                                content: Text(link.path),
                                actions: [
                                  TextButton(
                                      onPressed: () => Navigator.pop(ctx),
                                      child: Text(context.tr('取消'))),
                                  FilledButton(
                                      onPressed: () => Navigator.pop(ctx, true),
                                      child: Text(context.tr('撤销'))),
                                ]));
                    if (ok == true && context.mounted) {
                      context
                          .read<FileBloc>()
                          .add(FileDeleteSharingLink(linkId: link.id));
                    }
                  },
                  icon: const Icon(CupertinoIcons.link)),
            ]),
          ),
      ]);
    }
    if (state is FileUploading) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            CircularProgressIndicator(
                value: state.progress > 0 && state.progress < 1
                    ? state.progress
                    : null),
            const SizedBox(height: 12),
            Text(context.english
                ? 'Uploading ${state.fileName}'
                : '正在上传: ${state.fileName}'),
            const SizedBox(height: 8),
            LinearProgressIndicator(value: state.progress),
            Text(state.progress == 1
                ? context.tr('正在等待 NAS 确认')
                : '${(state.progress * 100).round()}%'),
            TextButton(
                onPressed: context.read<FileBloc>().cancelUpload,
                child: Text(context.tr('取消上传'))),
          ],
        ),
      );
    }
    if (state is FileSearching) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const CircularProgressIndicator(),
            const SizedBox(height: 12),
            Text(context.tr('搜索中...')),
          ],
        ),
      );
    }
    if (state is FileSearchLoaded) {
      return _buildSearchResults(context, state);
    }
    if (state is FileError) {
      return NasProblem(
          message: state.message,
          fullPage: true,
          retry: () =>
              context.read<FileBloc>().add(state.retry ?? FileRefresh()));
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
              Icon(CupertinoIcons.search,
                  size: 16,
                  color: Theme.of(context).colorScheme.onSurfaceVariant),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  context.english
                      ? '“${state.keyword}” · ${state.total} results'
                      : '搜索 "${state.keyword}" - ${state.total} 个结果',
                  style: TextStyle(
                    fontSize: 13,
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
              TextButton.icon(
                onPressed: () {
                  handleBack();
                },
                icon: const Icon(CupertinoIcons.xmark, size: 16),
                label: Text(context.tr('清除搜索')),
                style: TextButton.styleFrom(
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  minimumSize: Size.zero,
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
              ),
            ],
          ),
        ),
        if (!state.finished) const LinearProgressIndicator(),
        // 搜索结果列表
        Expanded(
          child: state.files.isEmpty
              ? Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(CupertinoIcons.search,
                          size: 48,
                          color:
                              Theme.of(context).colorScheme.onSurfaceVariant),
                      const SizedBox(height: 12),
                      Text(context.english
                          ? 'No matches for “${state.keyword}”'
                          : '没有找到 "${state.keyword}" 相关文件'),
                    ],
                  ),
                )
              : RefreshIndicator.adaptive(
                  onRefresh: () =>
                      _reload(FileSearchStart(keyword: state.keyword)),
                  child: ListView.builder(
                    padding: GlassLayout.list,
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

  Future<void> _reload(FileEvent event) async {
    final bloc = context.read<FileBloc>();
    final done = bloc.stream.firstWhere(
        (s) => s is! FileLoading && s is! FileSearching && s is! FileMessage,
        orElse: () => bloc.state);
    bloc.add(event);
    await done;
  }

  // ===== Shared Folders List =====

  Widget _buildShareList(BuildContext context, FileSharesLoaded state) {
    if (state.shares.isEmpty) {
      return Center(child: Text(context.tr('没有共享文件夹')));
    }
    return RefreshIndicator.adaptive(
      onRefresh: () => _reload(FileRefresh()),
      child: ListView.builder(
        key: const PageStorageKey('files:shares'),
        padding: GlassLayout.list,
        itemCount: state.shares.length,
        itemBuilder: (context, index) {
          final share = state.shares[index];
          return _buildShareRow(context, share);
        },
      ),
    );
  }

  Widget _buildShareRow(BuildContext context, SharedFolder share) {
    return GlassPanel(
      margin: GlassLayout.row,
      radius: 20,
      child: InkWell(
        onTap: () {
          context.read<FileBloc>().add(FileNavigateTo(
                path: share.path,
                name: share.name,
              ));
        },
        child: Container(
          padding: GlassLayout.rowPadding,
          child: Row(
            children: [
              const GlassGlyph(CupertinoIcons.folder_fill, Color(0xff1386ef),
                  size: 42),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(share.name,
                        style: const TextStyle(
                            fontSize: 15, fontWeight: FontWeight.w500),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis),
                    if (share.realPath != null ||
                        share.shareRight != null ||
                        share.owner != null) ...[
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
                    ]
                  ],
                ),
              ),
              Icon(CupertinoIcons.chevron_forward,
                  size: 16,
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
      return Center(child: Text(context.tr('此文件夹为空')));
    }
    return RefreshIndicator.adaptive(
      onRefresh: () => _reload(FileRefresh()),
      child: ListView.builder(
        key: PageStorageKey(
            'files:list:${state.currentPath}:${state.sortBy}:${state.sortDirection}'),
        padding: GlassLayout.list,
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
      return Center(child: Text(context.tr('此文件夹为空')));
    }
    return RefreshIndicator.adaptive(
      onRefresh: () => _reload(FileRefresh()),
      child: GridView.builder(
        key: PageStorageKey(
            'files:grid:${state.currentPath}:${state.sortBy}:${state.sortDirection}'),
        padding: GlassLayout.list,
        gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: MediaQuery.sizeOf(context).width < 355 ||
                  MediaQuery.textScalerOf(context).scale(14) > 18
              ? 2
              : 3,
          mainAxisSpacing: 12,
          crossAxisSpacing: 12,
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

  Widget _buildGridItem(
      BuildContext context, FileItem file, FileListLoaded state) {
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
        } else {
          _showFileMenu(context, file);
        }
      },
      onLongPress: () {
        if (!state.isMultiSelectMode) {
          context.read<FileBloc>().add(FileToggleMultiSelect());
          context.read<FileBloc>().add(FileToggleSelection(path: file.path));
        }
      },
      child: GlassPanel(
          radius: 20,
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: isSelected
                  ? Theme.of(context)
                      .colorScheme
                      .primaryContainer
                      .withValues(alpha: .65)
                  : null,
              borderRadius: BorderRadius.circular(20),
              border: isSelected
                  ? Border.all(
                      color: Theme.of(context).colorScheme.primary, width: 2)
                  : null,
            ),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                // 缩略图或图标
                Expanded(
                  child: Container(
                    margin: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color:
                          file.isDir ? Colors.transparent : _fileIconBg(file),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: file.isDir
                        ? const Icon(CupertinoIcons.folder_fill,
                            color: Color(0xff1386ef), size: 38)
                        : _buildThumbnail(context, file),
                  ),
                ),
                // 文件名
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  child: Text(
                    file.name,
                    style: const TextStyle(
                        fontSize: 12, fontWeight: FontWeight.w500),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.center,
                  ),
                ),
                const SizedBox(height: 10),
              ],
            ),
          )),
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
      return const GlassGlyph(CupertinoIcons.folder_fill, Color(0xff1386ef),
          size: 42);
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

  Widget _buildFileRow(
      BuildContext context, FileItem file, FileListLoaded state) {
    final isSelected = state.selectedPaths.contains(file.path);
    return GlassPanel(
        margin: GlassLayout.row,
        radius: 18,
        child: Material(
          color: isSelected
              ? Theme.of(context).colorScheme.primaryContainer.withAlpha(128)
              : Colors.transparent,
          child: InkWell(
            onTap: () {
              if (state.isMultiSelectMode) {
                context
                    .read<FileBloc>()
                    .add(FileToggleSelection(path: file.path));
              } else if (file.isDir) {
                context.read<FileBloc>().add(FileNavigateTo(
                      path: file.path,
                      name: file.name,
                    ));
              } else {
                _showFileMenu(context, file);
              }
            },
            onLongPress: () {
              if (!state.isMultiSelectMode) {
                context.read<FileBloc>().add(FileToggleMultiSelect());
                context
                    .read<FileBloc>()
                    .add(FileToggleSelection(path: file.path));
              }
            },
            child: Container(
              padding: GlassLayout.rowPadding,
              child: Row(
                children: [
                  // 多选模式下显示复选框
                  if (state.isMultiSelectMode) ...[
                    Icon(
                      isSelected
                          ? CupertinoIcons.checkmark_circle_fill
                          : CupertinoIcons.circle,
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
                            color:
                                Theme.of(context).colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),

                  // 非多选模式下显示更多按钮
                  if (!state.isMultiSelectMode)
                    IconButton(
                        tooltip: context.english ? 'More' : '更多操作',
                        onPressed: () => _showFileMenu(context, file),
                        icon: const Icon(CupertinoIcons.ellipsis, size: 21)),
                ],
              ),
            ),
          ),
        ));
  }

  // ===== Simple File Row (for search results) =====

  Widget _buildSimpleFileRow(BuildContext context, FileItem file) {
    return GlassPanel(
      radius: 20,
      margin: GlassLayout.row,
      child: InkWell(
        onTap: () {
          if (file.isDir) {
            _query.clear();
            context.read<FileBloc>().add(FileNavigateTo(
                  path: file.path,
                  name: file.name,
                ));
          } else {
            _showFileMenu(context, file);
          }
        },
        child: Container(
          padding: GlassLayout.rowPadding,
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
      isScrollControlled: true,
      builder: (ctx) => SingleChildScrollView(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 16),
              child: Text(file.name,
                  style: const TextStyle(
                      fontSize: 16, fontWeight: FontWeight.w600),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis),
            ),
            if (file.isDir)
              _menuItem(ctx, CupertinoIcons.folder, context.tr('打开'), () {
                Navigator.pop(ctx);
                context.read<FileBloc>().add(FileNavigateTo(
                      path: file.path,
                      name: file.name,
                    ));
              }),
            _menuItem(
                ctx, CupertinoIcons.arrow_down_to_line_alt, context.tr('下载'),
                () {
              Navigator.pop(ctx);
              _downloadFile(context, file);
            }),
            const Divider(height: 1),
            _menuItem(ctx, CupertinoIcons.doc_on_doc, context.tr('复制'), () {
              Navigator.pop(ctx);
              _showFolderPicker(context, [file.path], isMove: false);
            }),
            _menuItem(ctx, CupertinoIcons.folder, context.tr('移动'), () {
              Navigator.pop(ctx);
              _showFolderPicker(context, [file.path], isMove: true);
            }),
            _menuItem(ctx, CupertinoIcons.pencil, context.tr('重命名'), () {
              Navigator.pop(ctx);
              _showRenameDialog(context, file);
            }),
            _menuItem(ctx, CupertinoIcons.square_arrow_up, context.tr('共享链接'),
                () {
              Navigator.pop(ctx);
              _showCreateSharingLinkDialog(context, file);
            }),
            const Divider(height: 1),
            _menuItem(ctx, CupertinoIcons.trash, context.tr('删除'), () {
              Navigator.pop(ctx);
              _showDeleteConfirmDialog(context, file);
            }, isDestructive: true),
            _menuItem(ctx, CupertinoIcons.info_circle, context.tr('属性'), () {
              Navigator.pop(ctx);
              _showFileDetails(context, file);
            }),
          ],
        ),
      ),
    );
  }

  Widget _menuItem(
      BuildContext ctx, IconData icon, String label, VoidCallback onTap,
      {bool isDestructive = false}) {
    return ListTile(
      leading: Icon(icon,
          color: isDestructive
              ? const Color(0xFFEF4444)
              : Theme.of(ctx).colorScheme.onSurfaceVariant,
          size: 22),
      title: Text(label,
          style:
              TextStyle(color: isDestructive ? const Color(0xFFEF4444) : null)),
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
        builder: (ctx, setState) => GlassAlert(
          title: Text(context.tr('创建共享链接')),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(context.english ? 'File · ${file.name}' : '文件: ${file.name}',
                  style: const TextStyle(fontWeight: FontWeight.w500)),
              const SizedBox(height: 16),
              TextField(
                controller: passwordController,
                maxLength: 16,
                decoration: InputDecoration(
                  labelText: context.tr('密码保护（可选）'),
                  border: const OutlineInputBorder(),
                ),
                obscureText: true,
              ),
              const SizedBox(height: 16),
              DropdownButtonFormField<int>(
                initialValue: validDays,
                decoration: InputDecoration(
                  labelText: context.tr('有效期'),
                  border: const OutlineInputBorder(),
                ),
                items: [
                  DropdownMenuItem(value: 0, child: Text(context.tr('永久有效'))),
                  DropdownMenuItem(value: 1, child: Text(context.tr('1 天'))),
                  DropdownMenuItem(value: 7, child: Text(context.tr('7 天'))),
                  DropdownMenuItem(value: 30, child: Text(context.tr('30 天'))),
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
              child: Text(context.tr('取消')),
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
              child: Text(context.tr('创建')),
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
                style:
                    const TextStyle(fontSize: 18, fontWeight: FontWeight.w600),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 24),
              _buildDetailRow(context.tr('类型'),
                  file.isDir ? context.tr('文件夹') : _getFileType(context, file)),
              _buildDetailRow(context.tr('路径'), file.path),
              if (file.size != null)
                _buildDetailRow(context.tr('大小'), _formatSize(file.size!)),
              if (file.mtime != null)
                _buildDetailRow(
                    context.tr('修改时间'), _formatDateTime(file.mtime!)),
              if (file.crtime != null)
                _buildDetailRow(
                    context.tr('创建时间'), _formatDateTime(file.crtime!)),
              if (file.ownerUser != null)
                _buildDetailRow(context.tr('所有者'), file.ownerUser!),
              if (file.ownerGroup != null)
                _buildDetailRow(context.tr('用户组'), file.ownerGroup!),
              if (file.posix != null)
                _buildDetailRow(
                    context.tr('权限'), _formatPermissions(file.posix!)),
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
                color: Theme.of(context).colorScheme.onSurfaceVariant,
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

  String _getFileType(BuildContext context, FileItem file) {
    final ext = file.extension;
    if (ext.isEmpty) return context.tr('未知类型');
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
      builder: (ctx) => GlassAlert(
        title: Text(context.tr('重命名')),
        content: TextField(
          controller: controller,
          autofocus: true,
          decoration: InputDecoration(
            labelText: context.tr('新名称'),
            border: const OutlineInputBorder(),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text(context.tr('取消')),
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
            child: Text(context.tr('确定')),
          ),
        ],
      ),
    );
  }

  void _showDeleteConfirmDialog(BuildContext context, FileItem file) {
    showDialog(
      context: context,
      builder: (ctx) => GlassAlert(
        title: Text(context.tr('确认删除')),
        content: Text(context.english
            ? 'Permanently delete “${file.name}”?'
            : '确定要删除 "${file.name}" 吗？此操作不可撤销。'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text(context.tr('取消')),
          ),
          FilledButton(
            onPressed: () {
              context.read<FileBloc>().add(FileDelete(paths: [file.path]));
              Navigator.pop(ctx);
            },
            style: FilledButton.styleFrom(
              backgroundColor: const Color(0xFFEF4444),
            ),
            child: Text(context.tr('删除')),
          ),
        ],
      ),
    );
  }

  Future<void> _pickAndUploadFile(
      BuildContext context, FileListLoaded state) async {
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
          builder: (ctx) => GlassAlert(
            title: Text(context.tr('上传文件')),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(context.english ? 'File · $fileName' : '文件名: $fileName'),
                const SizedBox(height: 8),
                Text(context.english
                    ? 'Destination · ${state.currentName}'
                    : '目标位置: ${state.currentName}'),
              ],
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: Text(context.tr('取消')),
              ),
              FilledButton(
                onPressed: () async {
                  Navigator.pop(ctx);
                  // 读取文件字节：withData: true 已保证所有平台都能拿到 bytes
                  final fileBytes = file.bytes;
                  if (fileBytes == null) {
                    if (context.mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(content: Text(context.tr('读取文件失败'))),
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
                child: Text(context.tr('上传')),
              ),
            ],
          ),
        );
      }
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('选择文件失败，请检查文件访问权限')),
        );
      }
    }
  }

  Future<void> _downloadFile(BuildContext context, FileItem file) =>
      _download(context, [file]);

  Future<void> _batchDownload(BuildContext context, FileListLoaded state) =>
      _download(
          context,
          state.files
              .where((file) => state.selectedPaths.contains(file.path))
              .toList());

  Future<void> _download(BuildContext context, List<FileItem> files) async {
    if (files.isEmpty) return;
    final bloc = context.read<FileBloc>();
    final name = files.length > 1
        ? 'NAS-${DateTime.now().millisecondsSinceEpoch}.zip'
        : files.first.isDir
            ? '${files.first.name}.zip'
            : files.first.name;
    final url = bloc.repository.getDownloadUrl(
        server: bloc.server,
        sid: bloc.sid,
        path: files.first.path,
        paths: files.map((f) => f.path).toList());
    try {
      final result = await triggerDownload(url: url, fileName: name);
      if (!context.mounted) return;
      context.read<ActivityCubit?>()?.record('下载 $name');
      ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(kIsWeb ? '已交给浏览器下载 $name' : '已保存至 $result')));
    } catch (_) {
      if (context.mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(context.tr('下载失败，请检查权限或网络'))));
      }
    }
  }

  void _showCreateFolderDialog(BuildContext context) {
    final controller = TextEditingController();
    showDialog(
      context: context,
      builder: (ctx) => GlassAlert(
        title: Text(context.tr('新建文件夹')),
        content: TextField(
          controller: controller,
          autofocus: true,
          decoration: InputDecoration(
            labelText: context.tr('文件夹名称'),
            border: const OutlineInputBorder(),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text(context.tr('取消')),
          ),
          FilledButton(
            onPressed: () {
              final name = controller.text.trim();
              if (name.isNotEmpty) {
                context.read<FileBloc>().add(FileCreateFolder(name: name));
              }
              Navigator.pop(ctx);
            },
            child: Text(context.tr('创建')),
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
    if (parts.isEmpty && !file.isDir && file.extension.isNotEmpty) {
      return file.extension.toUpperCase();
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
        return CupertinoIcons.doc_richtext;
      case 'doc':
      case 'docx':
        return CupertinoIcons.doc_text;
      case 'xls':
      case 'xlsx':
        return CupertinoIcons.table;
      case 'ppt':
      case 'pptx':
        return CupertinoIcons.play_rectangle;
      case 'jpg':
      case 'jpeg':
      case 'png':
      case 'gif':
      case 'webp':
      case 'heic':
        return CupertinoIcons.photo_fill;
      case 'mp4':
      case 'avi':
      case 'mkv':
      case 'mov':
        return CupertinoIcons.film;
      case 'mp3':
      case 'wav':
      case 'flac':
        return CupertinoIcons.music_note;
      case 'zip':
      case 'rar':
      case '7z':
      case 'tar':
      case 'gz':
        return CupertinoIcons.archivebox;
      default:
        return CupertinoIcons.doc;
    }
  }

  Color _fileIconBg(FileItem file) =>
      _fileIconColor(file).withValues(alpha: isNight(context) ? .19 : .1);
  Color _fileIconColor(FileItem file) {
    final color = _baseIconColor(file);
    return isNight(context) ? Color.lerp(color, Colors.white, .38)! : color;
  }

  Color _baseIconColor(FileItem file) {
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
