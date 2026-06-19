import 'package:flutter/material.dart';

class FilesPage extends StatefulWidget {
  const FilesPage({super.key});

  @override
  State<FilesPage> createState() => _FilesPageState();
}

class _FilesPageState extends State<FilesPage> {
  bool _isGridView = false;
  String _sortBy = 'name';
  
  // 模拟文件数据
  final List<Map<String, dynamic>> _files = [
    {'name': '项目文档', 'isdir': true, 'size': 0, 'mtime': '2026/06/15', 'count': 12},
    {'name': '照片备份', 'isdir': true, 'size': 0, 'mtime': '2026/05/20', 'count': 1234},
    {'name': 'ubuntu-32x32.png', 'isdir': false, 'size': 45000, 'mtime': '2026/05/03'},
    {'name': 'Java-林万-本科-7年-简历.doc', 'isdir': false, 'size': 128000, 'mtime': '2026/04/21'},
    {'name': 'Synology_SSO_API_Guide.pdf', 'isdir': false, 'size': 2100000, 'mtime': '2026/03/24'},
    {'name': '演示视频.mp4', 'isdir': false, 'size': 1200000000, 'mtime': '2026/03/15'},
    {'name': 'project-backup.zip', 'isdir': false, 'size': 456000000, 'mtime': '2026/02/28'},
  ];

