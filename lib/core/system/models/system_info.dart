num _number(Object? raw) {
  final value = num.tryParse(raw.toString());
  return value != null && value.isFinite ? value : 0;
}

/// 系统信息模型
/// 响应格式: SYNO.Core.System, method=info, version=3
class SystemInfo {
  static int readTemperature(Iterable<dynamic> fields) {
    for (final value in fields) {
      final text = value
          .toString()
          .trim()
          .replaceFirst(RegExp(r'\s*°?C$', caseSensitive: false), '');
      final n = num.tryParse(text);
      if (n != null && n.isFinite && n >= 1 && n <= 125) return n.round();
    }
    return 0;
  }

  final String model; // NAS 型号，如 "DS920+"
  final String firmwareVer; // DSM 版本，如 "7.2-64570"
  final String versionString; // DSM 版本字符串，如 "DSM 7.2-64570"
  final int ramSize; // 内存大小 (MB)
  final int temperature; // 温度 (°C)
  final bool temperatureWarn; // 温度是否过高
  final int upTime; // 运行时间 (秒)

  SystemInfo({
    this.model = '',
    this.firmwareVer = '',
    this.versionString = '',
    this.ramSize = 0,
    this.temperature = 0,
    this.temperatureWarn = false,
    this.upTime = 0,
  });

  factory SystemInfo.fromMap(Map<String, dynamic> data) {
    return SystemInfo(
      model: data['model'] ?? '',
      firmwareVer: (data['version'] ?? data['firmware_ver'] ?? '').toString(),
      versionString:
          (data['version_string'] ?? data['versionString'] ?? '').toString(),
      ramSize: _number(data['ram_size']).toInt(),
      temperature: readTemperature([
        data['temperature'],
        data['sys_temp'],
        data['system_temperature'],
        data['temp']
      ]),
      temperatureWarn:
          const {true, 1, 'true', '1'}.contains(data['temperature_warn']),
      upTime: _number(data['up_time']).toInt(),
    );
  }

  String get ramSizeText {
    if (ramSize >= 1024) return '${(ramSize / 1024).toStringAsFixed(0)} GB';
    return '$ramSize MB';
  }

  String get dsmVersionText {
    return versionString.isNotEmpty
        ? versionString
        : firmwareVer.isEmpty
            ? ''
            : 'DSM $firmwareVer';
  }

  String get upTimeText {
    if (upTime <= 0) return '';
    final days = upTime ~/ 86400;
    final hours = (upTime % 86400) ~/ 3600;
    if (days > 0) return '$days 天 $hours 小时';
    final minutes = (upTime % 3600) ~/ 60;
    return '$hours 小时 $minutes 分钟';
  }
}

/// 实时性能数据模型
/// 响应格式: SYNO.Core.System.Utilization, method=get, version=1
class SystemUtilization {
  final CpuUsage cpu;
  final MemoryUsage memory;
  final NetworkUsage network;
  final List<NetworkUsage> adapters;
  final List<DiskInfo> disks;
  final int ramSizeMB; // 从 SystemInfo 传入，用于计算内存百分比

  SystemUtilization({
    required this.cpu,
    required this.memory,
    required this.network,
    this.adapters = const [],
    required this.disks,
    this.ramSizeMB = 0,
  });

