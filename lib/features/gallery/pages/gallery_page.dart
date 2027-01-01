import 'package:flutter/rendering.dart' show RenderMetaData, BoxHitTestResult;
import 'package:flutter/scheduler.dart' show Ticker;
import '../../../core/music/music_cubit.dart';
import 'package:flutter/services.dart' show HapticFeedback;
import '../../../core/api/web_proxy_helper.dart';
import '../../../core/utils/platform_download.dart';
import '../../../shared/widgets/nas_problem.dart';
import '../../../shared/widgets/glass.dart';
import 'package:flutter/cupertino.dart' show CupertinoIcons;
import '../../../app/l10n.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/gallery/bloc/gallery_bloc.dart';
import '../../../core/gallery/models/photo_item.dart';
import '../../../shared/widgets/syno_thumbnail.dart';
import '../widgets/gallery_bottom_bar.dart';
import '../widgets/photo_viewer_page.dart';
import '../widgets/photo_folders.dart';
import '../../../core/activity/activity_cubit.dart';
import '../../../core/auth/bloc/auth_bloc.dart';
import '../../../core/utils/session_error_helper.dart';

class GalleryPage extends StatefulWidget {
  final ValueChanged<bool>? onSelectionChanged;
  final VoidCallback? onExit;
  const GalleryPage({super.key, this.onSelectionChanged, this.onExit});

  @override
  State<GalleryPage> createState() => GalleryPageState();
}

