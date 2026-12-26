/// 共享文件夹
class SharedFolder {
  final String path; // 文件夹路径，如 "/home"
  final String name; // 显示名称
  final String? realPath; // 实际物理路径，如 "/volume1/homes"
  final String? owner; // 所有者用户名
  final String? group; // 所有者组名
  final int? mtime; // 最后修改时间（Unix 秒）
  final int? crtime; // 创建时间（Unix 秒）
  final String? shareRight; // 共享权限："RW" / "RO"
  final int? posix; // POSIX 权限

  const SharedFolder({
    required this.path,
    required this.name,
    this.realPath,
    this.owner,
    this.group,
    this.mtime,
    this.crtime,
    this.shareRight,
    this.posix,
  });

  factory SharedFolder.fromMap(Map<String, dynamic> data) {
    final additional = data['additional'] as Map<String, dynamic>?;
    final ownerData = additional?['owner'] as Map<String, dynamic>?;
    final timeData = additional?['time'] as Map<String, dynamic>?;
    final permData = additional?['perm'] as Map<String, dynamic>?;

    return SharedFolder(
      path: data['path']?.toString() ?? '',
      name: data['name']?.toString() ?? '',
      realPath: additional?['real_path']?.toString(),
      owner: ownerData?['user']?.toString(),
      group: ownerData?['group']?.toString(),
      mtime: _parseInt(timeData?['mtime']),
      crtime: _parseInt(timeData?['crtime']),
      shareRight: permData?['share_right']?.toString(),
      posix: _parseInt(permData?['posix']),
    );
  }

  bool get isReadWrite => shareRight == 'RW';

  String get displayPath => realPath ?? path;
}

/// 文件 / 文件夹条目
class FileItem {
  final String path; // 完整路径，如 "/home/Documents/report.pdf"
  final String name; // 文件/文件夹名
  final bool isDir; // 是否是文件夹
  final int? size; // 文件大小（字节），文件夹为 0
  final int? mtime; // 最后修改时间（Unix 秒）
  final int? crtime; // 创建时间（Unix 秒）
  final int? atime; // 最后访问时间（Unix 秒）
  final String? ownerUser; // 所有者用户名
  final String? ownerGroup; // 所有者组名
  final int? posix; // POSIX 权限
  final bool? aclAppend;
  final bool? aclDelete;
  final bool? aclExec;
  final bool? aclRead;
  final bool? aclWrite;

  const FileItem({
    required this.path,
    required this.name,
    required this.isDir,
    this.size,
    this.mtime,
    this.crtime,
    this.atime,
    this.ownerUser,
    this.ownerGroup,
    this.posix,
    this.aclAppend,
    this.aclDelete,
    this.aclExec,
    this.aclRead,
    this.aclWrite,
  });

  factory FileItem.fromMap(Map<String, dynamic> data) {
    final additional = data['additional'] as Map<String, dynamic>?;
    final timeData = additional?['time'] as Map<String, dynamic>?;
    final permData = additional?['perm'] as Map<String, dynamic>?;
    final aclData = permData?['acl'] as Map<String, dynamic>?;
    final ownerData = additional?['owner'] as Map<String, dynamic>?;

    return FileItem(
      path: data['path']?.toString() ?? '',
      name: data['name']?.toString() ?? '',
      isDir: data['isdir'] == true,
      size: _parseInt(additional?['size']),
      mtime: _parseInt(timeData?['mtime']),
      crtime: _parseInt(timeData?['crtime']),
      atime: _parseInt(timeData?['atime']),
      ownerUser: ownerData?['user']?.toString(),
      ownerGroup: ownerData?['group']?.toString(),
      posix: _parseInt(permData?['posix']),
      aclAppend: aclData?['append'] as bool?,
      aclDelete: aclData?['del'] as bool?,
      aclExec: aclData?['exec'] as bool?,
      aclRead: aclData?['read'] as bool?,
      aclWrite: aclData?['write'] as bool?,
    );
  }

  /// 文件扩展名（小写，不含点号）
  String get extension {
    if (isDir) return '';
    final parts = name.split('.');
    return parts.length > 1 ? parts.last.toLowerCase() : '';
  }

  /// 是否是图片
  bool get isImage => [
        'jpg',
        'jpeg',
        'png',
        'gif',
        'bmp',
        'webp',
        'heic',
        'heif',
        'tiff',
        'svg'
      ].contains(extension);

  /// 是否是视频
  bool get isVideo => [
        'mp4',
        'avi',
        'mkv',
        'mov',
        'wmv',
        'flv',
        'webm',
        'm4v',
        'ts'
      ].contains(extension);

  /// 是否是音频
  bool get isAudio => ['mp3', 'wav', 'flac', 'aac', 'ogg', 'm4a', 'wma', 'opus']
      .contains(extension);

  /// 是否支持缩略图
  bool get hasThumbnail => isImage || isVideo;
}

int? _parseInt(dynamic v) {
  if (v == null) return null;
  if (v is int) return v;
  if (v is num) return v.toInt();
  if (v is String) return int.tryParse(v);
  return null;
}

/// 文件共享链接
class SharingLink {
  final String id;
  final String path;
  final String name;
  final String? url;
  final String? token;
  final bool hasPassword;
  final int? expireTime;
  final bool isExpired;
  final int? createTime;

  const SharingLink({
    required this.id,
    required this.path,
    required this.name,
    this.url,
    this.token,
    this.hasPassword = false,
    this.expireTime,
    this.isExpired = false,
    this.createTime,
  });

  factory SharingLink.fromMap(Map<String, dynamic> data) {
    final date = data['date_expired']?.toString();
    final expiration = date == '0'
        ? 0
        : date == null
            ? null
            : DateTime.tryParse(date)?.millisecondsSinceEpoch;
    return SharingLink(
      id: data['id']?.toString() ?? '',
      path: data['path']?.toString() ?? '',
      name: data['name']?.toString() ?? '',
      url: data['url']?.toString(),
      token: data['token']?.toString(),
      hasPassword: data['has_password'] == true,
      expireTime: expiration == null
          ? _parseInt(data['expire_time'])
          : expiration ~/ 1000,
      isExpired: data['is_expired'] == true || data['status'] == 'expired',
      createTime: _parseInt(data['create_time']),
    );
  }

  bool get isPermanent => expireTime == 0;

  DateTime? get expireDate => expireTime != null && expireTime! > 0
      ? DateTime.fromMillisecondsSinceEpoch(expireTime! * 1000)
      : null;
}
