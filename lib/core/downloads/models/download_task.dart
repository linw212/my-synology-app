/// 下载任务模型
class DownloadTask {
  final String id;
  final String title;
  final int size;
  final int downloaded;
  final String status;
  final double progress;
  final int speed;
  final int uploadSpeed;
  final String? url;
  final DateTime? createTime;
  final String? destination;
  final String? username;

  const DownloadTask({
    required this.id,
    required this.title,
    required this.size,
    required this.downloaded,
    required this.status,
    required this.progress,
    required this.speed,
    this.uploadSpeed = 0,
    this.url,
    this.createTime,
    this.destination,
    this.username,
  });

  /// 状态显示文本
  String get statusText {
    switch (status) {
      case 'waiting':
        return '等待中';
      case 'downloading':
        return '下载中';
      case 'paused':
        return '已暂停';
      case 'finished':
        return '已完成';
      case 'error':
        return '下载失败';
      case 'seeding':
        return '做种中';
      default:
        return status;
    }
  }

  /// 是否正在下载
  bool get isDownloading => status == 'downloading';

  /// 是否已完成
  bool get isFinished => status == 'finished';

  /// 是否失败
  bool get isError => status == 'error';

  /// 是否可以暂停
  bool get canPause => status == 'downloading' || status == 'waiting';

  /// 是否可以继续
  bool get canResume => status == 'paused';

  /// 是否可以删除
  bool get canDelete => true;

  /// 是否可以重试
  bool get canRetry => status == 'error';

  /// 从 JSON 创建
  factory DownloadTask.fromJson(Map<String, dynamic> json) {
    int number(dynamic n) => n is num ? n.toInt() : int.tryParse('$n') ?? 0;
    final detail = json['additional']?['detail'];
    final transfer = json['additional']?['transfer'];
    final size = number(json['size']);
    final downloaded =
        number(transfer?['size_downloaded'] ?? detail?['downloaded']);
    final time = number(detail?['create_time']);
    final status = json['status']?.toString() ?? 'unknown';
    return DownloadTask(
      id: json['id'].toString(),
      title: json['title'] ?? '',
      size: size,
      downloaded: downloaded,
      status: status,
      progress: status == 'finished' || status == 'seeding'
          ? 1
          : size > 0
              ? (downloaded / size).clamp(0, 1)
              : 0,
      speed: number(transfer?['speed_download'] ?? detail?['speed_download']),
      uploadSpeed: number(transfer?['speed_upload']),
      url: detail?['uri'],
      createTime:
          time > 0 ? DateTime.fromMillisecondsSinceEpoch(time * 1000) : null,
      destination: detail?['destination'],
      username: json['username'],
    );
  }

  /// 格式化文件大小
  static String formatSize(int bytes) {
    if (bytes < 1024) return '$bytes B';
    if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(1)} KB';
    if (bytes < 1024 * 1024 * 1024) {
      return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
    }
    return '${(bytes / (1024 * 1024 * 1024)).toStringAsFixed(1)} GB';
  }

  /// 格式化速度
  static String formatSpeed(int bytes) {
    if (bytes < 1024) return '$bytes B/s';
    if (bytes < 1024 * 1024) {
      return '${(bytes / 1024).toStringAsFixed(1)} KB/s';
    }
    if (bytes < 1024 * 1024 * 1024) {
      return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB/s';
    }
    return '${(bytes / (1024 * 1024 * 1024)).toStringAsFixed(1)} GB/s';
  }
}

/// 下载统计信息
class DownloadStat {
  final int speedDownload;
  final int speedUpload;
  final int activeDownload;
  final int activeUpload;

  const DownloadStat({
    required this.speedDownload,
    required this.speedUpload,
    required this.activeDownload,
    required this.activeUpload,
  });

  factory DownloadStat.fromJson(Map<String, dynamic> json) {
    return DownloadStat(
      speedDownload: json['speed_download'] ?? 0,
      speedUpload: json['speed_upload'] ?? 0,
      activeDownload: json['active_download'] ?? 0,
      activeUpload: json['active_upload'] ?? 0,
    );
  }
}
