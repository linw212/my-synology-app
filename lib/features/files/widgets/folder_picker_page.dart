import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/file/bloc/file_bloc.dart';

// ===== Folder Picker Page =====

class FolderPickerPage extends StatefulWidget {
  final Function(String destFolder) onSelected;

  const FolderPickerPage({required this.onSelected});

  @override
  State<FolderPickerPage> createState() => FolderPickerPageState();
}

class FolderPickerPageState extends State<FolderPickerPage> {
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