  factory SystemUtilization.fromMap(Map<String, dynamic> data,
      {int ramSizeMB = 0}) {
    // CPU: user_load, system_load, other_load (都是百分比)
    final cpuData = data['cpu'] as Map<String, dynamic>? ?? {};
    final userLoad =
        _number(cpuData['user_load'] ?? cpuData['user']).toDouble();
    final systemLoad =
        _number(cpuData['system_load'] ?? cpuData['system']).toDouble();
    final otherLoad =
        _number(cpuData['other_load'] ?? cpuData['iowait']).toDouble();
    final explicitTotal = num.tryParse(cpuData['total'].toString());
    final coreRows = cpuData['core_load'] ?? cpuData['cores'];
    final coreLoads = <int, double>{};
    if (coreRows is List) {
      for (final (i, sample) in coreRows.indexed) {
        final raw =
            sample is Map ? (sample['total'] ?? sample['load']) : sample;
        final value = double.tryParse(raw.toString());
        if (value != null && value.isFinite && value >= 0 && value <= 100) {
          coreLoads[i] = value;
        }
      }
    }
    final cpu = CpuUsage(
      total: ((explicitTotal != null && explicitTotal.isFinite
              ? explicitTotal
              : userLoad + systemLoad + otherLoad))
          .clamp(0, 100)
          .toDouble(),
      user: userLoad,
      system: systemLoad,
      iowait: otherLoad,
      coreLoads: coreLoads,
    );
    final memData = data['memory'] as Map<String, dynamic>? ?? {};
    int? kb(Object? data) {
      final v = num.tryParse(data.toString());
      return v != null && v.isFinite && v >= 0 ? v.toInt() : null;
    }

    final totalKB = kb(memData['total_real']) ?? 0;
    final totalMB = totalKB > 0 ? (totalKB / 1024).round() : ramSizeMB;
    final availKB = kb(memData['avail_real']);
    final percent = num.tryParse(memData['real_usage'].toString());
    final usedMB = percent != null && percent.isFinite
        ? (totalMB * percent.clamp(0, 100) / 100).round()
        : availKB == null
            ? 0
            : (totalMB - (availKB / 1024).round()).clamp(0, totalMB);
    final memory = MemoryUsage(
      totalReal: totalMB,
      usedReal: usedMB,
      availableKB: availKB,
      cachedKB: kb(memData['cached']),
      bufferKB: kb(memData['buffer']),
      totalSwapKB: kb(memData['total_swap']) ?? 0,
      availableSwapKB: kb(memData['avail_swap']),
    );

    // 网络
    final networkList = data['network'] as List<dynamic>? ?? [];
    final adapters = networkList
        .whereType<Map<String, dynamic>>()
        .map(NetworkUsage.fromMap)
        .toList();
    final network = adapters.where((a) => a.device == 'total').firstOrNull ??
        NetworkUsage(
            rx: adapters.fold(0, (sum, a) => sum + a.rx),
            tx: adapters.fold(0, (sum, a) => sum + a.tx),
            device: adapters.map((a) => a.device).join(', '));

    // 磁盘: disk.disk 数组
    final disk = data['disk'];
    final raw = disk is Map ? disk['disk'] : disk;
    final diskList = raw is List
        ? raw.whereType<Map<String, dynamic>>()
        : const <Map<String, dynamic>>[];
    final disks = diskList.map((d) => DiskInfo.fromMap(d)).toList();

    return SystemUtilization(
      cpu: cpu,
      memory: memory,
      network: network,
      adapters: adapters
          .where((a) => a.device.isNotEmpty && a.device != 'total')
          .toList(),
      disks: disks,
      ramSizeMB: ramSizeMB,
    );
  }
}

/// CPU 使用率
class CpuUsage {
  final double total; // 总使用率 %
  final double user; // 用户态 %
  final double system; // 内核态 %
  final double iowait; // IO 等待 %

  final Map<int, double> coreLoads;
  CpuUsage({
    this.coreLoads = const {},
    this.total = 0,
    this.user = 0,
    this.system = 0,
    this.iowait = 0,
  });
}

/// 内存使用情况
class MemoryUsage {
  final int totalReal; // 总物理内存 (MB)
  final int usedReal; // 已用物理内存 (MB)

  final int? availableKB, cachedKB, bufferKB;
  final int totalSwapKB;
  final int? availableSwapKB;
  int get usedSwapKB =>
      (totalSwapKB - (availableSwapKB ?? totalSwapKB)).clamp(0, totalSwapKB);
  MemoryUsage({
    this.availableKB,
    this.cachedKB,
    this.bufferKB,
    this.totalSwapKB = 0,
    this.availableSwapKB,
    this.totalReal = 0,
    this.usedReal = 0,
  });

  /// 使用率百分比
  double get usagePercent {
    if (totalReal == 0) return 0;
    return (usedReal / totalReal) * 100;
  }

  /// 格式化：已用
  String get usedText {
    if (usedReal >= 1024) return '${(usedReal / 1024).toStringAsFixed(1)} GB';
    return '$usedReal MB';
  }

  /// 格式化：总量
  String get totalText {
    if (totalReal >= 1024) return '${(totalReal / 1024).toStringAsFixed(0)} GB';
    return '$totalReal MB';
  }
}

/// 网络使用情况
class NetworkUsage {
  final int rx; // 下载速度 (bytes/s)
  final int tx; // 上传速度 (bytes/s)
  final String device;

  NetworkUsage({this.rx = 0, this.tx = 0, this.device = 'eth0'});

