import '../../api/nas_connection.dart';
import '../../api/synology_api.dart';
import '../models/system_info.dart';

/// 系统信息仓库 - 封装系统相关 API 调用
class SystemRepository {
  final SynologyApi _api;

  SystemRepository(this._api);
  List<HardDiskInfo> disks = const [];
  Future<List<Map<String, dynamic>>> networkInterfaces(
          String server, String sid) =>
      _api.networkInterfaces(server: server, sid: sid);

  /// 获取系统信息（型号、DSM 版本、温度、运行时间等）
  Future<SystemInfo> getSystemInfo({
    required String server,
    required String sid,
  }) async {
    final data = await _api.getSystemInfo(server: server, sid: sid);
    return SystemInfo.fromMap(data);
  }

  /// 获取实时性能数据（CPU、内存、网络、磁盘）
  /// ramSizeMB: 从 SystemInfo 传入，用于计算内存百分比
  Future<SystemUtilization> getSystemUtilization({
    required String server,
    required String sid,
    int ramSizeMB = 0,
  }) async {
    final data = await _api.getSystemUtilization(server: server, sid: sid);
    if (data.isEmpty) throw const NasNotice('NAS 暂未返回监控数据');
    if (data['cpu'] is! Map || (data['cpu'] as Map).isEmpty) {
      throw const FormatException('缺少性能指标');
    }
    return SystemUtilization.fromMap(data, ramSizeMB: ramSizeMB);
  }

  /// 获取存储空间使用情况（卷容量）
  /// 返回所有卷的列表
  Future<List<StorageVolume>> getStorageUsage({
    required String server,
    required String sid,
  }) async {
    final data = await _api.getStorageInfo(server: server, sid: sid);
    if (data['volumes'] is! List && data['disks'] is! List) {
      throw const FormatException('缺少存储字段');
    }
    final dataList = (data['volumes'] as List? ?? const [])
        .whereType<Map<String, dynamic>>();
    disks = (data['disks'] as List? ?? const [])
        .whereType<Map<String, dynamic>>()
        .map(HardDiskInfo.fromMap)
        .toList();
    return dataList.map((m) => StorageVolume.fromMap(m)).toList();
  }

  /// FileStation 卷状态兜底（非管理员账号可用）
  ///
  /// Storage API 无权限时，改从共享文件夹列表读取所在卷的容量。
  /// 仅统计能通过 real_path 识别的卷；容量相等不代表同一卷。
  Future<List<StorageVolume>> getVolumeStatusViaFileStation({
    required String server,
    required String sid,
  }) async {
    final shares =
        await _api.listSharesWithVolumeStatus(server: server, sid: sid);
    final seen = <String>{};
    final volumes = <StorageVolume>[];
    for (final share in shares) {
      final extra = share['additional'];
      if (extra is! Map || extra['volume_status'] is! Map) continue;
      final realPath = extra['real_path'];
      if (realPath is! String) continue;
      final volume =
          RegExp(r'^/(volume[0-9]+)(?:/|$)').firstMatch(realPath)?.group(1);
      if (volume == null) continue; // 未知/外置挂载不猜测卷身份。
      final vs = extra['volume_status'] as Map;
      final total = int.tryParse(vs['totalspace'].toString());
      final free = int.tryParse(vs['freespace'].toString());
      if (total == null ||
          free == null ||
          total <= 0 ||
          free < 0 ||
          free > total) {
        continue;
      }
      if (!seen.add(volume)) continue;
      volumes.add(StorageVolume(
        id: volume,
        name: '/$volume',
        totalSize: total,
        // 卷状态只提供剩余空间，已用 = 总量 - 剩余
        usedSize: total - free,
      ));
    }
    return volumes;
  }
}
