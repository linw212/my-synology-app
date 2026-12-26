import '../../../shared/widgets/nas_problem.dart';
import '../../../shared/widgets/glass.dart';
import 'package:flutter/cupertino.dart' show CupertinoIcons;
import '../../../app/l10n.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/file/bloc/file_bloc.dart';

// ===== Folder Picker Page =====

class FolderPickerPage extends StatefulWidget {
  final Function(String destFolder) onSelected;

  const FolderPickerPage({super.key, required this.onSelected});

  @override
  State<FolderPickerPage> createState() => FolderPickerPageState();
}

class FolderPickerPageState extends State<FolderPickerPage> {
  late FileBloc _fileBloc;
  String? _currentPath;
  late String _currentName = context.tr('选择目标文件夹');
  List<PathEntry> _breadcrumbs = [];

  @override
  void initState() {
    super.initState();
    _fileBloc = context.read<FileBloc>();
  }

  void _loadShares() {
    _fileBloc.add(FileLoadShares());
  }

  void _navigateTo(String path, String name) {
    if (_currentPath == null) {
      _breadcrumbs = [PathEntry(path: '', name: context.tr('共享文件夹'))];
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
    return PopScope(
        canPop: _breadcrumbs.isEmpty,
        onPopInvokedWithResult: (didPop, _) {
          if (!didPop && _breadcrumbs.isNotEmpty) setState(_navigateBack);
        },
        child: GlassScaffold(
          appBar: GlassBar(
            title: Text(_currentName),
            leading: IconButton(
              icon: const Icon(CupertinoIcons.chevron_back),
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
              if (state is FileError) {
                return NasProblem(
                    message: state.message,
                    fullPage: true,
                    retry: () => context.read<FileBloc>().add(FileRefresh()));
              }
              if (state is FileSessionExpired) {
                return Center(child: Text(context.tr('登录已过期，请返回后刷新')));
              }
              return Center(child: Text(context.tr('加载中...')));
            },
          ),
          bottomNavigationBar: BlocBuilder<FileBloc, FileState>(
              builder: (context, state) => SafeArea(
                    top: false,
                    minimum: const EdgeInsets.all(16),
                    child: FilledButton(
                      onPressed: state is! FileListLoaded
                          ? null
                          : () {
                              if (_currentPath != null) {
                                widget.onSelected(_currentPath!);
                                Navigator.pop(context);
                              }
                            },
                      child: Text(context.tr('选择此处')),
                    ),
                  )),
        ));
  }

  Widget _buildShareList(FileSharesLoaded state) {
    return ListView.builder(
      padding: GlassLayout.page,
      itemCount: state.shares.length,
      itemBuilder: (context, index) {
        final share = state.shares[index];
        return GlassPanel(
            margin: GlassLayout.row,
            radius: 22,
            child: ListTile(
              leading: const GlassGlyph(
                  CupertinoIcons.folder_fill, Color(0xff1386ef)),
              title: Text(share.name,
                  maxLines: 2, overflow: TextOverflow.ellipsis),
              subtitle: Text(share.realPath ?? share.path,
                  maxLines: 1, overflow: TextOverflow.ellipsis),
              trailing: const Icon(CupertinoIcons.chevron_forward, size: 16),
              onTap: () => setState(() => _navigateTo(share.path, share.name)),
            ));
      },
    );
  }

  Widget _buildFolderList(FileListLoaded state) {
    final folders = state.files.where((f) => f.isDir).toList();
    if (folders.isEmpty && !state.hasMore) {
      return Center(child: Text(context.tr('此文件夹内没有子文件夹')));
    }
    return ListView.builder(
      padding: GlassLayout.page,
      itemCount: folders.length + (state.hasMore ? 1 : 0),
      itemBuilder: (context, index) {
        if (index == folders.length) {
          return TextButton(
              onPressed: () => _fileBloc.add(FileLoadMore()),
              child: Text(context.tr('加载更多')));
        }
        final folder = folders[index];
        return GlassPanel(
            margin: GlassLayout.row,
            radius: 22,
            child: ListTile(
              leading: const GlassGlyph(
                  CupertinoIcons.folder_fill, Color(0xff1386ef)),
              title: Text(folder.name,
                  maxLines: 2, overflow: TextOverflow.ellipsis),
              trailing: const Icon(CupertinoIcons.chevron_forward, size: 16),
              onTap: () =>
                  setState(() => _navigateTo(folder.path, folder.name)),
            ));
      },
    );
  }
}