  factory NetworkUsage.fromMap(Map<String, dynamic> data) {
    return NetworkUsage(
      rx: _number(data['rx']).toInt(),
      tx: _number(data['tx']).toInt(),
      device: (data['device'] ?? data['interface'] ?? '').toString(),
    );
  }

  /// 格式化下载速度
  String get rxText => _formatSpeed(rx);

  /// 格式化上传速度
  String get txText => _formatSpeed(tx);

  static String _formatSpeed(int bytesPerSec) {
    if (bytesPerSec >= 1024 * 1024) {
      return '${(bytesPerSec / (1024 * 1024)).toStringAsFixed(1)} MB/s';
    } else if (bytesPerSec >= 1024) {
      return '${(bytesPerSec / 1024).toStringAsFixed(1)} KB/s';
    }
    return '$bytesPerSec B/s';
  }
}

/// 磁盘信息
/// 注意: Utilization API 的 disk 字段不包含温度和容量
/// 温度和容量需要从 SYNO.Storage.CGI.Storage 获取
class DiskInfo {
  final String device;
  final String displayName;
  final String type; // internal, external
  final int utilization; // 使用率 %
  final int readAccess; // 读取次数
  final int writeAccess; // 写入次数

  DiskInfo({
    this.device = '',
    this.displayName = '',
    this.type = 'internal',
    this.utilization = 0,
    this.readAccess = 0,
    this.writeAccess = 0,
  });

  factory DiskInfo.fromMap(Map<String, dynamic> data) {
    return DiskInfo(
      device: data['device'] ?? '',
      displayName: data['display_name'] ?? '',
      type: data['type'] ?? 'internal',
      utilization: _number(data['utilization']).toInt(),
      readAccess: _number(data['read_access']).toInt(),
      writeAccess: _number(data['write_access']).toInt(),
    );
  }
}

/// 存储空间模型
/// API: SYNO.Storage.Cgi.Storage, method=load_info, version=1
class StorageVolume {
  final String id; // 卷 ID
  final String name; // 卷名（如 volume1）
  final int totalSize; // 总容量（字节）
  final int usedSize; // 已用容量（字节）
  final String deviceType; // RAID 类型（如 RAID1）
  final String fsType; // 文件系统类型（btrfs/ext4）

  StorageVolume({
    this.id = '',
    this.name = '',
    this.totalSize = 0,
    this.usedSize = 0,
    this.deviceType = '',
    this.fsType = '',
  });

  factory StorageVolume.fromMap(Map<String, dynamic> data) {
    // 兼容多种来源：
    // 1) SYNO.Storage.CGI.Storage.load_info (本机真实数据，优先匹配)
    //    → size.total / size.used (字符串数字), vol_path, raidType, device_type, fs_type
    // 2) SYNO.CMS.Storage.Volume.list
    //    → size_total / size_used / raid_type / pool_path
    // 3) 其他老格式
    //    → total_size / used_size / name / id

    // 解析 size：可能是嵌套对象 {total: "xxx", used: "xxx"} 或顶层字段
    int parseSize(dynamic v) {
      if (v == null) return 0;
      if (v is int) return v;
      if (v is num) return v.toInt();
      if (v is String) return int.tryParse(v) ?? 0;
      return 0;
    }

    final sizeObj = data['size'];
    int total = 0;
    int used = 0;
    if (sizeObj is Map) {
      total = parseSize(sizeObj['total']);
      used = parseSize(sizeObj['used']);
    }
    if (total == 0) total = parseSize(data['size_total']);
    if (total == 0) total = parseSize(data['total_size']);
    if (used == 0) used = parseSize(data['size_used']);
    if (used == 0) used = parseSize(data['used_size']);

    // 名称：优先 vol_path（更友好），其次 id
    final volPath = data['vol_path']?.toString();
    final name = data['name']?.toString();
    final id = data['id']?.toString() ?? data['pool_path']?.toString() ?? '';

    return StorageVolume(
      id: id,
      name: volPath ?? name ?? id,
      totalSize: total,
      usedSize: used,
      deviceType: data['raidType']?.toString() ??
          data['raid_type']?.toString() ??
          data['device_type']?.toString() ??
          '',
      fsType: data['fs_type']?.toString() ?? '',
    );
  }

  /// 使用率百分比
  double get usedPercent => totalSize > 0 ? (usedSize / totalSize) * 100 : 0;

