import 'package:flutter_bloc/flutter_bloc.dart';
import '../models/photo_item.dart';
import '../../utils/session_error_helper.dart';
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
  final bool hasMore;
  final List<Album> albums;
  final int total;

  GalleryAlbumsLoaded({
    this.hasMore = false,
    required this.albums,
    required this.total,
  });
}

/// 相册内照片
class GalleryAlbumPhotosLoaded extends GalleryState {
  final bool hasMore;
  final String albumId;
  final String albumName;
  final List<PhotoItem> photos;
  final int total;

  GalleryAlbumPhotosLoaded({
    this.hasMore = false,
    required this.albumId,
    required this.albumName,
    required this.photos,
    required this.total,
  });
}

/// 搜索结果
class GallerySearchLoaded extends GalleryState {
  final bool hasMore;
  final List<PhotoItem> photos;
  final int total;
  final String keyword;

  GallerySearchLoaded({
    this.hasMore = false,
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
  GalleryEvent _query = GalleryLoadPhotos();
  int _revision = 0;
  bool _paging = false;
  List<PhotoItem> _photos = [];
  List<Album> _albums = [];

  GalleryBloc(
      {required GalleryRepository repository,
      required String server,
      required String sid})
      : _repository = repository,
        _server = server,
        _sid = sid,
        super(GalleryInitial()) {
    on<GalleryEvent>(_handle);
    add(_query);
  }
  GalleryRepository get repository => _repository;
  String get server => _server;
  String get sid => _sid;
  String get viewMode => _viewMode;

  Future<void> _handle(GalleryEvent event, Emitter<GalleryState> emit) async {
    if (event is GalleryChangeViewMode) {
      _viewMode = event.viewMode;
      final current = state;
      if (current is GalleryPhotosLoaded) {
        emit(GalleryPhotosLoaded(
            dateGroups: current.dateGroups,
            total: current.total,
            hasMore: current.hasMore,
            viewMode: _viewMode));
      }
      return;
    }
    final more = event is GalleryLoadMore;
    if (more) {
      if (_paging) return;
      final current = state;
      if (!(current is GalleryPhotosLoaded && current.hasMore ||
          current is GalleryAlbumPhotosLoaded && current.hasMore ||
          current is GallerySearchLoaded && current.hasMore ||
          current is GalleryAlbumsLoaded && current.hasMore)) {
        return;
      }
      _paging = true;
    } else {
      if (event is GalleryBackToAlbums) event = GalleryLoadAlbums();
      if (event is GalleryClearSearch) event = GalleryLoadPhotos();
      if (event is! GalleryRefresh) _query = event;
      ++_revision;
      _paging = false;
      _photos = [];
      _albums = [];
      emit(GalleryLoading());
    }
    final revision = _revision;
    final query = _query;
    try {
      if (query is GalleryLoadAlbums) {
        final result = await _repository.listAlbums(
            server: _server, sid: _sid, offset: _albums.length);
        if (revision != _revision) return;
        _albums = [..._albums, ...result.items];
        emit(GalleryAlbumsLoaded(
            albums: _albums, total: result.total, hasMore: result.hasMore));
        return;
      }
      final offset = _photos.length;
      final result = await (query is GalleryOpenAlbum
          ? _repository.listAlbumPhotos(
              server: _server,
              sid: _sid,
              albumId: query.albumId,
              offset: offset)
          : query is GallerySearch
              ? _repository.searchPhotos(
                  server: _server,
                  sid: _sid,
                  keyword: query.keyword,
                  offset: offset)
              : _repository.listPersonalPhotos(
                  server: _server, sid: _sid, offset: offset));
      if (revision != _revision) return;
      _photos = [..._photos, ...result.items];
      if (query is GalleryOpenAlbum) {
        emit(GalleryAlbumPhotosLoaded(
            albumId: query.albumId,
            albumName: query.albumName,
            photos: _photos,
            total: result.total,
            hasMore: result.hasMore));
      } else if (query is GallerySearch) {
        emit(GallerySearchLoaded(
            photos: _photos,
            total: result.total,
            keyword: query.keyword,
            hasMore: result.hasMore));
      } else {
        emit(GalleryPhotosLoaded(
            dateGroups: _groupByDate(_photos),
            total: result.total,
            hasMore: result.hasMore,
            viewMode: _viewMode));
      }
    } catch (e) {
      if (revision == _revision) {
        emit(SynologyErrorHelper.isSessionExpired(e)
            ? GallerySessionExpired()
            : GalleryError('加载失败。${SynologyErrorHelper.message(e)}'));
      }
    } finally {
      if (revision == _revision) _paging = false;
    }
  }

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
}
