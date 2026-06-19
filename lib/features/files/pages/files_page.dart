import 'package:flutter/material.dart';

class FilesPage extends StatefulWidget {
  const FilesPage({super.key});

  @override
  State<FilesPage> createState() => _FilesPageState();
}

class _FilesPageState extends State<FilesPage> {
  bool _isGridView = false;
  
  // 模拟文件数据
  final List<Map<String, dynamic>> _files = [
    {'name': 'Documents', 'isdir': true, 'size': 0, 'mtime': 1718000000},
    {'name': 'Photos', 'isdir': true, 'size': 0, 'mtime': 1718000000},
    {'name': 'Videos', 'isdir': true, 'size': 0, 'mtime': 1718000000},
    {'name': 'Music', 'isdir': true, 'size': 0, 'mtime': 1718000000},
    {'name': 'report.pdf', 'isdir': false, 'size': 2048576, 'mtime': 1718000000},
    {'name': 'photo.jpg', 'isdir': false, 'size': 3145728, 'mtime': 1718000000},
    {'name': 'video.mp4', 'isdir': false, 'size': 1073741824, 'mtime': 1718000000},
    {'name': 'document.docx', 'isdir': false, 'size': 524288, 'mtime': 1718000000},
  ];

  String _formatSize(int bytes) {
    if (bytes < 1024) return '$bytes B';
    if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(1)} KB';
    if (bytes < 1024 * 1024 * 1024) return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
    return '${(bytes / (1024 * 1024 * 1024)).toStringAsFixed(1)} GB';
  }

  IconData _getFileIcon(String filename) {
    final ext = filename.split('.').last.toLowerCase();
    switch (ext) {
      case 'pdf':
        return Icons.picture_as_pdf;
      case 'doc':
      case 'docx':
        return Icons.description;
      case 'jpg':
      case 'jpeg':
      case 'png':
      case 'gif':
        return Icons.image;
      case 'mp4':
      case 'avi':
      case 'mkv':
        return Icons.video_file;
      case 'mp3':
      case 'wav':
        return Icons.audio_file;
      default:
        return Icons.insert_drive_file;
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('文件管理'),
        actions: [
          IconButton(
            icon: const Icon(Icons.search),
            onPressed: () {},
          ),
          IconButton(
            icon: Icon(_isGridView ? Icons.list : Icons.grid_view),
            onPressed: () {
              setState(() => _isGridView = !_isGridView);
            },
          ),
          IconButton(
            icon: const Icon(Icons.sort),
            onPressed: () {},
          ),
        ],
      ),
      body: _isGridView ? _buildGridView() : _buildListView(),
      floatingActionButton: FloatingActionButton(
        onPressed: () {},
        child: const Icon(Icons.create_new_folder),
      ),
    );
  }

  Widget _buildListView() {
    return ListView.builder(
      itemCount: _files.length,
      itemBuilder: (context, index) {
        final file = _files[index];
        final isDir = file['isdir'] as bool;
        
        return ListTile(
          leading: Icon(
            isDir ? Icons.folder : _getFileIcon(file['name']),
            color: isDir ? Colors.amber : Theme.of(context).colorScheme.primary,
            size: 32,
          ),
          title: Text(file['name']),
          subtitle: Text(
            isDir ? '文件夹' : _formatSize(file['size']),
          ),
          trailing: IconButton(
            icon: const Icon(Icons.more_vert),
            onPressed: () {},
          ),
          onTap: () {},
        );
      },
    );
  }

  Widget _buildGridView() {
    return GridView.builder(
      padding: const EdgeInsets.all(16),
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 3,
        mainAxisSpacing: 12,
        crossAxisSpacing: 12,
      ),
      itemCount: _files.length,
      itemBuilder: (context, index) {
        final file = _files[index];
        final isDir = file['isdir'] as bool;
        
        return Card(
          child: InkWell(
            onTap: () {},
            borderRadius: BorderRadius.circular(12),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(
                  isDir ? Icons.folder : _getFileIcon(file['name']),
                  size: 48,
                  color: isDir ? Colors.amber : Theme.of(context).colorScheme.primary,
                ),
                const SizedBox(height: 8),
                Text(
                  file['name'],
                  textAlign: TextAlign.center,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}
