import '../../api/synology_api.dart';
import '../models/system_info.dart';

/// 系统信息仓库 - 封装系统相关 API 调用
class SystemRepository {
  final SynologyApi _api;

  SystemRepository(this._api);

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
    return SystemUtilization.fromMap(data, ramSizeMB: ramSizeMB);
  }

  /// 获取存储空间使用情况（卷容量）
  /// 返回所有卷的列表
  Future<List<StorageVolume>> getStorageUsage({
    required String server,
    required String sid,
  }) async {
    final dataList = await _api.getStorageUsage(server: server, sid: sid);
    return dataList.map((m) => StorageVolume.fromMap(m)).toList();
  }

  /// FileStation 卷状态兜底（非管理员账号可用）
  ///
  /// Storage API 无权限时，改从共享文件夹列表读取所在卷的容量。
  /// 同一卷可能挂载多个共享文件夹，按 (total, free) 指纹去重。
  Future<List<StorageVolume>> getVolumeStatusViaFileStation({
    required String server,
    required String sid,
  }) async {
    final shares = await _api.listSharesWithVolumeStatus(server: server, sid: sid);
    final seen = <String>{};
    final volumes = <StorageVolume>[];
    for (final share in shares) {
      final vs = ((share['additional'] as Map?)?['volume_status'] as Map?) ?? {};
      final total = (vs['totalspace'] as num?)?.toInt() ?? 0;
      final free = (vs['freespace'] as num?)?.toInt() ?? 0;
      if (total <= 0) continue;
      if (!seen.add('$total-$free')) continue;
      volumes.add(StorageVolume(
        name: '卷 ${volumes.length + 1}',
        totalSize: total,
        // 卷状态只提供剩余空间，已用 = 总量 - 剩余
        usedSize: total - free,
      ));
    }
    return volumes;
  }
}
