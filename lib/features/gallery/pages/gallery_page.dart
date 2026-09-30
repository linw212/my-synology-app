import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:video_player/video_player.dart';

import '../../../core/gallery/bloc/gallery_bloc.dart';
import '../../../core/gallery/models/photo_item.dart';
import '../../../shared/widgets/syno_thumbnail.dart';

class GalleryPage extends StatefulWidget {
  const GalleryPage({super.key});

  @override
  State<GalleryPage> createState() => _GalleryPageState();
}

class _GalleryPageState extends State<GalleryPage> with SingleTickerProviderStateMixin {
  late TabController _tabController;

  @override
  void initState() {
    super.initState();
    // 共享 tab 暂未实现（需 Photos 共享空间 API），待支持后再加回
    _tabController = TabController(length: 2, vsync: this);
    _tabController.addListener(_onTabChanged);
  }

  @override
  void dispose() {
    _tabController.removeListener(_onTabChanged);
    _tabController.dispose();
    super.dispose();
  }

  void _onTabChanged() {
    if (_tabController.indexIsChanging) return;
    final bloc = context.read<GalleryBloc>();
    if (_tabController.index == 0) {
      bloc.add(GalleryLoadPhotos());
    } else if (_tabController.index == 1) {
      bloc.add(GalleryLoadAlbums());
    }
  }

  // ===== 多选模式（功能 4.13） =====

  bool _isMultiSelectMode = false;
  final Set<String> _selectedPhotoIds = {};

  /// 长按进入多选模式并选中该项
  void _enterMultiSelect(PhotoItem photo) {
    setState(() {
      _isMultiSelectMode = true;
      _selectedPhotoIds.add(photo.id);
    });
  }

  /// 点按切换选中状态；清空后自动退出多选模式
  void _toggleSelection(PhotoItem photo) {
    setState(() {
      if (_selectedPhotoIds.contains(photo.id)) {
        _selectedPhotoIds.remove(photo.id);
        if (_selectedPhotoIds.isEmpty) {
          _isMultiSelectMode = false;
        }
      } else {
        _selectedPhotoIds.add(photo.id);
      }
    });
  }

  /// 退出多选模式并清空选择
  void _exitMultiSelect() {
    setState(() {
      _isMultiSelectMode = false;
      _selectedPhotoIds.clear();
    });
  }

  /// 全选当前列表中的所有照片
  void _selectAll(GalleryState state) {
    final photos = _collectPhotos(state);
    setState(() {
      _selectedPhotoIds.addAll(photos.map((p) => p.id));
    });
  }