  String _formatSize(int bytes) {
    if (bytes < 1024) return '$bytes B';
    if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(0)} KB';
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
        return Icons.image;
      case 'mp4':
      case 'avi':
      case 'mkv':
        return Icons.video_file;
      case 'mp3':
      case 'wav':
        return Icons.audio_file;
      case 'zip':
      case 'rar':
      case '7z':
        return Icons.archive;
      default:
        return Icons.insert_drive_file;
    }
  }

  Color _getFileIconBg(String filename) {
    final ext = filename.split('.').last.toLowerCase();
    switch (ext) {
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
        return const Color(0xFFD1FAE5);
      case 'mp4':
      case 'avi':
      case 'mkv':
        return const Color(0xFFFEE2E2);
      case 'mp3':
      case 'wav':
        return const Color(0xFFFEF3C7);
      case 'zip':
      case 'rar':
      case '7z':
        return const Color(0xFFFEF3C7);
      default:
        return const Color(0xFFEFF6FF);
    }
  }

  Color _getFileIconColor(String filename) {
    final ext = filename.split('.').last.toLowerCase();
    switch (ext) {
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
        return const Color(0xFF059669);
      case 'mp4':
      case 'avi':
      case 'mkv':
        return const Color(0xFFDC2626);
      case 'mp3':
      case 'wav':
        return const Color(0xFFD97706);
      case 'zip':
      case 'rar':
      case '7z':
        return const Color(0xFFD97706);
      default:
        return const Color(0xFF2563EB);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Column(
        children: [
          // 顶部导航栏
          _buildHeader(context),
          
          // 搜索栏
          _buildSearchBar(context),
          
          // 工具栏
          _buildToolbar(context),
          
          // 文件列表
          Expanded(
            child: _isGridView ? _buildGridView() : _buildListView(),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton(
        onPressed: () {},
        backgroundColor: const Color(0xFF2563EB),
        child: const Icon(Icons.add, color: Colors.white),
      ),
    );
  }

  Widget _buildHeader(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(20, 56, 20, 0),
      child: Row(
        children: [
          const Expanded(
            child: Text(
              '文件',
              style: TextStyle(
                fontSize: 26,
                fontWeight: FontWeight.w700,
                letterSpacing: -0.5,
              ),
            ),
          ),
          // 通知按钮
          _buildHeaderButton(context, Icons.notifications_outlined),
          // 任务按钮（上下箭头）
          _buildHeaderButton(context, Icons.swap_vert),
          // 更多按钮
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
      decoration: BoxDecoration(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Icon(icon, color: Theme.of(context).colorScheme.onSurfaceVariant),
    );
  }

  Widget _buildSearchBar(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 0),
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
            Icon(
              Icons.search,
              color: Theme.of(context).colorScheme.onSurfaceVariant,
              size: 18,
            ),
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
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildToolbar(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(20, 14, 20, 0),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            '共 ${_files.length} 个项目',
            style: TextStyle(
              fontSize: 13,
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
          ),
          Row(
            children: [
              // 排序按钮
              _buildToolbarButton(context, Icons.sort, false, onTap: () {
                _showSortMenu(context);
              }),
              // 列表视图
              _buildToolbarButton(context, Icons.view_list, !_isGridView, onTap: () {
                setState(() => _isGridView = false);
              }),
              // 网格视图
              _buildToolbarButton(context, Icons.grid_view, _isGridView, onTap: () {
                setState(() => _isGridView = true);
              }),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildToolbarButton(BuildContext context, IconData icon, bool isActive, {VoidCallback? onTap}) {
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
    showModalBottomSheet(
      context: context,
      builder: (context) => Container(
        padding: const EdgeInsets.all(20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              '排序方式',
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 16),
            _buildSortOption('名称', 'name'),
            _buildSortOption('日期', 'date'),
            _buildSortOption('大小', 'size'),
            _buildSortOption('类型', 'type'),
          ],
        ),
      ),
    );
  }

  Widget _buildSortOption(String label, String value) {
    final isActive = _sortBy == value;
    return ListTile(
      title: Text(label),
      trailing: isActive ? const Icon(Icons.check, color: Color(0xFF2563EB)) : null,
      onTap: () {
        setState(() => _sortBy = value);
        Navigator.pop(context);
      },
    );
  }

  Widget _buildListView() {
    return ListView.builder(
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 100),
      itemCount: _files.length,
      itemBuilder: (context, index) {
        final file = _files[index];
        final isDir = file['isdir'] as bool;
        
        return Material(
          color: Colors.transparent,
          child: InkWell(
            onTap: () {},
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
                      color: isDir
                          ? const Color(0xFFEFF6FF)
                          : _getFileIconBg(file['name']),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Icon(
                      isDir ? Icons.folder : _getFileIcon(file['name']),
                      color: isDir ? const Color(0xFF2563EB) : _getFileIconColor(file['name']),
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
                          file['name'],
                          style: const TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w500,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        const SizedBox(height: 3),
                        Text(
                          isDir
                              ? '${file['mtime']} · ${file['count']} 个文件'
                              : '${file['mtime']} · ${_formatSize(file['size'])}',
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
                    child: Container(
                      width: 36,
                      height: 36,
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(8),
                      ),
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
      },
    );
  }

  Widget _buildGridView() {
    return GridView.builder(
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 100),
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 3,
        mainAxisSpacing: 10,
        crossAxisSpacing: 10,
      ),
      itemCount: _files.length,
      itemBuilder: (context, index) {
        final file = _files[index];
        final isDir = file['isdir'] as bool;
        
        return Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: Theme.of(context).colorScheme.surface,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: Theme.of(context).colorScheme.outlineVariant.withAlpha(128),
            ),
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Container(
                width: 48,
                height: 48,
                decoration: BoxDecoration(
                  color: isDir
                      ? const Color(0xFFEFF6FF)
                      : _getFileIconBg(file['name']),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(
                  isDir ? Icons.folder : _getFileIcon(file['name']),
                  color: isDir ? const Color(0xFF2563EB) : _getFileIconColor(file['name']),
                  size: 24,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                file['name'],
                textAlign: TextAlign.center,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  void _showFileMenu(BuildContext context, Map<String, dynamic> file) {
    showModalBottomSheet(
      context: context,
      builder: (context) => Container(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            // 标题
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 16),
              child: Text(
                file['name'],
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
            
            // 菜单项
            _buildMenuItem(context, Icons.folder_open, '打开'),
            _buildMenuItem(context, Icons.download, '下载'),
            const Divider(height: 1),
            _buildMenuItem(context, Icons.copy, '复制'),
            _buildMenuItem(context, Icons.drive_file_move, '移动'),
            _buildMenuItem(context, Icons.edit, '重命名'),
            _buildMenuItem(context, Icons.share, '共享链接'),
            _buildMenuItem(context, Icons.lock, '锁定'),
            const Divider(height: 1),
            _buildMenuItem(context, Icons.delete, '删除', isDestructive: true),
            _buildMenuItem(context, Icons.info_outline, '属性'),
          ],
        ),
      ),
    );
  }

  Widget _buildMenuItem(BuildContext context, IconData icon, String label, {bool isDestructive = false}) {
    return ListTile(
      leading: Icon(
        icon,
        color: isDestructive ? const Color(0xFFEF4444) : Theme.of(context).colorScheme.onSurfaceVariant,
        size: 22,
      ),
      title: Text(
        label,
        style: TextStyle(
          color: isDestructive ? const Color(0xFFEF4444) : null,
        ),
      ),
      onTap: () => Navigator.pop(context),
    );
  }
}