class GalleryPageState extends State<GalleryPage>
    with TickerProviderStateMixin {
  int _section = 0; // 0 = 图库, 1 = 合集
  bool _showViewModeBar = false;
  bool _folderShared = false;
  bool _showingSharedInCollections = false;
  final _folderKey = GlobalKey<PhotoFoldersState>();
  final _sharedCollectionKey = GlobalKey<PhotoFoldersState>();

  String _activeViewMode(BuildContext context, GalleryState state) =>
      state is GalleryPhotosLoaded
          ? state.viewMode
          : context.read<GalleryBloc>().viewMode;

  double _bottomScrollPadding(BuildContext context) =>
      _isMultiSelectMode ? 20 : MediaQuery.paddingOf(context).bottom + 92;

  bool handleBack() {
    if (_isMultiSelectMode) {
      _exitMultiSelect();
      return true;
    }
    if (_showViewModeBar) {
      setState(() => _showViewModeBar = false);
      return true;
    }
    final bloc = context.read<GalleryBloc>();
    if (_section == 0 &&
        _activeViewMode(context, bloc.state) == 'folder' &&
        _folderKey.currentState?.goUp() == true) {
      return true;
    }
    if (_section == 1 && _showingSharedInCollections) {
      if (_sharedCollectionKey.currentState?.goUp() == true) return true;
      setState(() => _showingSharedInCollections = false);
      return true;
    }
    if (_section == 1 && bloc.state is GalleryAlbumPhotosLoaded) {
      bloc.add(GalleryBackToAlbums());
      return true;
    }
    if (_section == 0 && bloc.state is GallerySearchLoaded) {
      bloc.add(GalleryClearSearch());
      return true;
    }
    if (_section != 0) {
      _selectSection(0);
      return true;
    }
    return false;
  }

  void _handleHeaderBack() {
    final bloc = context.read<GalleryBloc>();
    if (_section == 0 &&
        _activeViewMode(context, bloc.state) == 'folder' &&
        _folderKey.currentState?.goUp() == true) {
      return;
    }
    if (_section == 1 && _showingSharedInCollections) {
      if (_sharedCollectionKey.currentState?.goUp() == true) return;
      setState(() => _showingSharedInCollections = false);
      return;
    }
    if (_section == 1 && bloc.state is GalleryAlbumPhotosLoaded) {
      bloc.add(GalleryBackToAlbums());
      return;
    }
    if (_section == 0 && bloc.state is GallerySearchLoaded) {
      bloc.add(GalleryClearSearch());
      return;
    }
    if (widget.onExit != null) {
      widget.onExit!();
    } else {
      Navigator.maybePop(context);
    }
  }

  @override
  void dispose() {
    _edgeTicker?.dispose();
    super.dispose();
  }

  Future<void> _reload() async {
    final bloc = context.read<GalleryBloc>();
    final done = bloc.stream
        .firstWhere((s) => s is! GalleryLoading, orElse: () => bloc.state);
    bloc.add(GalleryRefresh());
    await done;
  }

  void _selectSection(int next) {
    if (_section == next) {
      if (next == 1 && _showingSharedInCollections) {
        setState(() => _showingSharedInCollections = false);
      }
      return;
    }
    _stopDrag();
    if (_isMultiSelectMode) widget.onSelectionChanged?.call(false);
    setState(() {
      _section = next;
      _isMultiSelectMode = false;
      _selectedPhotoIds.clear();
      _showingSharedInCollections = false;
    });
    final bloc = context.read<GalleryBloc>();
    if (next == 0) {
      if (bloc.viewMode != 'folder' &&
          bloc.state is! GalleryPhotosLoaded &&
          bloc.state is! GallerySearchLoaded) {
        bloc.add(GalleryLoadPhotos());
      }
    } else if (bloc.state is! GalleryAlbumsLoaded &&
        bloc.state is! GalleryAlbumPhotosLoaded) {
      bloc.add(GalleryLoadAlbums());
    }
  }

  void _selectViewMode(String mode) {
    _stopDrag();
    if (_isMultiSelectMode) widget.onSelectionChanged?.call(false);
    final bloc = context.read<GalleryBloc>();
    final wasSearch = bloc.state is GallerySearchLoaded;
    bloc.add(GalleryChangeViewMode(viewMode: mode));
    setState(() {
      _section = 0;
      _showingSharedInCollections = false;
      _isMultiSelectMode = false;
      _selectedPhotoIds.clear();
    });
    if (wasSearch) {
      bloc.add(GalleryClearSearch());
    } else if (mode != 'folder' && bloc.state is! GalleryPhotosLoaded) {
      bloc.add(GalleryLoadPhotos());
    }
  }

  void _openPersonalFolders() {
    _stopDrag();
    if (_isMultiSelectMode) widget.onSelectionChanged?.call(false);
    final bloc = context.read<GalleryBloc>();
    bloc.add(GalleryChangeViewMode(viewMode: 'folder'));
    setState(() {
      _folderShared = false;
      _section = 0;
      _showingSharedInCollections = false;
      _showViewModeBar = false;
      _isMultiSelectMode = false;
      _selectedPhotoIds.clear();
    });
  }

  // ===== 多选模式（功能 4.13） =====

  bool _isMultiSelectMode = false;
  final Set<String> _selectedPhotoIds = {};

  final _surfaceKey = GlobalKey();
  _PhotoDrag? _drag;
  Ticker? _edgeTicker;
  Ticker _ticker() => _edgeTicker ??= createTicker(_scrollFrame);
  Duration _lastFrame = Duration.zero;

  // 手势由列表外层持有，起点所在的懒加载行回收后仍会收到移动和抬手。
  Widget _dragSurface(Widget child) => Listener(
        key: _surfaceKey,
        onPointerCancel: (_) => _finishDrag(),
        child: GestureDetector(
          excludeFromSemantics: true,
          onLongPressStart: (event) {
            final hit = _photoAt(event.globalPosition);
            if (hit != null) _startDrag(hit);
          },
          onLongPressMoveUpdate: (event) => _moveDrag(event.globalPosition),
          onLongPressEnd: (_) => _finishDrag(),
          child: child,
        ),
      );

  _PhotoHit? _photoAt(Offset point) {
    // 拖动时外层阻止新触点，原手指仍可在列表内命中照片。
    final box = _surfaceKey.currentContext!.findRenderObject() as RenderBox;
    final result = BoxHitTestResult();
    box.hitTest(result, position: box.globalToLocal(point));
    for (final entry in result.path) {
      final target = entry.target;
      if (target is RenderMetaData && target.metaData is _PhotoHit) {
        return target.metaData as _PhotoHit;
      }
    }
    return null;
  }

  void _startDrag(_PhotoHit hit) {
    if (_batchActive || _drag != null) return;
    HapticFeedback.selectionClick();
    if (!_isMultiSelectMode) widget.onSelectionChanged?.call(true);
    _drag = _PhotoDrag(hit.id, _selectedPhotoIds.toSet(),
        Scrollable.of(hit.context, axis: Axis.vertical));
    _extendDrag(hit);
  }

  void _extendDrag(_PhotoHit hit) {
    final drag = _drag!;
    final state = context.read<GalleryBloc>().state;
    if (drag.state != state) {
      drag.state = state;
      drag.ids = _collectPhotos(state).map((p) => p.id).toList();
      drag.end = null;
    }
    if (drag.end == hit.id) return;
    final first = drag.ids.indexOf(drag.start);
    final last = drag.ids.indexOf(hit.id);
    if (first < 0 || last < 0) return;
    drag.end = hit.id;
    final range = drag.ids.getRange(
        first < last ? first : last, (first < last ? last : first) + 1);
    setState(() {
      _isMultiSelectMode = true;
      _selectedPhotoIds
        ..clear()
        ..addAll(drag.before);
      if (drag.before.contains(drag.start)) {
        _selectedPhotoIds.removeAll(range);
      } else {
        _selectedPhotoIds.addAll(range);
      }
    });
  }

  void _moveDrag(Offset point) {
    final drag = _drag;
    if (drag == null || !drag.vertical.mounted) return;
    drag.moved = true;
    drag.point = point;
    // 超出视口时仍命中网格边缘，跳过两侧留白。
    final box = drag.vertical.context.findRenderObject() as RenderBox;
    if (box.size.width < 40 || box.size.height < 16) return;
    final local = box.globalToLocal(point);
    final hit = _photoAt(box.localToGlobal(Offset(
      local.dx.clamp(20, box.size.width - 20),
      local.dy.clamp(8, box.size.height - 8),
    )));
    if (hit != null) {
      _extendDrag(hit);
      final nearest = Scrollable.of(hit.context);
      drag.horizontal = nearest == drag.vertical ? null : nearest;
    }
    if (!_ticker().isActive) {
      _lastFrame = Duration.zero;
      _ticker().start();
    }
  }

  void _scrollFrame(Duration elapsed) {
    final drag = _drag!;
    final seconds = (elapsed - _lastFrame).inMicroseconds / 1000000;
    _lastFrame = elapsed;
    if (seconds == 0) return;
    for (final scroll in [drag.vertical, drag.horizontal]) {
      if (scroll == null || !scroll.mounted) continue;
      final box = scroll.context.findRenderObject() as RenderBox;
      final local = box.globalToLocal(drag.point);
      final vertical = scroll == drag.vertical;
      final distance = vertical ? local.dy : local.dx;
      final length = vertical ? box.size.height : box.size.width;
      const edge = 48.0;
      final speed = distance < edge
          ? distance - edge
          : distance > length - edge
              ? distance - length + edge
              : 0.0;
      if (speed == 0) continue;
      final position = scroll.position;
      final delta = speed.clamp(-edge, edge) * 16 * seconds;
      final next = (position.pixels + delta)
          .clamp(position.minScrollExtent, position.maxScrollExtent);
      if (next == position.pixels) continue;
      position.jumpTo(next);
      // 等懒加载列表完成布局再命中手指下的新照片。
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _drag == drag) _moveDrag(drag.point);
      });
      return;
    }
    _edgeTicker?.stop();
  }

  void _stopDrag() {
    _edgeTicker?.stop();
    _drag = null;
  }

  void _finishDrag() {
    if (_drag == null) return;
    setState(_stopDrag);
    if (_selectedPhotoIds.isEmpty) _exitMultiSelect();
  }

  /// 点按切换选中状态；清空后自动退出多选模式
  void _toggleSelection(PhotoItem photo) {
    if (_batchActive) return;
    setState(() {
      if (_selectedPhotoIds.contains(photo.id)) {
        _selectedPhotoIds.remove(photo.id);
        if (_selectedPhotoIds.isEmpty) {
          widget.onSelectionChanged?.call(false);
          _isMultiSelectMode = false;
        }
      } else {
        _selectedPhotoIds.add(photo.id);
      }
    });
  }

  /// 退出多选模式并清空选择
  void _exitMultiSelect() {
    if (_batchActive) {
      setState(() => _stopBatch = true);
      return;
    }
    _stopDrag();
    if (_isMultiSelectMode) widget.onSelectionChanged?.call(false);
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
      if (state.viewMode == 'month') {
        return _groupDateGroupsByMonth(state.dateGroups)
            .expand((g) => g.photos)
            .toList();
      }
      if (state.viewMode == 'year') {
        return _groupDateGroupsByYear(state.dateGroups)
            .expand((g) => g.photos)
            .toList();
      }
      return state.dateGroups.expand((g) => g.photos).toList();
    }
    if (state is GalleryAlbumPhotosLoaded) return state.photos;
    if (state is GallerySearchLoaded) return state.photos;
    return const [];
  }

  @override
  Widget build(BuildContext context) {
    return BlocConsumer<GalleryBloc, GalleryState>(
      listener: (context, state) {
        // 等待分页时可能已到旧列表底部，下一页布局后从原位置继续滑选。
        final drag = _drag;
        if (drag == null || !drag.moved) return;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted && _drag == drag) _moveDrag(drag.point);
        });
      },
      builder: (context, state) {
        final viewMode = _activeViewMode(context, state);
        final showBottomBar =
            !_isMultiSelectMode && MediaQuery.viewInsetsOf(context).bottom == 0;
        final page = Scaffold(
          backgroundColor: Colors.transparent,
          resizeToAvoidBottomInset: false,
          extendBody: !_isMultiSelectMode,
          bottomNavigationBar: _isMultiSelectMode
              ? _selectionBar()
              : (showBottomBar
                  ? GalleryBottomBar(
                      section: _section,
                      viewMode: viewMode,
                      showViewPicker: _showViewModeBar,
                      onSelectSection: _selectSection,
                      onToggleViewPicker: () =>
                          setState(() => _showViewModeBar = !_showViewModeBar),
                      onSelectViewMode: _selectViewMode,
                      onSearch: () => _showSearchDialog(context),
                    )
                  : null),
          body: Column(
            children: [
              _buildHeader(context, state),
              Expanded(
                child: _dragSurface(
                  _section == 0
                      ? _buildPhotosTab(context, state, viewMode)
                      : _buildCollectionsTab(context, state),
                ),
              ),
            ],
          ),
        );
        return AbsorbPointer(absorbing: _drag != null, child: page);
      },
    );
  }

  bool _batchActive = false;
  bool _stopBatch = false;
  int _completed = 0;

  Widget _selectionBar() {
    final color = Theme.of(context).colorScheme;
    return SafeArea(
        top: false,
        minimum: const EdgeInsets.fromLTRB(14, 8, 14, 10),
        child: GlassPanel(
            radius: 32,
            padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 6),
            child: _batchActive
                ? Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    child: Row(children: [
                      Expanded(
                          child: LinearProgressIndicator(
                              value: _completed / _selectedPhotoIds.length)),
                      const SizedBox(width: 12),
                      Text('$_completed / ${_selectedPhotoIds.length}'),
                      TextButton(
                          onPressed: () => setState(() => _stopBatch = true),
                          child: Text(context.tr('取消')))
                    ]))
                : Row(children: [
                    for (final (icon, label, action)
                        in <(IconData, String, VoidCallback)>[
                      (
                        CupertinoIcons.arrow_down_to_line_alt,
                        '下载',
                        () => _batch('download')
                      ),
                      (CupertinoIcons.heart, '收藏', () => _batch('favorite')),
                      (
                        CupertinoIcons.rectangle_stack_badge_plus,
                        '添加相册',
                        _chooseAlbum
                      ),
                      (CupertinoIcons.trash, '删除', () => _batch('delete')),
                    ])
                      Expanded(
                          child: InkWell(
                              borderRadius: BorderRadius.circular(20),
                              onTap: action,
                              child: Padding(
                                  padding:
                                      const EdgeInsets.symmetric(vertical: 6),
                                  child: Column(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Icon(icon,
                                            size: 23,
                                            color: label == '删除'
                                                ? color.error
                                                : color.primary),
                                        const SizedBox(height: 5),
                                        FittedBox(
                                            fit: BoxFit.scaleDown,
                                            child: Text(context.tr(label),
                                                style: TextStyle(
                                                    fontSize: 12,
                                                    fontWeight: FontWeight.w600,
                                                    color: label == '删除'
                                                        ? color.error
                                                        : color.primary)))
                                      ]))))
                  ])));
  }

  Future<void> _batch(String action) async {
    if (_batchActive || _saving) return;
    final bloc = context.read<GalleryBloc>();
    final selected = {
      for (final p in _collectPhotos(bloc.state))
        if (_selectedPhotoIds.contains(p.id)) p.id: p
    };
    if (selected.isEmpty || selected.length != _selectedPhotoIds.length) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(context.english
              ? 'List changed. Select items again.'
              : '列表已变化，请重新选择')));
      _exitMultiSelect();
      return;
    }
    final count = selected.length;
    if (action == 'delete') {
      final yes = await showDialog<bool>(
          context: context,
          builder: (ctx) => GlassAlert(
                  title: Text(
                      ctx.english ? 'Delete $count items?' : '删除选中的 $count 项？'),
                  content: Text(ctx.english
                      ? 'This deletes the originals from the NAS.'
                      : '将从 NAS 图库中删除原文件，请确认已备份。'),
                  actions: [
                    TextButton(
                        onPressed: () => Navigator.pop(ctx, false),
                        child: Text(ctx.tr('取消'))),
                    FilledButton(
                        style: FilledButton.styleFrom(
                            backgroundColor: Theme.of(ctx).colorScheme.error),
                        onPressed: () => Navigator.pop(ctx, true),
                        child: Text(ctx.tr('删除')))
                  ]));
      if (yes != true || !mounted || bloc.isClosed) return;
    }
    setState(() {
      _completed = 0;
      _batchActive = true;
      _stopBatch = false;
    });
    final succeeded = <String>{};
    String? failure;
    for (final item in selected.values) {
      if (!mounted || bloc.isClosed || _stopBatch) break;
      try {
        switch (action) {
          case 'download':
            await triggerDownload(
                url: WebProxyHelper.wrapIfWeb(item.originalUrl!),
                fileName: item.name);
          case 'favorite':
            await bloc.repository
                .favorite(bloc.server, bloc.sid, item.id, true);
          case 'delete':
            await bloc.repository.deletePhoto(
                server: bloc.server, sid: bloc.sid, photoId: item.id);
        }
        succeeded.add(item.id);
        if (mounted) setState(() => _completed++);
      } catch (e) {
        if (!mounted) return;
        if (SynologyErrorHelper.isSessionExpired(e)) {
          context.read<AuthBloc>().add(const AuthRefreshSession());
        }
        failure = SynologyErrorHelper.message(e);
        break;
      }
    }
    if (!mounted || bloc.isClosed) return;
    setState(() {
      _batchActive = false;
      _selectedPhotoIds.removeAll(succeeded);
    });
    if (_selectedPhotoIds.isEmpty) _exitMultiSelect();
    if (action == 'delete' && succeeded.isNotEmpty) bloc.add(GalleryRefresh());
    final result = context.english
        ? 'Completed $_completed of $count'
        : '已完成 $_completed / $count 项';
    ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(failure == null ? result : '$result。$failure')));
  }

  Widget _buildHeader(BuildContext context, GalleryState state) {
    // 多选模式：显示已选数量，并提供退出 / 全选
    if (_isMultiSelectMode) {
      return Container(
        padding: const EdgeInsets.fromLTRB(18, 14, 18, 16),
        constraints: const BoxConstraints(minHeight: 76),
        child: Row(
          children: [
            IconButton(
              icon: const Icon(CupertinoIcons.xmark, size: 22),
              onPressed: _exitMultiSelect,
              tooltip: MaterialLocalizations.of(context).closeButtonTooltip,
              style: IconButton.styleFrom(
                  backgroundColor: Theme.of(context).cardColor),
            ),
            Expanded(
              child: Center(
                child: Text(
                  context.english
                      ? '${_selectedPhotoIds.length} selected'
                      : '已选择 ${_selectedPhotoIds.length} 项',
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ),
            if (!_batchActive && state is GalleryAlbumPhotosLoaded)
              PopupMenuButton<String>(
                  onSelected: (value) => _albumAction(value, state),
                  itemBuilder: (_) => [
                        if (_selectedPhotoIds.length == 1)
                          PopupMenuItem(
                              value: 'cover', child: Text(context.tr('设为封面'))),
                        PopupMenuItem(
                            value: 'remove', child: Text(context.tr('从相册移除'))),
                      ]),
            TextButton(
              onPressed: _batchActive ? null : () => _selectAll(state),
              child: Text(context.tr('全选')),
            ),
          ],
        ),
      );
    }

    final canExit = widget.onExit != null || Navigator.canPop(context);
    return GlassHeading(
      context.tr(_section == 0 ? '图库' : '合集'),
      leading: canExit
          ? GlassPanel(
              blur: true,
              radius: 24,
              child: BackButton(onPressed: _handleHeaderBack),
            )
          : null,
      actions: [
        IconButton(
            tooltip: context.tr('上传照片'),
            icon: const Icon(CupertinoIcons.cloud_upload),
            onPressed: () => _pickAndUploadPhotos(context)),
        IconButton(
            tooltip: context.tr('创建相册'),
            icon: const Icon(CupertinoIcons.plus),
            onPressed: () => _createAlbum(const [])),
      ],
    );
  }

  Widget _buildPhotosTab(
      BuildContext context, GalleryState state, String viewMode) {
    if (state is GallerySearchLoaded) {
      return _buildSearchResults(context, state);
    }

    if (viewMode == 'folder') {
      return PhotoFolders(
        key: _folderKey,
        shared: _folderShared,
        onSharedChanged: (shared) => setState(() => _folderShared = shared),
        bottomPadding: _bottomScrollPadding(context),
      );
    }

    if (state is GalleryLoading) {
      return const Center(child: CircularProgressIndicator());
    }

    if (state is GalleryError) {
      return NasProblem(
          message: state.message,
          fullPage: true,
          retry: () => context.read<GalleryBloc>().add(GalleryRefresh()));
    }

    if (state is GalleryPhotosLoaded) {
      if (state.dateGroups.isEmpty) {
        return Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const GlassGlyph(
                  CupertinoIcons.photo_on_rectangle, Color(0xff347af0),
                  size: 58),
              const SizedBox(height: 12),
              Text(context.tr('暂无照片'),
                  style: Theme.of(context).textTheme.titleMedium),
              const SizedBox(height: 10),
              TextButton(
                  onPressed: () => _pickAndUploadPhotos(context),
                  child: Text(context.tr('上传照片'))),
            ],
          ),
        );
      }
      return switch (state.viewMode) {
        'month' => _buildMonthView(context, state),
        'year' => _buildYearView(context, state),
        _ => _buildDayView(context, state),
      };
    }

    return const SizedBox.shrink();
  }

  /// 月视图：按年月聚合，4 列密集网格
  Widget _buildMonthView(BuildContext context, GalleryPhotosLoaded state) {
    return _timeline(
        _groupDateGroupsByMonth(state.dateGroups), 4, state.hasMore);
  }

  /// 年视图：按年份聚合，每年横向滚动照片条
  Widget _buildYearView(BuildContext context, GalleryPhotosLoaded state) {
    final yearGroups = _groupDateGroupsByYear(state.dateGroups);

    return RefreshIndicator.adaptive(
      onRefresh: _reload,
      child: ListView.builder(
        padding: EdgeInsets.fromLTRB(0, 8, 0, _bottomScrollPadding(context)),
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
  List<PhotoSection> _groupDateGroupsByMonth(List<PhotoDateGroup> groups) {
    final Map<String, List<PhotoItem>> grouped = {};
    for (final g in groups) {
      final key = '${g.date.year}-${g.date.month.toString().padLeft(2, '0')}';
      grouped.putIfAbsent(key, () => []).addAll(g.photos);
    }
    final sections = grouped.entries.map((e) {
      final parts = e.key.split('-');
      return PhotoSection(
        label: '${parts[0]} 年 ${int.parse(parts[1])} 月',
        photos: e.value,
      );
    }).toList();
    sections.sort((a, b) => b.label.compareTo(a.label));
    return sections;
  }

  /// 将"按天分组"的数据重新聚合为"按年"
  List<PhotoSection> _groupDateGroupsByYear(List<PhotoDateGroup> groups) {
    final Map<String, List<PhotoItem>> grouped = {};
    for (final g in groups) {
      final key = '${g.date.year}';
      grouped.putIfAbsent(key, () => []).addAll(g.photos);
    }
    final sections = grouped.entries
        .map((e) => PhotoSection(label: '${e.key} 年', photos: e.value))
        .toList();
    sections.sort((a, b) => b.label.compareTo(a.label));
    return sections;
  }

  Widget _buildDayView(BuildContext context, GalleryPhotosLoaded state) {
    return _timeline([
      for (final group in state.dateGroups)
        PhotoSection(label: group.dateLabel, photos: group.photos)
    ], 3, state.hasMore);
  }

  /// Build only the rows in the viewport, even for a large burst on one day.
  Widget _timeline(List<PhotoSection> groups, int columns, bool more) {
    final rows = [
      for (final group in groups)
        for (int first = 0; first < group.photos.length; first += columns)
          (group, first)
    ];
    const gap = 3.0;
    return RefreshIndicator.adaptive(
        onRefresh: _reload,
        child: ListView.builder(
            key: PageStorageKey('timeline-$columns'),
            physics: const AlwaysScrollableScrollPhysics(),
            padding:
                EdgeInsets.fromLTRB(12, 0, 12, _bottomScrollPadding(context)),
            itemCount: rows.length + (more ? 1 : 0),
            itemBuilder: (context, row) {
              if (row == rows.length) {
                context.read<GalleryBloc>().add(GalleryLoadMore());
                return const Padding(
                    padding: GlassLayout.inset,
                    child: Center(child: CircularProgressIndicator.adaptive()));
              }
              final (group, first) = rows[row];
              return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (first == 0)
                      Padding(
                          padding: EdgeInsets.only(
                              top: row == 0 ? 12 : 22, bottom: 12),
                          child: Text(group.label,
                              style: Theme.of(context).textTheme.titleMedium)),
                    Padding(
                        padding: const EdgeInsets.only(bottom: gap),
                        child: Row(children: [
                          for (int i = first; i < first + columns; i++) ...[
                            if (i > first) const SizedBox(width: gap),
                            Expanded(
                                child: AspectRatio(
                                    aspectRatio: 1,
                                    child: i < group.photos.length
                                        ? _buildPhotoItem(
                                            context, group.photos[i],
                                            photos: group.photos, index: i)
                                        : const SizedBox.shrink()))
                          ]
                        ]))
                  ]);
            }));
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

    final hit = _PhotoHit(photo.id, context);
    final tile = GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () {
          // 多选模式下点按 = 切换选中；否则打开查看器
          if (_isMultiSelectMode) {
            _toggleSelection(photo);
          } else {
            _openPhotoViewer(context, photos ?? [photo], index);
          }
        },
        child: AnimatedScale(
            duration: glassMotion(context, 175),
            scale: isSelected ? .93 : 1,
            curve: Curves.easeOutCubic,
            child: ClipRRect(
              borderRadius: BorderRadius.circular(6),
              child: Stack(
                fit: StackFit.expand,
                children: [
                  SynoThumbnail(
                    thumbnailUrl: thumbnailUrl,
                    fit: BoxFit.cover,
                    placeholder: Container(
                      color: Theme.of(context).colorScheme.surfaceContainerLow,
                      child: const Icon(CupertinoIcons.photo_fill,
                          color: Color(0xFF3B82F6), size: 24),
                    ),
                    errorWidget: Container(
                      color: Theme.of(context).colorScheme.surfaceContainerLow,
                      child: Icon(CupertinoIcons.photo,
                          color: Theme.of(context).colorScheme.onSurfaceVariant,
                          size: 24),
                    ),
                  ),
                  if (photo.isVideo)
                    Positioned(
                      bottom: 6,
                      left: 6,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 6, vertical: 2),
                        decoration: BoxDecoration(
                          color: Colors.black54,
                          borderRadius: BorderRadius.circular(4),
                        ),
                        child: Text(
                          photo.videoDuration ?? context.tr('视频'),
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
                        width: 24,
                        height: 24,
                        decoration: BoxDecoration(
                          color: isSelected
                              ? const Color(0xFF2563EB)
                              : Colors.black.withValues(alpha: 0.35),
                          shape: BoxShape.circle,
                          border: Border.all(color: Colors.white, width: 1.5),
                        ),
                        child: isSelected
                            ? const Icon(CupertinoIcons.check_mark,
                                size: 14, color: Colors.white)
                            : null,
                      ),
                    ),
                ],
              ),
            )));
    return Semantics(
      key: ValueKey('media-${photo.id}'),
      container: true,
      label: photo.name,
      selected: _isMultiSelectMode ? isSelected : null,
      onLongPress: () {
        _startDrag(hit);
        _finishDrag();
      },
      child: MetaData(metaData: hit, child: tile),
    );
  }

  Widget _buildCollectionsTab(BuildContext context, GalleryState state) {
    if (_showingSharedInCollections) {
      return PhotoFolders(
        key: _sharedCollectionKey,
        shared: true,
        onExit: () => setState(() => _showingSharedInCollections = false),
        bottomPadding: _bottomScrollPadding(context),
      );
    }

    if (state is GalleryAlbumPhotosLoaded) {
      return _buildAlbumPhotosView(context, state);
    }

    final theme = Theme.of(context);
    final albumCount =
        state is GalleryAlbumsLoaded ? state.albums.length : null;
    Widget quickPill({
      required IconData icon,
      required String label,
      required VoidCallback onTap,
    }) =>
        Expanded(
          child: GlassPanel(
            radius: 24,
            onTap: onTap,
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
            child: Row(
              children: [
                Icon(icon, size: 20, color: theme.colorScheme.onSurface),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
          ),
        );

    return RefreshIndicator.adaptive(
      onRefresh: () async {
        final bloc = context.read<GalleryBloc>();
        final done = bloc.stream
            .firstWhere((s) => s is! GalleryLoading, orElse: () => bloc.state);
        bloc.add(GalleryLoadAlbums());
        await done;
      },
      child: CustomScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        slivers: [
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 18),
            sliver: SliverToBoxAdapter(
              child: Row(
                children: [
                  quickPill(
                    icon: CupertinoIcons.folder,
                    label: context.tr('文件夹'),
                    onTap: _openPersonalFolders,
                  ),
                  const SizedBox(width: 12),
                  quickPill(
                    icon: CupertinoIcons.person_2,
                    label: context.tr('共享空间'),
                    onTap: () =>
                        setState(() => _showingSharedInCollections = true),
                  ),
                ],
              ),
            ),
          ),
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(18, 0, 18, 12),
            sliver: SliverToBoxAdapter(
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      context.tr('相册'),
                      style: theme.textTheme.titleMedium
                          ?.copyWith(fontWeight: FontWeight.w700),
                    ),
                  ),
                  if (albumCount != null && albumCount > 0)
                    Text(
                      '$albumCount',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                ],
              ),
            ),
          ),
          if (state is GalleryLoading)
            const SliverFillRemaining(
              hasScrollBody: false,
              child: Center(child: CircularProgressIndicator()),
            )
          else if (state is GalleryError)
            SliverFillRemaining(
              hasScrollBody: false,
              child: NasProblem(
                message: state.message,
                fullPage: true,
                retry: () =>
                    context.read<GalleryBloc>().add(GalleryLoadAlbums()),
              ),
            )
          else if (state is GalleryAlbumsLoaded && state.albums.isEmpty)
            SliverFillRemaining(
              hasScrollBody: false,
              child: Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const GlassGlyph(
                        CupertinoIcons.rectangle_stack, Color(0xff347af0),
                        size: 58),
                    const SizedBox(height: 12),
                    Text(context.tr('暂无相册'),
                        style: theme.textTheme.titleMedium),
                    const SizedBox(height: 10),
                    TextButton(
                      onPressed: () => _createAlbum(const []),
                      child: Text(context.tr('创建相册')),
                    ),
                  ],
                ),
              ),
            )
          else if (state is GalleryAlbumsLoaded) ...[
            SliverPadding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              sliver: SliverGrid.builder(
                gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: 2,
                  mainAxisSpacing: 12,
                  crossAxisSpacing: 12,
                  childAspectRatio: 0.74,
                ),
                itemCount: state.albums.length,
                itemBuilder: (context, index) =>
                    _buildAlbumCard(context, state.albums[index]),
              ),
            ),
            if (state.hasMore) SliverToBoxAdapter(child: _more()),
            SliverToBoxAdapter(
              child: SizedBox(height: _bottomScrollPadding(context)),
            ),
          ] else
            const SliverFillRemaining(
              hasScrollBody: false,
              child: Center(child: CircularProgressIndicator()),
            ),
        ],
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
      child: GlassPanel(
        radius: 18,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Container(
                width: double.infinity,
                decoration: const BoxDecoration(
                  color: Color(0x232e89ee),
                  borderRadius: BorderRadius.vertical(top: Radius.circular(12)),
                ),
                child: album.coverUrl != null
                    ? SynoThumbnail(
                        thumbnailUrl: album.coverUrl!,
                        fit: BoxFit.cover,
                      )
                    : const Center(
                        child: Icon(CupertinoIcons.rectangle_stack_fill,
                            color: Color(0xFF3B82F6), size: 48),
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
                    context.english
                        ? '${album.photoCount} photos'
                        : '${album.photoCount} 张照片',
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

  Widget _buildAlbumPhotosView(
      BuildContext context, GalleryAlbumPhotosLoaded state) {
    return Column(
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
          child: Row(
            children: [
              IconButton(
                icon: const Icon(CupertinoIcons.chevron_back),
                onPressed: () =>
                    context.read<GalleryBloc>().add(GalleryBackToAlbums()),
              ),
              Expanded(
                child: Text(
                  state.albumName,
                  style: const TextStyle(
                      fontSize: 16, fontWeight: FontWeight.w600),
                ),
              ),
              PopupMenuButton<String>(
                  onSelected: (value) => _albumAction(value, state),
                  itemBuilder: (_) => [
                        PopupMenuItem(
                            value: 'rename', child: Text(context.tr('重命名相册'))),
                        PopupMenuItem(
                            value: 'delete', child: Text(context.tr('删除相册'))),
                      ]),
              Text(
                context.english
                    ? '${state.photos.length} photos'
                    : '${state.photos.length} 张',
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
              ? Center(child: Text(context.tr('相册为空')))
              : GridView.builder(
                  padding: EdgeInsets.fromLTRB(
                      12, 0, 12, _bottomScrollPadding(context)),
                  gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: 3,
                    mainAxisSpacing: 3,
                    crossAxisSpacing: 3,
                  ),
                  itemCount: state.photos.length + (state.hasMore ? 1 : 0),
                  itemBuilder: (context, index) {
                    if (index == state.photos.length) return _more();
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
                onPressed: () =>
                    context.read<GalleryBloc>().add(GalleryClearSearch()),
                icon: const Icon(CupertinoIcons.xmark, size: 16),
                label: Text(context.tr('清除')),
              ),
            ],
          ),
        ),
        Expanded(
          child: state.photos.isEmpty
              ? Center(child: Text('没有找到 "${state.keyword}" 相关照片'))
              : GridView.builder(
                  padding: EdgeInsets.fromLTRB(
                      12, 0, 12, _bottomScrollPadding(context)),
                  gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: 3,
                    mainAxisSpacing: 3,
                    crossAxisSpacing: 3,
                  ),
                  itemCount: state.photos.length + (state.hasMore ? 1 : 0),
                  itemBuilder: (context, index) {
                    if (index == state.photos.length) return _more();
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
    void submit(BuildContext ctx, String raw) {
      final keyword = raw.trim();
      if (keyword.isNotEmpty) {
        if (_section != 0 || _showingSharedInCollections) {
          setState(() {
            _section = 0;
            _showingSharedInCollections = false;
          });
        }
        context.read<GalleryBloc>().add(GallerySearch(keyword: keyword));
      }
      Navigator.pop(ctx);
    }

    showDialog(
      context: context,
      builder: (ctx) => GlassAlert(
        title: Text(context.tr('搜索照片')),
        content: TextField(
          controller: controller,
          autofocus: true,
          decoration: InputDecoration(
            labelText: context.tr('关键词'),
            border: const OutlineInputBorder(),
          ),
          onSubmitted: (value) {
            if (value.trim().isNotEmpty) {
              submit(ctx, value);
            }
          },
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text(context.tr('取消')),
          ),
          FilledButton(
            onPressed: () => submit(ctx, controller.text),
            child: Text(context.tr('搜索')),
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
    context.read<MusicCubit?>()?.pause();
    final bloc = context.read<GalleryBloc>();
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => PhotoViewerPage(
          photos: photos,
          initialIndex: initialIndex,
          buildOriginalUrl: (photo) =>
              photo.originalUrl ??
              bloc.repository.getOriginalUrl(
                server: bloc.server,
                sid: bloc.sid,
                photoId: photo.id,
                cacheKey: photo.cacheKey,
              ),
          onFavorite: (photo, value) =>
              bloc.repository.favorite(bloc.server, bloc.sid, photo.id, value),
          onDescribe: (photo, text) =>
              bloc.repository.describe(bloc.server, bloc.sid, photo.id, text),
          onShare: (photo) =>
              bloc.repository.sharePhoto(bloc.server, bloc.sid, photo),
          onDelete: (photo) async {
            await bloc.repository.deletePhoto(
              server: bloc.server,
              sid: bloc.sid,
              photoId: photo.id,
            );
            // 删除后刷新列表（若在相册视图内返回时会重新加载）
            if (!bloc.isClosed) bloc.add(GalleryRefresh());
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
      if (!context.mounted) return;
      if (files.isEmpty) {
        messenger.showSnackBar(SnackBar(content: Text(context.tr('读取照片失败'))));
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

      final msg = fail == 0 ? '已上传 $ok 张照片，索引后显示在时间线' : '成功 $ok 张，失败 $fail 张';
      messenger.showSnackBar(SnackBar(content: Text(msg)));
      if (ok > 0 && context.mounted) {
        context.read<ActivityCubit?>()?.record('上传 $ok 张照片');
        // 索引需要几秒，延迟刷新
        await Future.delayed(const Duration(seconds: 3));
        if (!bloc.isClosed) bloc.add(GalleryRefresh());
      }
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('选择照片失败，请检查相册访问权限')),
        );
      }
    }
  }

  Widget _more() => Center(
      child: TextButton(
          onPressed: () => context.read<GalleryBloc>().add(GalleryLoadMore()),
          child: Text(context.tr('加载更多'))));

  Future<String?> _nameDialog(String title, [String initial = '']) {
    var name = initial;
    return showDialog<String>(
        context: context,
        builder: (ctx) => GlassAlert(
                title: Text(title),
                content: TextFormField(
                    initialValue: initial,
                    autofocus: true,
                    decoration: InputDecoration(labelText: context.tr('相册名称')),
                    onChanged: (v) => name = v),
                actions: [
                  TextButton(
                      onPressed: () => Navigator.pop(ctx),
                      child: Text(context.tr('取消'))),
                  FilledButton(
                      onPressed: () {
                        if (name.trim().isNotEmpty) {
                          Navigator.pop(ctx, name.trim());
                        }
                      },
                      child: Text(context.tr('保存')))
                ]));
  }

  bool _saving = false;
  Future<void> _change(
      Future<void> Function(GalleryBloc) action, String message,
      {GalleryEvent? after}) async {
    if (_saving || _batchActive || !mounted) return;
    _saving = true;
    final bloc = context.read<GalleryBloc>();
    try {
      await action(bloc);
      if (!mounted || bloc.isClosed) return;
      _exitMultiSelect();
      if (after != null && _section == 1) bloc.add(after);
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(message)));
    } catch (e) {
      if (!mounted) return;
      if (SynologyErrorHelper.isSessionExpired(e)) {
        context.read<AuthBloc>().add(const AuthRefreshSession());
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('操作失败。${SynologyErrorHelper.message(e)}')));
      }
    } finally {
      _saving = false;
    }
  }

  Future<void> _createAlbum(List<String> ids) async {
    final name = await _nameDialog(context.tr('创建相册'));
    if (name == null) return;
    await _change((b) => b.repository.createAlbum(b.server, b.sid, name, ids),
        '已创建相册「$name」',
        after: GalleryLoadAlbums());
  }

  Future<void> _chooseAlbum() async {
    if (_saving || _batchActive) return;
    final ids = _selectedPhotoIds.toList();
    final b = context.read<GalleryBloc>();
    final albums = <Album>[];
    try {
      while (true) {
        final page = await b.repository
            .listAlbums(server: b.server, sid: b.sid, offset: albums.length);
        if (!mounted || b.isClosed) return;
        if (albums.isNotEmpty &&
            page.items.isNotEmpty &&
            albums.last.id == page.items.last.id) {
          break;
        }
        albums.addAll(page.items);
        if (!page.hasMore) break;
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(context.tr('读取相册失败'))));
      }
      return;
    }
    if (!mounted) return;
    final choice = await showModalBottomSheet<String>(
        context: context,
        builder: (ctx) => SafeArea(
                child: ListView(shrinkWrap: true, children: [
              ListTile(
                  leading: const Icon(CupertinoIcons.plus),
                  title: Text(context.tr('新建相册')),
                  onTap: () => Navigator.pop(ctx, '')),
              for (final album in albums)
                ListTile(
                    leading: const Icon(CupertinoIcons.rectangle_stack),
                    title: Text(album.name),
                    subtitle: Text('${album.photoCount} 张 · ID ${album.id}'),
                    onTap: () => Navigator.pop(ctx, album.id)),
            ])));
    if (choice == null || !mounted) return;
    if (choice.isEmpty) return _createAlbum(ids);
    await _change(
        (b) => b.repository.changeAlbumItems(b.server, b.sid, choice, ids),
        '已添加 ${ids.length} 项',
        after: GalleryRefresh());
  }

  Future<void> _albumAction(
      String action, GalleryAlbumPhotosLoaded state) async {
    final id = state.albumId;
    final ids = _selectedPhotoIds.toList();
    if (action == 'rename') {
      final name = await _nameDialog(context.tr('重命名相册'), state.albumName);
      if (!mounted || name == null || name == state.albumName) return;
      await _change((b) => b.repository.renameAlbum(b.server, b.sid, id, name),
          context.tr('已重命名'),
          after: GalleryOpenAlbum(albumId: id, albumName: name));
    } else if (action == 'cover') {
      await _change(
          (b) => b.repository.setAlbumCover(b.server, b.sid, id, ids.single),
          context.tr('已更新相册封面'));
    } else {
      final delete = action == 'delete';
      final ok = await showDialog<bool>(
          context: context,
          builder: (ctx) => GlassAlert(
                  title: Text(delete
                      ? context.english
                          ? 'Delete “${state.albumName}”?'
                          : '删除「${state.albumName}」？'
                      : context.english
                          ? 'Remove ${ids.length} items from this album?'
                          : '从相册移除 ${ids.length} 项？'),
                  content: Text(context.tr('原始文件将保留在图库中。')),
                  actions: [
                    TextButton(
                        onPressed: () => Navigator.pop(ctx),
                        child: Text(context.tr('取消'))),
                    FilledButton(
                        onPressed: () => Navigator.pop(ctx, true),
                        child: Text(
                            delete ? context.tr('删除相册') : context.tr('移除')))
                  ]));
      if (!mounted || ok != true) return;
      if (delete) {
        await _change((b) => b.repository.deleteAlbum(b.server, b.sid, id),
            context.tr('已删除相册'),
            after: GalleryLoadAlbums());
      } else {
        await _change(
            (b) => b.repository
                .changeAlbumItems(b.server, b.sid, id, ids, remove: true),
            context.tr('已从相册移除'),
            after: GalleryRefresh());
      }
    }
  }
}

class _PhotoHit {
  final String id;
  final BuildContext context;
  const _PhotoHit(this.id, this.context);
}

class _PhotoDrag {
  final String start;
  final Set<String> before;
  final ScrollableState vertical;
  ScrollableState? horizontal;
  GalleryState? state;
  List<String> ids = [];
  String? end;
  bool moved = false;
  Offset point = Offset.zero;
  _PhotoDrag(this.start, this.before, this.vertical);
}