  /// 从当前状态中提取全部照片（供全选使用）
  List<PhotoItem> _collectPhotos(GalleryState state) {
    if (state is GalleryPhotosLoaded) {
      return state.dateGroups.expand((g) => g.photos).toList();
    }
    if (state is GalleryAlbumPhotosLoaded) return state.photos;
    if (state is GallerySearchLoaded) return state.photos;
    return const [];
  }

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<GalleryBloc, GalleryState>(
      builder: (context, state) {
        return Scaffold(
          body: Column(
            children: [
              _buildHeader(context, state),
              _buildTabBar(context),
              Expanded(
                child: TabBarView(
                  controller: _tabController,
                  children: [
                    _buildPhotosTab(context, state),
                    _buildAlbumsTab(context, state),
                  ],
                ),
              ),
            ],
          ),
          floatingActionButton: FloatingActionButton(
            onPressed: () => _pickAndUploadPhotos(context),
            backgroundColor: const Color(0xFF2563EB),
            child: const Icon(Icons.add_photo_alternate, color: Colors.white),
          ),
        );
      },
    );
  }

  Widget _buildHeader(BuildContext context, GalleryState state) {
    // 多选模式：显示已选数量，并提供退出 / 全选
    if (_isMultiSelectMode) {
      return Container(
        padding: const EdgeInsets.fromLTRB(20, 60, 20, 0),
        child: Row(
          children: [
            IconButton(
              icon: const Icon(Icons.close, size: 22),
              onPressed: _exitMultiSelect,
              padding: EdgeInsets.zero,
              constraints: const BoxConstraints(),
            ),
            Expanded(
              child: Center(
                child: Text(
                  '已选择 ${_selectedPhotoIds.length} 项',
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ),
            TextButton(
              onPressed: () => _selectAll(state),
              child: const Text('全选'),
            ),
          ],
        ),
      );
    }

    // 普通模式
    return Container(
      padding: const EdgeInsets.fromLTRB(20, 60, 20, 0),
      child: Row(
        children: [
          IconButton(
            icon: const Icon(Icons.search, size: 22),
            onPressed: () => _showSearchDialog(context),
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints(),
          ),
          Expanded(
            child: Column(
              children: [
                const Text(
                  '照片',
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  '个人空间',
                  style: TextStyle(
                    fontSize: 12,
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
          IconButton(
            icon: const Icon(Icons.more_vert, size: 22),
            onPressed: () {},
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints(),
          ),
        ],
      ),
    );
  }

  Widget _buildTabBar(BuildContext context) {
    return Container(
      margin: const EdgeInsets.fromLTRB(20, 16, 20, 0),
      decoration: BoxDecoration(
        border: Border(
          bottom: BorderSide(
            color: Theme.of(context).colorScheme.outlineVariant,
          ),
        ),
      ),
      child: TabBar(
        controller: _tabController,
        labelColor: Theme.of(context).colorScheme.primary,
        unselectedLabelColor: Theme.of(context).colorScheme.onSurfaceVariant,
        indicatorColor: Theme.of(context).colorScheme.primary,
        indicatorWeight: 2,
        labelStyle: const TextStyle(fontSize: 14, fontWeight: FontWeight.w500),
        unselectedLabelStyle: const TextStyle(fontSize: 14, fontWeight: FontWeight.w500),
        tabs: const [
          Tab(text: '照片'),
          Tab(text: '相册'),
        ],
      ),
    );
  }

  Widget _buildPhotosTab(BuildContext context, GalleryState state) {
    if (state is GalleryLoading) {
      return const Center(child: CircularProgressIndicator());
    }

    if (state is GalleryError) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.error_outline, size: 48, color: Theme.of(context).colorScheme.error),
            const SizedBox(height: 12),
            Text(state.message),
            const SizedBox(height: 16),
            FilledButton.tonal(
              onPressed: () => context.read<GalleryBloc>().add(GalleryRefresh()),
              child: const Text('重试'),
            ),
          ],
        ),
      );
    }

    if (state is GallerySearchLoaded) {
      return _buildSearchResults(context, state);
    }

    if (state is GalleryPhotosLoaded) {
      if (state.dateGroups.isEmpty) {
        return const Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.photo_library_outlined, size: 48),
              SizedBox(height: 12),
              Text('暂无照片'),
            ],
          ),
        );
      }
      // 根据视图模式分发：天 / 月 / 年
      return Column(
        children: [
          _buildViewModeSwitcher(context, state.viewMode),
          Expanded(
            child: switch (state.viewMode) {
              'month' => _buildMonthView(context, state),
              'year' => _buildYearView(context, state),
              _ => _buildDayView(context, state),
            },
          ),
        ],
      );
    }

    return const SizedBox.shrink();
  }

  /// 视图模式切换器：天 / 月 / 年
  Widget _buildViewModeSwitcher(BuildContext context, String viewMode) {
    const modes = [
      ('day', '天'),
      ('month', '月'),
      ('year', '年'),
    ];

    return Container(
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 4),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: modes.map((mode) {
          final isActive = viewMode == mode.$1;
          return Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4),
            child: ChoiceChip(
              label: Text(mode.$2),
              selected: isActive,
              onSelected: (_) {
                context.read<GalleryBloc>().add(
                  GalleryChangeViewMode(viewMode: mode.$1),
                );
              },
            ),
          );
        }).toList(),
      ),
    );
  }

  /// 月视图：按年月聚合，4 列密集网格
  Widget _buildMonthView(BuildContext context, GalleryPhotosLoaded state) {
    final monthGroups = _groupDateGroupsByMonth(state.dateGroups);

    return RefreshIndicator(
      onRefresh: () async {
        context.read<GalleryBloc>().add(GalleryRefresh());
        await Future.delayed(const Duration(milliseconds: 500));
      },
      child: ListView.builder(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 100),
        itemCount: monthGroups.length + (state.hasMore ? 1 : 0),
        itemBuilder: (context, index) {
          if (index == monthGroups.length) {
            context.read<GalleryBloc>().add(GalleryLoadMore());
            return const Padding(
              padding: EdgeInsets.all(16),
              child: Center(child: CircularProgressIndicator()),
            );
          }
          final group = monthGroups[index];
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: Text(
                  group.label,
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              // 4 列密集网格
              GridView.builder(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: 4,
                  mainAxisSpacing: 2,
                  crossAxisSpacing: 2,
                ),
                itemCount: group.photos.length,
                itemBuilder: (context, i) => _buildPhotoItem(
                  context,
                  group.photos[i],
                  photos: group.photos,
                  index: i,
                ),
              ),
              const SizedBox(height: 12),
            ],
          );
        },
      ),
    );
  }

  /// 年视图：按年份聚合，每年横向滚动照片条
  Widget _buildYearView(BuildContext context, GalleryPhotosLoaded state) {
    final yearGroups = _groupDateGroupsByYear(state.dateGroups);

    return RefreshIndicator(
      onRefresh: () async {
        context.read<GalleryBloc>().add(GalleryRefresh());
        await Future.delayed(const Duration(milliseconds: 500));
      },
      child: ListView.builder(
        padding: const EdgeInsets.fromLTRB(0, 8, 0, 100),
        itemCount: yearGroups.length + (state.hasMore ? 1 : 0),
        itemBuilder: (context, index) {
          if (index == yearGroups.length) {
            context.read<GalleryBloc>().add(GalleryLoadMore());
            return const Padding(
              padding: EdgeInsets.all(16),
              child: Center(child: CircularProgressIndicator()),
            );
          }
          final group = yearGroups[index];
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 8),
                child: Text(
                  group.label,
                  style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              // 横向滚动照片条
              SizedBox(
                height: 110,
                child: ListView.builder(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  itemCount: group.photos.length,
                  itemBuilder: (context, i) => Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 2),
                    child: SizedBox(
                      width: 110,
                      child: _buildPhotoItem(
                        context,
                        group.photos[i],
                        photos: group.photos,
                        index: i,
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 12),
            ],
          );
        },
      ),
    );
  }

  /// 将"按天分组"的数据重新聚合为"按月"
  List<_PhotoSection> _groupDateGroupsByMonth(List<PhotoDateGroup> groups) {
    final Map<String, List<PhotoItem>> grouped = {};
    for (final g in groups) {
      final key = '${g.date.year}-${g.date.month.toString().padLeft(2, '0')}';
      grouped.putIfAbsent(key, () => []).addAll(g.photos);
    }
    final sections = grouped.entries.map((e) {
      final parts = e.key.split('-');
      return _PhotoSection(
        label: '${parts[0]} 年 ${int.parse(parts[1])} 月',
        photos: e.value,
      );
    }).toList();
    sections.sort((a, b) => b.label.compareTo(a.label));
    return sections;
  }

  /// 将"按天分组"的数据重新聚合为"按年"
  List<_PhotoSection> _groupDateGroupsByYear(List<PhotoDateGroup> groups) {
    final Map<String, List<PhotoItem>> grouped = {};
    for (final g in groups) {
      final key = '${g.date.year}';
      grouped.putIfAbsent(key, () => []).addAll(g.photos);
    }
    final sections = grouped.entries
        .map((e) => _PhotoSection(label: '${e.key} 年', photos: e.value))
        .toList();
    sections.sort((a, b) => b.label.compareTo(a.label));
    return sections;
  }

  Widget _buildDayView(BuildContext context, GalleryPhotosLoaded state) {
    return RefreshIndicator(
      onRefresh: () async {
        context.read<GalleryBloc>().add(GalleryRefresh());
        await Future.delayed(const Duration(milliseconds: 500));
      },
      child: ListView.builder(
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 100),
        itemCount: state.dateGroups.length + (state.hasMore ? 1 : 0),
        itemBuilder: (context, index) {
          if (index == state.dateGroups.length) {
            context.read<GalleryBloc>().add(GalleryLoadMore());
            return const Padding(
              padding: EdgeInsets.all(16),
              child: Center(child: CircularProgressIndicator()),
            );
          }
          final group = state.dateGroups[index];
          return _buildDateGroup(context, group);
        },
      ),
    );
  }

  Widget _buildDateGroup(BuildContext context, PhotoDateGroup group) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          group.dateLabel,
          style: const TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: 12),
        _buildPhotoGrid(context, group.photos),
      ],
    );
  }

  Widget _buildPhotoGrid(BuildContext context, List<PhotoItem> photos) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(12),
      child: GridView.builder(
        shrinkWrap: true,
        physics: const NeverScrollableScrollPhysics(),
        gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: 3,
          mainAxisSpacing: 3,
          crossAxisSpacing: 3,
        ),
        itemCount: photos.length,
        itemBuilder: (context, index) {
          final photo = photos[index];
          return _buildPhotoItem(
            context,
            photo,
            photos: photos,
            index: index,
          );
        },
      ),
    );
  }

  /// 单张照片格子
  /// photos / index 用于打开查看器后支持左右滑动切换（功能 4.6）
  Widget _buildPhotoItem(
    BuildContext context,
    PhotoItem photo, {
    List<PhotoItem>? photos,
    int index = 0,
  }) {
    final bloc = context.read<GalleryBloc>();
    final thumbnailUrl = bloc.repository.getThumbnailUrl(
      server: bloc.server,
      sid: bloc.sid,
      photoId: photo.id,
      size: 'medium',
      cacheKey: photo.cacheKey,
    );

    final isSelected = _selectedPhotoIds.contains(photo.id);

    return GestureDetector(
      onTap: () {
        // 多选模式下点按 = 切换选中；否则打开查看器
        if (_isMultiSelectMode) {
          _toggleSelection(photo);
        } else {
          _openPhotoViewer(context, photos ?? [photo], index);
        }
      },
      onLongPress: () {
        // 长按进入多选模式并选中该项
        if (_isMultiSelectMode) {
          _toggleSelection(photo);
        } else {
          _enterMultiSelect(photo);
        }
      },
      child: Stack(
        fit: StackFit.expand,
        children: [
          SynoThumbnail(
            thumbnailUrl: thumbnailUrl,
            fit: BoxFit.cover,
            placeholder: Container(
              color: const Color(0xFFEFF6FF),
              child: const Icon(Icons.image, color: Color(0xFF3B82F6), size: 24),
            ),
            errorWidget: Container(
              color: const Color(0xFFEFF6FF),
              child: const Icon(Icons.broken_image, color: Colors.grey, size: 24),
            ),
          ),
          if (photo.isVideo)
            Positioned(
              bottom: 6,
              left: 6,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(
                  color: Colors.black54,
                  borderRadius: BorderRadius.circular(4),
                ),
                child: Text(
                  photo.videoDuration ?? '0:00',
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 10,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
            ),
          // 多选勾选圈（功能 4.13）
          if (_isMultiSelectMode)
            Positioned(
              top: 6,
              right: 6,
              child: Container(
                width: 22,
                height: 22,
                decoration: BoxDecoration(
                  color: isSelected
                      ? const Color(0xFF2563EB)
                      : Colors.black.withValues(alpha: 0.35),
                  shape: BoxShape.circle,
                  border: Border.all(color: Colors.white, width: 1.5),
                ),
                child: isSelected
                    ? const Icon(Icons.check, size: 14, color: Colors.white)
                    : null,
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildAlbumsTab(BuildContext context, GalleryState state) {
    if (state is GalleryLoading) {
      return const Center(child: CircularProgressIndicator());
    }

    if (state is GalleryAlbumsLoaded) {
      if (state.albums.isEmpty) {
        return const Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.album_outlined, size: 48),
              SizedBox(height: 12),
              Text('暂无相册'),
            ],
          ),
        );
      }
      return _buildAlbumList(context, state.albums);
    }

    if (state is GalleryAlbumPhotosLoaded) {
      return _buildAlbumPhotosView(context, state);
    }

    return const Center(child: CircularProgressIndicator());
  }

  Widget _buildAlbumList(BuildContext context, List<Album> albums) {
    return RefreshIndicator(
      onRefresh: () async {
        context.read<GalleryBloc>().add(GalleryLoadAlbums());
        await Future.delayed(const Duration(milliseconds: 500));
      },
      child: GridView.builder(
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 100),
        gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: 2,
          mainAxisSpacing: 12,
          crossAxisSpacing: 12,
          childAspectRatio: 0.8,
        ),
        itemCount: albums.length,
        itemBuilder: (context, index) {
          final album = albums[index];
          return _buildAlbumCard(context, album);
        },
      ),
    );
  }

  Widget _buildAlbumCard(BuildContext context, Album album) {
    return GestureDetector(
      onTap: () {
        context.read<GalleryBloc>().add(GalleryOpenAlbum(
          albumId: album.id,
          albumName: album.name,
        ));
      },
      child: Container(
        decoration: BoxDecoration(
          color: Theme.of(context).colorScheme.surface,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: Theme.of(context).colorScheme.outlineVariant,
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Container(
                decoration: const BoxDecoration(
                  color: Color(0xFFEFF6FF),
                  borderRadius: BorderRadius.vertical(top: Radius.circular(12)),
                ),
                child: album.coverUrl != null
                    ? SynoThumbnail(
                        thumbnailUrl: album.coverUrl!,
                        fit: BoxFit.cover,
                      )
                    : const Center(
                        child: Icon(Icons.album, color: Color(0xFF3B82F6), size: 48),
                      ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    album.name,
                    style: const TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w500,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: 4),
                  Text(
                    '${album.photoCount} 张照片',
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
    );
  }

  Widget _buildAlbumPhotosView(BuildContext context, GalleryAlbumPhotosLoaded state) {
    return Column(
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
          child: Row(
            children: [
              IconButton(
                icon: const Icon(Icons.arrow_back),
                onPressed: () => context.read<GalleryBloc>().add(GalleryBackToAlbums()),
              ),
              Expanded(
                child: Text(
                  state.albumName,
                  style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
                ),
              ),
              Text(
                '${state.photos.length} 张',
                style: TextStyle(
                  fontSize: 14,
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
        Expanded(
          child: state.photos.isEmpty
              ? const Center(child: Text('相册为空'))
              : GridView.builder(
                  padding: const EdgeInsets.fromLTRB(20, 0, 20, 100),
                  gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: 3,
                    mainAxisSpacing: 3,
                    crossAxisSpacing: 3,
                  ),
                  itemCount: state.photos.length,
                  itemBuilder: (context, index) {
                    return _buildPhotoItem(
                      context,
                      state.photos[index],
                      photos: state.photos,
                      index: index,
                    );
                  },
                ),
        ),
      ],
    );
  }

  Widget _buildSearchResults(BuildContext context, GallerySearchLoaded state) {
    return Column(
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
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
                onPressed: () => context.read<GalleryBloc>().add(GalleryClearSearch()),
                icon: const Icon(Icons.close, size: 16),
                label: const Text('清除'),
              ),
            ],
          ),
        ),
        Expanded(
          child: state.photos.isEmpty
              ? Center(child: Text('没有找到 "${state.keyword}" 相关照片'))
              : GridView.builder(
                  padding: const EdgeInsets.fromLTRB(20, 0, 20, 100),
                  gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: 3,
                    mainAxisSpacing: 3,
                    crossAxisSpacing: 3,
                  ),
                  itemCount: state.photos.length,
                  itemBuilder: (context, index) {
                    return _buildPhotoItem(
                      context,
                      state.photos[index],
                      photos: state.photos,
                      index: index,
                    );
                  },
                ),
        ),
      ],
    );
  }

  void _showSearchDialog(BuildContext context) {
    final controller = TextEditingController();
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('搜索照片'),
        content: TextField(
          controller: controller,
          autofocus: true,
          decoration: const InputDecoration(
            labelText: '关键词',
            border: OutlineInputBorder(),
          ),
          onSubmitted: (value) {
            if (value.trim().isNotEmpty) {
              context.read<GalleryBloc>().add(GallerySearch(keyword: value.trim()));
              Navigator.pop(ctx);
            }
          },
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () {
              final keyword = controller.text.trim();
              if (keyword.isNotEmpty) {
                context.read<GalleryBloc>().add(GallerySearch(keyword: keyword));
              }
              Navigator.pop(ctx);
            },
            child: const Text('搜索'),
          ),
        ],
      ),
    );
  }

  /// 打开照片查看器
  /// 传入完整照片列表 + 初始索引，支持左右滑动切换（功能 4.6）
  void _openPhotoViewer(
    BuildContext context,
    List<PhotoItem> photos,
    int initialIndex,
  ) {
    final bloc = context.read<GalleryBloc>();
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => _PhotoViewerPage(
          photos: photos,
          initialIndex: initialIndex,
          buildOriginalUrl: (photo) => bloc.repository.getOriginalUrl(
            server: bloc.server,
            sid: bloc.sid,
            photoId: photo.id,
            cacheKey: photo.cacheKey,
          ),
          onDelete: (photo) async {
            await bloc.repository.deletePhoto(
              server: bloc.server,
              sid: bloc.sid,
              photoId: photo.id,
            );
            // 删除后刷新列表（若在相册视图内返回时会重新加载）
            bloc.add(GalleryRefresh());
          },
        ),
      ),
    );
  }

  /// 选择并上传照片（功能 4.11）
  ///
  /// 经 FileStation 写入个人空间 Photos 目录，由 Synology Photos
  /// 自动索引后出现在时间线；成功后刷新当前视图。
  Future<void> _pickAndUploadPhotos(BuildContext context) async {
    final bloc = context.read<GalleryBloc>();
    final messenger = ScaffoldMessenger.of(context);
    try {
      final result = await FilePicker.platform.pickFiles(
        allowMultiple: true,
        type: FileType.image,
        // withData: Web 平台也能拿到文件字节
        withData: true,
      );
      if (result == null || result.files.isEmpty) return;

      final files = result.files.where((f) => f.bytes != null).toList();
      if (files.isEmpty) {
        messenger.showSnackBar(const SnackBar(content: Text('读取照片失败')));
        return;
      }

      var ok = 0;
      var fail = 0;
      for (final f in files) {
        try {
          final uploaded = await bloc.repository.uploadPhoto(
            server: bloc.server,
            sid: bloc.sid,
            fileName: f.name,
            fileBytes: f.bytes!,
          );
          uploaded ? ok++ : fail++;
        } catch (_) {
          fail++;
        }
      }

      final msg = fail == 0
          ? '已上传 $ok 张照片，索引后显示在时间线'
          : '成功 $ok 张，失败 $fail 张';
      messenger.showSnackBar(SnackBar(content: Text(msg)));
      if (ok > 0) {
        // 索引需要几秒，延迟刷新
        await Future.delayed(const Duration(seconds: 3));
        bloc.add(GalleryRefresh());
      }
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('选择照片失败: $e')),
        );
      }
    }
  }
}

