/// 照片项
class PhotoItem {
  final String id;
  final String path;
  final int? folderId;
  final String name;
  final String? thumbnailUrl;
  final String? originalUrl;
  final int? fileSize;
  final int? dateTaken;
  final int? dateModified;
  final int? width;
  final int? height;
  final String? type; // photo, video
  final String? videoDuration;

  /// SYNO.Foto 缩略图缓存键，构造缩略图/原图 URL 时必带，
  /// 缺失时 NAS 端可能拒绝返回图片
  final String? cacheKey;

  const PhotoItem({
    required this.id,
    required this.path,
    this.folderId,
    required this.name,
    this.thumbnailUrl,
    this.originalUrl,
    this.fileSize,
    this.dateTaken,
    this.dateModified,
    this.width,
    this.height,
    this.type,
    this.videoDuration,
    this.cacheKey,
  });

  factory PhotoItem.fromMap(Map<String, dynamic> data) {
    return PhotoItem(
      id: data['id']?.toString() ?? '',
      folderId: _parseInt(data['folder_id']),
      path: data['path']?.toString() ?? '',
      name: data['name']?.toString() ?? '',
      thumbnailUrl: data['thumbnail_url']?.toString(),
      originalUrl: data['original_url']?.toString(),
      fileSize: _parseInt(data['file_size']),
      dateTaken: _parseInt(data['date_taken']),
      dateModified: _parseInt(data['date_modified']),
      width: _parseInt(data['width']),
      height: _parseInt(data['height']),
      type: data['type']?.toString(),
      videoDuration: data['video_duration']?.toString(),
      cacheKey: data['cache_key']?.toString(),
    );
  }

  bool get isVideo => type == 'video';

  DateTime? get takenDate => dateTaken != null
      ? DateTime.fromMillisecondsSinceEpoch(dateTaken! * 1000)
      : null;
}

/// 相册
class Album {
  final String id;
  final String name;
  final String? description;
  final String? coverUrl;
  final int photoCount;
  final int? createdAt;
  final int? modifiedAt;
  final bool isOwner;

  const Album({
    required this.id,
    required this.name,
    this.description,
    this.coverUrl,
    this.photoCount = 0,
    this.createdAt,
    this.modifiedAt,
    this.isOwner = true,
  });

  factory Album.fromMap(Map<String, dynamic> data) {
    return Album(
      id: data['id']?.toString() ?? '',
      name: data['name']?.toString() ?? '',
      description: data['description']?.toString(),
      coverUrl: data['cover_url']?.toString(),
      photoCount: _parseInt(data['photo_count']) ?? 0,
      createdAt: _parseInt(data['created_at']),
      modifiedAt: _parseInt(data['modified_at']),
      isOwner: data['is_owner'] == true,
    );
  }
}

/// 按日期分组的照片
class PhotoDateGroup {
  final DateTime date;
  final List<PhotoItem> photos;

  const PhotoDateGroup({
    required this.date,
    required this.photos,
  });

  String get dateLabel {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final dateOnly = DateTime(date.year, date.month, date.day);

    if (dateOnly == today) return '今天';
    if (dateOnly == today.subtract(const Duration(days: 1))) return '昨天';

    return '${date.year}年${date.month}月${date.day}日';
  }
}

int? _parseInt(dynamic v) {
  if (v == null) return null;
  if (v is int) return v;
  if (v is num) return v.toInt();
  if (v is String) return int.tryParse(v);
  return null;
}