  /// 总容量文本（自动选择单位）
  String get totalSizeText => _formatSize(totalSize);

  /// 已用容量文本
  String get usedSizeText => _formatSize(usedSize);

  /// 可用容量文本
  String get freeSizeText => _formatSize(totalSize - usedSize);

  /// 格式化字节数（B / KB / MB / GB / TB / PB）
  /// 注：群晖 DSM 用十进制（SI）单位，1 TB = 10^12 bytes = 1,000 GB
  /// 如果用二进制（1 TiB = 2^40 = 1,024^4），4TB 硬盘会显示成 3.64TB，和 DSM 对不上
  static String _formatSize(int bytes) {
    if (bytes <= 0) return '0 B';
    const units = ['B', 'KB', 'MB', 'GB', 'TB', 'PB'];
    var size = bytes.toDouble();
    var unitIndex = 0;
    while (size >= 1000 && unitIndex < units.length - 1) {
      size /= 1000;
      unitIndex++;
    }
    return '${size.toStringAsFixed(size >= 100 ? 0 : size >= 10 ? 1 : 2)} ${units[unitIndex]}';
  }
}

/// 硬盘详细信息
class HardDiskInfo {
  final String id;
  final String model;
  final int temperature;
  final int sizeTotal;
  final int sizeUsed;
  final String status;
  final String diskType;
  final String firmware;
  final int badSector;
  final bool isHealthy;

  HardDiskInfo({
    required this.id,
    required this.model,
    this.temperature = 0,
    this.sizeTotal = 0,
    this.sizeUsed = 0,
    this.status = '',
    this.diskType = '',
    this.firmware = '',
    this.badSector = 0,
    this.isHealthy = true,
  });

  factory HardDiskInfo.fromMap(Map<String, dynamic> data) {
    final temp =
        SystemInfo.readTemperature([data['temp'], data['temperature']]);
    final sizeTotal = _parseSize(
        data['size_total'] ?? data['sizeTotal'] ?? data['size'] ?? 0);
    final sizeUsed = _parseSize(data['size_used'] ?? data['sizeUsed'] ?? 0);
    final status = data['status']?.toString() ?? '';
    final isHealthy = !const {
          'warning',
          'critical',
          'crashed',
          'failing',
          'failed',
          'degraded',
          'error',
          'abnormal'
        }.contains(status.toLowerCase()) &&
        _number(data['bad_sector']) == 0;

    return HardDiskInfo(
      id: data['id']?.toString() ?? data['disk']?.toString() ?? '',
      model:
          data['model']?.toString() ?? data['display_name']?.toString() ?? '',
      temperature: temp,
      sizeTotal: sizeTotal,
      sizeUsed: sizeUsed,
      status: status,
      diskType: data['diskType']?.toString() ?? data['type']?.toString() ?? '',
      firmware: data['firmware']?.toString() ?? '',
      badSector: _number(data['bad_sector']).toInt(),
      isHealthy: isHealthy,
    );
  }

  static int _parseSize(dynamic v) {
    if (v is int) return v;
    if (v is num) return v.toInt();
    if (v is String) return int.tryParse(v) ?? 0;
    return 0;
  }

  double get usedPercent => sizeTotal > 0 ? (sizeUsed / sizeTotal) * 100 : 0;

  String get capacityText => StorageVolume._formatSize(sizeTotal);

  String get temperatureText => '$temperature°C';

  String get sizeText {
    if (sizeTotal <= 0) return '';
    return '${StorageVolume._formatSize(sizeUsed)} / ${StorageVolume._formatSize(sizeTotal)}';
  }
}

/// 网络接口信息
class NetworkInterface {
  final String name;
  final String ip;
  final String mac;
  final int speed;
  final bool isUp;
  final String type;

  NetworkInterface({
    required this.name,
    this.ip = '',
    this.mac = '',
    this.speed = 0,
    this.isUp = false,
    this.type = '',
  });

  factory NetworkInterface.fromMap(Map<String, dynamic> data) {
    return NetworkInterface(
      name: data['name']?.toString() ?? '',
      ip: data['ip']?['ipv4']?['address']?.toString() ??
          data['ip']?.toString() ??
          '',
      mac: data['mac']?.toString() ?? '',
      speed: data['speed'] ?? 0,
      isUp: data['is_up'] == true || data['up'] == true,
      type: data['type']?.toString() ?? '',
    );
  }

  String get speedText => '$speed Mbps';
}
