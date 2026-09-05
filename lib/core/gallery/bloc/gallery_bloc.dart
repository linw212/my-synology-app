import 'dart:async';
import 'package:flutter_bloc/flutter_bloc.dart';
import '../models/photo_item.dart';
import '../repositories/gallery_repository.dart';

// ===== Events =====

abstract class GalleryEvent {}

/// 加载个人空间照片
class GalleryLoadPhotos extends GalleryEvent {}

/// 加载相册列表
class GalleryLoadAlbums extends GalleryEvent {}

/// 进入相册
class GalleryOpenAlbum extends GalleryEvent {
  final String albumId;
  final String albumName;
  GalleryOpenAlbum({required this.albumId, required this.albumName});
}

/// 返回相册列表
class GalleryBackToAlbums extends GalleryEvent {}

/// 加载更多照片
class GalleryLoadMore extends GalleryEvent {}

/// 切换视图模式
class GalleryChangeViewMode extends GalleryEvent {
  final String viewMode; // day, month, year, folder
  GalleryChangeViewMode({required this.viewMode});
}

/// 搜索照片
class GallerySearch extends GalleryEvent {
  final String keyword;
  GallerySearch({required this.keyword});
}

/// 清除搜索
class GalleryClearSearch extends GalleryEvent {}

/// 刷新
class GalleryRefresh extends GalleryEvent {}

// ===== States =====

abstract class GalleryState {}

class GalleryInitial extends GalleryState {}

class GalleryLoading extends GalleryState {}

/// 照片列表（按日期分组）
class GalleryPhotosLoaded extends GalleryState {
  final List<PhotoDateGroup> dateGroups;
  final int total;
  final bool hasMore;
  final String viewMode;

  GalleryPhotosLoaded({
    required this.dateGroups,
    required this.total,
    this.hasMore = false,
    this.viewMode = 'day',
  });
}

/// 相册列表
class GalleryAlbumsLoaded extends GalleryState {
  final List<Album> albums;
  final int total;

  GalleryAlbumsLoaded({
    required this.albums,
    required this.total,
  });
}

/// 相册内照片
class GalleryAlbumPhotosLoaded extends GalleryState {
  final String albumId;
  final String albumName;
  final List<PhotoItem> photos;
  final int total;

  GalleryAlbumPhotosLoaded({
    required this.albumId,
    required this.albumName,
    required this.photos,
    required this.total,
  });
}

/// 搜索结果
class GallerySearchLoaded extends GalleryState {
  final List<PhotoItem> photos;
  final int total;
  final String keyword;

  GallerySearchLoaded({
    required this.photos,
    required this.total,
    required this.keyword,
  });
}

/// 错误
class GalleryError extends GalleryState {
  final String message;
  GalleryError(this.message);
}

/// 操作消息
class GalleryMessage extends GalleryState {
  final String message;
  GalleryMessage(this.message);
}

/// SID 过期
class GallerySessionExpired extends GalleryState {}

// ===== BLoC =====

class GalleryBloc extends Bloc<GalleryEvent, GalleryState> {
  final GalleryRepository _repository;
  final String _server;
  final String _sid;

  // 当前状态
  String _viewMode = 'day';
  int _currentOffset = 0;
  static const int _pageSize = 100;
  String? _currentAlbumId;
  List<PhotoItem> _allPhotos = [];
  List<PhotoDateGroup> _allDateGroups = [];

  GalleryBloc({
    required GalleryRepository repository,
    required String server,
    required String sid,
  })  : _repository = repository,
        _server = server,
        _sid = sid,
        super(GalleryInitial()) {
    on<GalleryLoadPhotos>(_onLoadPhotos);
    on<GalleryLoadAlbums>(_onLoadAlbums);
    on<GalleryOpenAlbum>(_onOpenAlbum);
    on<GalleryBackToAlbums>(_onBackToAlbums);
    on<GalleryLoadMore>(_onLoadMore);
    on<GalleryChangeViewMode>(_onChangeViewMode);
    on<GallerySearch>(_onSearch);
    on<GalleryClearSearch>(_onClearSearch);
    on<GalleryRefresh>(_onRefresh);

    // 启动后加载照片
    add(GalleryLoadPhotos());
  }

  GalleryRepository get repository => _repository;
  String get server => _server;
  String get sid => _sid;

  /// 从异常信息中解析 error code
  int? _parseErrorCode(Object e) {
    final str = e.toString();
    final match = RegExp(r':\s*(\d+)').firstMatch(str);
    if (match != null) {
      return int.tryParse(match.group(1)!);
    }
    return null;
  }

  bool _isSessionExpired(Object e) => _parseErrorCode(e) == 119;

  /// 将照片按日期分组
  List<PhotoDateGroup> _groupByDate(List<PhotoItem> photos) {
    final Map<String, List<PhotoItem>> grouped = {};
    for (final photo in photos) {
      final date = photo.takenDate ?? DateTime.now();
      final dateKey = '${date.year}-${date.month}-${date.day}';
      grouped.putIfAbsent(dateKey, () => []).add(photo);
    }

    final groups = grouped.entries.map((entry) {
      final firstPhoto = entry.value.first;
      final date = firstPhoto.takenDate ?? DateTime.now();
      return PhotoDateGroup(date: date, photos: entry.value);
    }).toList();

    // 按日期降序排列
    groups.sort((a, b) => b.date.compareTo(a.date));
    return groups;
  }

