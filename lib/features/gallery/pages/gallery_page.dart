import 'package:flutter/material.dart';

class GalleryPage extends StatefulWidget {
  const GalleryPage({super.key});

  @override
  State<GalleryPage> createState() => _GalleryPageState();
}

class _GalleryPageState extends State<GalleryPage> with SingleTickerProviderStateMixin {
  late TabController _tabController;
  String _viewMode = 'day'; // day, month, year, folder
  bool _isGridView = true;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 3, vsync: this);
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('图库'),
        actions: [
          IconButton(
            icon: const Icon(Icons.search),
            onPressed: () {},
          ),
          PopupMenuButton<String>(
            icon: const Icon(Icons.more_vert),
            onSelected: (value) {
              // TODO: 处理菜单选择
            },
            itemBuilder: (context) => [
              const PopupMenuItem(value: 'select', child: Text('选择')),
              const PopupMenuItem(value: 'settings', child: Text('设置')),
            ],
          ),
        ],
        bottom: TabBar(
          controller: _tabController,
          tabs: const [
            Tab(text: '照片'),
            Tab(text: '相册'),
            Tab(text: '共享'),
          ],
        ),
      ),
      body: TabBarView(
        controller: _tabController,
        children: [
          _buildPhotosTab(),
          _buildAlbumsTab(),
          _buildSharedTab(),
        ],
      ),
      floatingActionButton: FloatingActionButton(
        onPressed: () {
          // TODO: 上传照片
        },
        child: const Icon(Icons.add_photo_alternate),
      ),
    );
  }

  Widget _buildPhotosTab() {
    return Column(
      children: [
        // 视图切换栏
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          child: Row(
            children: [
              _buildViewModeChip('天', 'day'),
              const SizedBox(width: 8),
              _buildViewModeChip('月', 'month'),
              const SizedBox(width: 8),
              _buildViewModeChip('年', 'year'),
              const SizedBox(width: 8),
              _buildViewModeChip('文件夹', 'folder'),
            ],
          ),
        ),
        
        // 照片网格
        Expanded(
          child: _buildPhotoGrid(),
        ),
      ],
    );
  }

  Widget _buildViewModeChip(String label, String mode) {
    final isSelected = _viewMode == mode;
    return FilterChip(
      label: Text(label),
      selected: isSelected,
      onSelected: (selected) {
        setState(() => _viewMode = mode);
      },
    );
  }

  Widget _buildPhotoGrid() {
    // 模拟照片数据
    final photos = List.generate(20, (index) => {
      'id': 'photo_$index',
      'name': 'photo_$index.jpg',
      'date': '2026-06-${(index % 30) + 1}',
      'isVideo': index % 5 == 0,
    });

    return CustomScrollView(
      slivers: [
        // 日期标题
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
            child: Text(
              '2026年6月19日',
              style: Theme.of(context).textTheme.titleMedium,
            ),
          ),
        ),
        
        // 照片网格
        SliverPadding(
          padding: const EdgeInsets.symmetric(horizontal: 2),
          sliver: SliverGrid(
            gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: _viewMode == 'day' ? 3 : 4,
              mainAxisSpacing: 2,
              crossAxisSpacing: 2,
            ),
            delegate: SliverChildBuilderDelegate(
              (context, index) {
                final photo = photos[index];
                return _buildPhotoItem(photo);
              },
              childCount: photos.length,
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildPhotoItem(Map<String, dynamic> photo) {
    return GestureDetector(
      onTap: () {
        // TODO: 打开照片预览
      },
      onLongPress: () {
        // TODO: 多选模式
      },
      child: Container(
        color: Theme.of(context).colorScheme.surfaceContainerHighest,
        child: Stack(
          fit: StackFit.expand,
          children: [
            // 照片占位符
            Center(
              child: Icon(
                Icons.image,
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ),
            
            // 视频标识
            if (photo['isVideo'] == true)
              Positioned(
                bottom: 4,
                right: 4,
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
                  decoration: BoxDecoration(
                    color: Colors.black54,
                    borderRadius: BorderRadius.circular(4),
                  ),
                  child: const Text(
                    '0:30',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 10,
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildAlbumsTab() {
    final albums = [
      {'name': '最近添加', 'count': 156, 'icon': Icons.access_time},
      {'name': '人物', 'count': 89, 'icon': Icons.people},
      {'name': '主题', 'count': 234, 'icon': Icons.category},
      {'name': '位置', 'count': 67, 'icon': Icons.location_on},
    ];

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        // 智能分类
        Text(
          '智能分类',
          style: Theme.of(context).textTheme.titleMedium,
        ),
        const SizedBox(height: 12),
        SizedBox(
          height: 120,
          child: ListView.builder(
            scrollDirection: Axis.horizontal,
            itemCount: albums.length,
            itemBuilder: (context, index) {
              final album = albums[index];
              return Padding(
                padding: const EdgeInsets.only(right: 12),
                child: _buildSmartAlbumCard(album),
              );
            },
          ),
        ),
        const SizedBox(height: 24),
        
        // 所有相册
        Text(
          '所有相册',
          style: Theme.of(context).textTheme.titleMedium,
        ),
        const SizedBox(height: 12),
        GridView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: 2,
            mainAxisSpacing: 12,
            crossAxisSpacing: 12,
            childAspectRatio: 1,
          ),
          itemCount: 6,
          itemBuilder: (context, index) {
            return _buildAlbumCard('相册 ${index + 1}', (index + 1) * 25);
          },
        ),
      ],
    );
  }

  Widget _buildSmartAlbumCard(Map<String, dynamic> album) {
    return Card(
      child: Container(
        width: 100,
        padding: const EdgeInsets.all(12),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              album['icon'] as IconData,
              size: 32,
              color: Theme.of(context).colorScheme.primary,
            ),
            const SizedBox(height: 8),
            Text(
              album['name'] as String,
              style: Theme.of(context).textTheme.bodySmall,
              textAlign: TextAlign.center,
            ),
            Text(
              '${album['count']}',
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildAlbumCard(String name, int count) {
    return Card(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Expanded(
            child: Container(
              margin: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: Theme.of(context).colorScheme.surfaceContainerHighest,
                borderRadius: BorderRadius.circular(8),
              ),
              child: Center(
                child: Icon(
                  Icons.photo_library,
                  size: 48,
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(8),
            child: Column(
              children: [
                Text(
                  name,
                  style: Theme.of(context).textTheme.bodyMedium,
                  textAlign: TextAlign.center,
                ),
                Text(
                  '$count 个项目',
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSharedTab() {
    return DefaultTabController(
      length: 3,
      child: Column(
        children: [
          const TabBar(
            tabs: [
              Tab(text: '与我共享'),
              Tab(text: '与他人共享'),
              Tab(text: '照片请求'),
            ],
          ),
          Expanded(
            child: TabBarView(
              children: [
                _buildSharedList('与我共享'),
                _buildSharedList('与他人共享'),
                _buildSharedList('照片请求'),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSharedList(String type) {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(
            Icons.share_outlined,
            size: 64,
            color: Theme.of(context).colorScheme.onSurfaceVariant,
          ),
          const SizedBox(height: 16),
          Text(
            '暂无$type内容',
            style: Theme.of(context).textTheme.titleMedium,
          ),
          const SizedBox(height: 8),
          Text(
            '共享的照片将显示在这里',
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }
}
