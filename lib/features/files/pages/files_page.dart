import 'package:flutter/material.dart';

class FilesPage extends StatefulWidget {
  const FilesPage({super.key});

  @override
  State<FilesPage> createState() => _FilesPageState();
}

class _FilesPageState extends State<FilesPage> {
  bool _isGridView = false;
  String _selectedFilter = '全部';
  
  // 模拟文件数据
  final List<Map<String, dynamic>> _files = [
    {'name': 'Documents', 'isdir': true, 'size': 0, 'mtime': 1718000000, 'count': 25},
    {'name': 'Photos', 'isdir': true, 'size': 0, 'mtime': 1718000000, 'count': 1234},
    {'name': 'Videos', 'isdir': true, 'size': 0, 'mtime': 1718000000, 'count': 56},
    {'name': 'Music', 'isdir': true, 'size': 0, 'mtime': 1718000000, 'count': 789},
    {'name': 'report.pdf', 'isdir': false, 'size': 2048576, 'mtime': 1718000000},
    {'name': 'photo.jpg', 'isdir': false, 'size': 3145728, 'mtime': 1718000000},
    {'name': 'video.mp4', 'isdir': false, 'size': 1073741824, 'mtime': 1718000000},
    {'name': 'document.docx', 'isdir': false, 'size': 524288, 'mtime': 1718000000},
    {'name': 'presentation.pptx', 'isdir': false, 'size': 15728640, 'mtime': 1718000000},
    {'name': 'spreadsheet.xlsx', 'isdir': false, 'size': 1048576, 'mtime': 1718000000},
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
      default:
        return Icons.insert_drive_file;
    }
  }

  Color _getFileIconColor(String filename) {
    final ext = filename.split('.').last.toLowerCase();
    switch (ext) {
      case 'pdf':
        return const Color(0xFFEF4444);
      case 'doc':
      case 'docx':
        return const Color(0xFF3B82F6);
      case 'xls':
      case 'xlsx':
        return const Color(0xFF10B981);
      case 'ppt':
      case 'pptx':
        return const Color(0xFFF59E0B);
      case 'jpg':
      case 'jpeg':
      case 'png':
      case 'gif':
        return const Color(0xFF8B5CF6);
      case 'mp4':
      case 'avi':
      case 'mkv':
        return const Color(0xFFEC4899);
      case 'mp3':
      case 'wav':
        return const Color(0xFFF97316);
      default:
        return const Color(0xFF6B7280);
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
          
          // 快速访问
          _buildQuickAccess(context),
          
          // 筛选标签
          _buildFilterBar(context),
          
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
              '文件管理',
              style: TextStyle(
                fontSize: 26,
                fontWeight: FontWeight.w700,
                letterSpacing: -0.5,
              ),
            ),
          ),
          Row(
            children: [
              _buildHeaderButton(context, Icons.search),
              _buildHeaderButton(context, Icons.notifications_outlined),
              _buildHeaderButton(context, Icons.more_vert),
            ],
          ),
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
              size: 20,
            ),
            const SizedBox(width: 10),
            Text(
              '搜索文件和文件夹',
              style: TextStyle(
                fontSize: 15,
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildQuickAccess(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(20, 20, 20, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '快速访问',
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w600,
              color: Theme.of(context).colorScheme.onSurfaceVariant,
              letterSpacing: 0.5,
            ),
          ),
          const SizedBox(height: 12),
          GridView.count(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            crossAxisCount: 4,
            mainAxisSpacing: 12,
            crossAxisSpacing: 12,
            children: [
              _buildQuickCard(context, '照片', Icons.photo, const Color(0xFF3B82F6), const Color(0xFFEFF6FF), '1,234'),
              _buildQuickCard(context, '文档', Icons.description, const Color(0xFF10B981), const Color(0xFFD1FAE5), '89'),
              _buildQuickCard(context, '音频', Icons.music_note, const Color(0xFFF59E0B), const Color(0xFFFEF3C7), '567'),
              _buildQuickCard(context, '视频', Icons.videocam, const Color(0xFF6366F1), const Color(0xFFE0E7FF), '234'),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildQuickCard(
    BuildContext context,
    String label,
    IconData icon,
    Color color,
    Color bgColor,
    String count,
  ) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 8),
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
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              color: Theme.of(context).brightness == Brightness.dark
                  ? color.withAlpha(51)
                  : bgColor,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(icon, color: color, size: 22),
          ),
          const SizedBox(height: 10),
          Text(
            label,
            style: const TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w500,
            ),
          ),
          Text(
            count,
            style: TextStyle(
              fontSize: 11,
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildFilterBar(BuildContext context) {
    final filters = ['全部', '最近访问', '收藏', '已标记', '离线可用'];
    
    return Container(
      padding: const EdgeInsets.fromLTRB(20, 18, 20, 0),
      height: 55,
      child: ListView.builder(
        scrollDirection: Axis.horizontal,
        itemCount: filters.length,
        itemBuilder: (context, index) {
          final filter = filters[index];
          final isSelected = _selectedFilter == filter;
          
          return Padding(
            padding: const EdgeInsets.only(right: 8),
            child: GestureDetector(
              onTap: () => setState(() => _selectedFilter = filter),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 7),
                decoration: BoxDecoration(
                  color: isSelected
                      ? const Color(0xFF2563EB)
                      : Theme.of(context).colorScheme.surface,
                  borderRadius: BorderRadius.circular(9999),
                  border: Border.all(
                    color: isSelected
                        ? const Color(0xFF2563EB)
                        : Theme.of(context).colorScheme.outlineVariant,
                    width: 1.5,
                  ),
                ),
                child: Text(
                  filter,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w500,
                    color: isSelected
                        ? Colors.white
                        : Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
            ),
          );
        },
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
              _buildToolbarButton(context, Icons.sort, false),
              _buildToolbarButton(context, Icons.view_list, !_isGridView),
              _buildToolbarButton(context, Icons.grid_view, _isGridView),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildToolbarButton(BuildContext context, IconData icon, bool isActive) {
    return Container(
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
                          : _getFileIconColor(file['name']).withAlpha(26),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Icon(
                      isDir ? Icons.folder : _getFileIcon(file['name']),
                      color: isDir ? const Color(0xFF3B82F6) : _getFileIconColor(file['name']),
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
                        ),
                        const SizedBox(height: 3),
                        Text(
                          isDir
                              ? '${file['count']} 个项目'
                              : _formatSize(file['size']),
                          style: TextStyle(
                            fontSize: 12,
                            color: Theme.of(context).colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                  
                  // 更多按钮
                  Container(
                    width: 36,
                    height: 36,
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Icon(
                      Icons.more_vert,
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                      size: 20,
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
                      ? const Color(0xFFFEF3C7)
                      : _getFileIconColor(file['name']).withAlpha(26),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(
                  isDir ? Icons.folder : _getFileIcon(file['name']),
                  color: isDir ? const Color(0xFFF59E0B) : _getFileIconColor(file['name']),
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
}