  Future<void> _onLoadPhotos(
      GalleryLoadPhotos event, Emitter<GalleryState> emit) async {
    emit(GalleryLoading());
    try {
      _currentOffset = 0;
      _allPhotos = [];
      _allDateGroups = [];
      _currentAlbumId = null;

      final result = await _repository.listPersonalPhotos(
        server: _server,
        sid: _sid,
        offset: _currentOffset,
        limit: _pageSize,
      );

      _allPhotos = result.items;
      _allDateGroups = _groupByDate(_allPhotos);

      emit(GalleryPhotosLoaded(
        dateGroups: _allDateGroups,
        total: result.total,
        hasMore: result.hasMore,
        viewMode: _viewMode,
      ));
    } catch (e) {
      if (_isSessionExpired(e)) {
        emit(GallerySessionExpired());
        return;
      }
      emit(GalleryError('加载照片失败: $e'));
    }
  }

  Future<void> _onLoadAlbums(
      GalleryLoadAlbums event, Emitter<GalleryState> emit) async {
    emit(GalleryLoading());
    try {
      final result = await _repository.listAlbums(
        server: _server,
        sid: _sid,
      );

      emit(GalleryAlbumsLoaded(
        albums: result.items,
        total: result.total,
      ));
    } catch (e) {
      if (_isSessionExpired(e)) {
        emit(GallerySessionExpired());
        return;
      }
      emit(GalleryError('加载相册失败: $e'));
    }
  }

  Future<void> _onOpenAlbum(
      GalleryOpenAlbum event, Emitter<GalleryState> emit) async {
    emit(GalleryLoading());
    try {
      _currentAlbumId = event.albumId;

      final result = await _repository.listAlbumPhotos(
        server: _server,
        sid: _sid,
        albumId: event.albumId,
      );

      emit(GalleryAlbumPhotosLoaded(
        albumId: event.albumId,
        albumName: event.albumName,
        photos: result.items,
        total: result.total,
      ));
    } catch (e) {
      if (_isSessionExpired(e)) {
        emit(GallerySessionExpired());
        return;
      }
      emit(GalleryError('加载相册照片失败: $e'));
    }
  }

  void _onBackToAlbums(
      GalleryBackToAlbums event, Emitter<GalleryState> emit) {
    _currentAlbumId = null;
    add(GalleryLoadAlbums());
  }

  Future<void> _onLoadMore(
      GalleryLoadMore event, Emitter<GalleryState> emit) async {
    final currentState = state;
    if (currentState is! GalleryPhotosLoaded || !currentState.hasMore) return;

    try {
      _currentOffset += _pageSize;
      final result = await _repository.listPersonalPhotos(
        server: _server,
        sid: _sid,
        offset: _currentOffset,
        limit: _pageSize,
      );

      _allPhotos.addAll(result.items);
      _allDateGroups = _groupByDate(_allPhotos);

      emit(GalleryPhotosLoaded(
        dateGroups: _allDateGroups,
        total: result.total,
        hasMore: result.hasMore,
        viewMode: _viewMode,
      ));
    } catch (e) {
      _currentOffset -= _pageSize;
    }
  }

  void _onChangeViewMode(
      GalleryChangeViewMode event, Emitter<GalleryState> emit) {
    _viewMode = event.viewMode;
    final currentState = state;
    if (currentState is GalleryPhotosLoaded) {
      emit(GalleryPhotosLoaded(
        dateGroups: currentState.dateGroups,
        total: currentState.total,
        hasMore: currentState.hasMore,
        viewMode: _viewMode,
      ));
    }
  }

  Future<void> _onSearch(
      GallerySearch event, Emitter<GalleryState> emit) async {
    if (event.keyword.trim().isEmpty) return;

    emit(GalleryLoading());
    try {
      final result = await _repository.searchPhotos(
        server: _server,
        sid: _sid,
        keyword: event.keyword,
      );

      emit(GallerySearchLoaded(
        photos: result.items,
        total: result.total,
        keyword: event.keyword,
      ));
    } catch (e) {
      if (_isSessionExpired(e)) {
        emit(GallerySessionExpired());
        return;
      }
      emit(GalleryError('搜索失败: $e'));
    }
  }

  void _onClearSearch(
      GalleryClearSearch event, Emitter<GalleryState> emit) {
    add(GalleryLoadPhotos());
  }

  Future<void> _onRefresh(
      GalleryRefresh event, Emitter<GalleryState> emit) async {
    if (_currentAlbumId != null) {
      add(GalleryOpenAlbum(
        albumId: _currentAlbumId!,
        albumName: '',
      ));
    } else {
      add(GalleryLoadPhotos());
    }
  }
}
