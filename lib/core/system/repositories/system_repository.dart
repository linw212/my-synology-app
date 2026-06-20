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
}