/// 照片查看器页面
///
/// - 支持左右滑动切换照片（功能 4.6）
/// - 视频文件使用 video_player 播放（功能 4.14）
/// - 共享按钮复制照片直链到剪贴板（功能 4.15）
class _PhotoViewerPage extends StatefulWidget {
  final List<PhotoItem> photos;
  final int initialIndex;
  final String Function(PhotoItem photo) buildOriginalUrl;

  /// 删除当前照片（由外层处理仓库调用与列表刷新），null 时隐藏删除入口
  final Future<void> Function(PhotoItem photo)? onDelete;

  const _PhotoViewerPage({
    required this.photos,
    required this.initialIndex,
    required this.buildOriginalUrl,
    this.onDelete,
  });

  @override
  State<_PhotoViewerPage> createState() => _PhotoViewerPageState();
}

class _PhotoViewerPageState extends State<_PhotoViewerPage> {
  late PageController _pageController;
  late int _currentIndex;
  VideoPlayerController? _videoController;

  @override
  void initState() {
    super.initState();
    _currentIndex = widget.initialIndex;
    _pageController = PageController(initialPage: widget.initialIndex);
    // 首帧后再初始化视频，避免在 build 期间触发 setState
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _prepareVideo(_currentIndex);
    });
  }

  @override
  void dispose() {
    _videoController?.dispose();
    _pageController.dispose();
    super.dispose();
  }

  PhotoItem get _currentPhoto => widget.photos[_currentIndex];

  /// 当前页是视频时初始化播放器，否则清理上一个播放器
  Future<void> _prepareVideo(int index) async {
    await _videoController?.dispose();
    _videoController = null;
    if (!mounted) return;

    final photo = widget.photos[index];
    if (!photo.isVideo) {
      setState(() {});
      return;
    }

    final controller = VideoPlayerController.networkUrl(
      Uri.parse(widget.buildOriginalUrl(photo)),
    );
    _videoController = controller;
    try {
      await controller.initialize();
    } catch (e) {
      // 视频初始化失败时保留占位，不阻断界面
    }
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        foregroundColor: Colors.white,
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              _currentPhoto.name,
              style: const TextStyle(fontSize: 14),
            ),
            Text(
              '${_currentIndex + 1} / ${widget.photos.length}',
              style: const TextStyle(fontSize: 11, color: Colors.white70),
            ),
          ],
        ),
        actions: [
          // 共享：复制照片直链（功能 4.15）
          IconButton(
            icon: const Icon(Icons.share),
            onPressed: () => _shareCurrentPhoto(context),
          ),
        ],
      ),
      body: PageView.builder(
        controller: _pageController,
        itemCount: widget.photos.length,
        onPageChanged: (index) {
          setState(() => _currentIndex = index);
          _prepareVideo(index);
        },
        itemBuilder: (context, index) {
          final photo = widget.photos[index];
          if (photo.isVideo) {
            return _buildVideoView();
          }
          return Center(
            child: InteractiveViewer(
              minScale: 0.5,
              maxScale: 4.0,
              child: SynoThumbnail(
                thumbnailUrl: widget.buildOriginalUrl(photo),
                fit: BoxFit.contain,
                placeholder: const Center(
                  child: CircularProgressIndicator(color: Colors.white),
                ),
                errorWidget: const Center(
                  child: Icon(Icons.broken_image, color: Colors.white, size: 48),
                ),
              ),
            ),
          );
        },
      ),
      bottomNavigationBar: Container(
        color: Colors.black,
        padding: const EdgeInsets.all(16),
        child: SafeArea(
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceAround,
            children: [
              _buildActionButton(Icons.favorite_border, '收藏',
                  onTap: (_) => _showComingSoon(context, '收藏')),
              _buildActionButton(Icons.edit, '编辑',
                  onTap: (_) => _showComingSoon(context, '编辑')),
              if (widget.onDelete != null)
                _buildActionButton(Icons.delete_outline, '删除',
                    onTap: (ctx) => _confirmDelete(ctx)),
              _buildActionButton(Icons.info_outline, '详情',
                  onTap: (_) => _showPhotoInfo(context)),
            ],
          ),
        ),
      ),
    );
  }

  /// 视频播放视图（功能 4.14）
  Widget _buildVideoView() {
    final controller = _videoController;
    if (controller == null || !controller.value.isInitialized) {
      return const Center(
        child: CircularProgressIndicator(color: Colors.white),
      );
    }
    return Center(
      child: AspectRatio(
        aspectRatio: controller.value.aspectRatio,
        child: Stack(
          alignment: Alignment.center,
          children: [
            VideoPlayer(controller),
            IconButton(
              icon: Icon(
                controller.value.isPlaying
                    ? Icons.pause_circle_filled
                    : Icons.play_circle_filled,
                size: 56,
                color: Colors.white70,
              ),
              onPressed: () {
                setState(() {
                  if (controller.value.isPlaying) {
                    controller.pause();
                  } else {
                    controller.play();
                  }
                });
              },
            ),
          ],
        ),
      ),
    );
  }

  /// 共享当前照片：复制直链到剪贴板
  Future<void> _shareCurrentPhoto(BuildContext context) async {
    final url = widget.buildOriginalUrl(_currentPhoto);
    await Clipboard.setData(ClipboardData(text: url));
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('照片链接已复制到剪贴板')),
      );
    }
  }

  Widget _buildActionButton(IconData icon, String label,
      {void Function(BuildContext)? onTap}) {
    return InkWell(
      onTap: onTap == null ? null : () => onTap(context),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, color: Colors.white, size: 24),
          const SizedBox(height: 4),
          Text(
            label,
            style: const TextStyle(color: Colors.white, fontSize: 12),
          ),
        ],
      ),
    );
  }

  void _showComingSoon(BuildContext context, String feature) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('$feature 功能开发中')),
    );
  }

  Future<void> _confirmDelete(BuildContext context) async {
    final photo = _currentPhoto;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('删除照片'),
        content: Text('确定要删除「${photo.name}」吗？此操作不可恢复。'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('取消'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: const Color(0xFFEF4444),
            ),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('删除'),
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
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('删除失败: $e')),
        );
      }
    }
  }

  void _showPhotoInfo(BuildContext context) {
    final photo = _currentPhoto;
    final taken = photo.takenDate;
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('照片详情'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _infoRow('文件名', photo.name),
            _infoRow('类型', photo.isVideo ? '视频' : '照片'),
            if (photo.fileSize != null)
              _infoRow('大小', _formatFileSize(photo.fileSize!)),
            if (photo.width != null && photo.height != null)
              _infoRow('分辨率', '${photo.width} × ${photo.height}'),
            if (taken != null) _infoRow('拍摄时间', taken.toString().split('.').first),
            _infoRow('ID', photo.id),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('关闭'),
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
class _PhotoSection {
  final String label;
  final List<PhotoItem> photos;

  const _PhotoSection({
    required this.label,
    required this.photos,
  });
}
