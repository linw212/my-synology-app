import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import '../../../core/system/bloc/system_bloc.dart';
import '../../../core/system/models/system_info.dart';

class PerformancePage extends StatelessWidget {
  final String initialTab;

  const PerformancePage({super.key, this.initialTab = 'cpu'});

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<SystemBloc, SystemState>(
      builder: (context, state) {
        if (state is SystemLoading) {
          return const Center(child: CircularProgressIndicator());
        }

        if (state is SystemLoaded) {
          return _buildContent(context, state);
        }

        return const Center(child: Text('无数据'));
      },
    );
  }

  Widget _buildContent(BuildContext context, SystemLoaded state) {
    return RefreshIndicator(
      onRefresh: () async {
        context.read<SystemBloc>().add(SystemRefresh());
        await Future.delayed(const Duration(seconds: 1));
      },
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          // CPU 使用率
          _buildCpuCard(context, state),
          const SizedBox(height: 16),

          // 内存使用率
          _buildMemoryCard(context, state),
          const SizedBox(height: 16),

          // 网络速度
          _buildNetworkCard(context, state),
          const SizedBox(height: 16),

          // 温度
          if (state.info?.temperature != null && state.info!.temperature > 0) ...[
            _buildTemperatureCard(context, state),
            const SizedBox(height: 16),
          ],

          // 存储空间
          if (state.storage != null && state.storage!.isNotEmpty) ...[
            _buildStorageSection(context, state),
            const SizedBox(height: 16),
          ],

          // 硬盘信息
          if (state.utilization?.disks != null && state.utilization!.disks.isNotEmpty) ...[
            _buildDisksSection(context, state),
            const SizedBox(height: 16),
          ],

          // 网络接口
          if (state.networkInterfaces != null && state.networkInterfaces!.isNotEmpty) ...[
            _buildNetworkInterfacesSection(context, state),
            const SizedBox(height: 16),
          ],

          // 无权限提示
          if (state.noPermission) ...[
            _buildNoPermissionCard(context),
          ],
        ],
      ),
    );
  }

  Widget _buildCpuCard(BuildContext context, SystemLoaded state) {
    final cpu = state.utilization?.cpu;
    final cpuPercent = cpu?.total ?? 0;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.memory, color: Theme.of(context).colorScheme.primary),
                const SizedBox(width: 8),
                Text(
                  'CPU 使用率',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
              ],
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                Text(
                  '${cpuPercent.toStringAsFixed(1)}%',
                  style: Theme.of(context).textTheme.headlineLarge?.copyWith(
                    color: _getUsageColor(cpuPercent),
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: LinearProgressIndicator(
                    value: cpuPercent / 100,
                    minHeight: 10,
                    borderRadius: BorderRadius.circular(5),
                    color: _getUsageColor(cpuPercent),
                  ),
                ),
              ],
            ),
            if (cpu != null) ...[
              const SizedBox(height: 12),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  _buildCpuDetail('用户', cpu.user),
                  _buildCpuDetail('系统', cpu.system),
                  _buildCpuDetail('空闲', 100 - cpu.total),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildCpuDetail(String label, double value) {
    return Column(
      children: [
        Text(
          label,
          style: const TextStyle(fontSize: 12, color: Colors.grey),
        ),
        Text(
          '${value.toStringAsFixed(1)}%',
          style: const TextStyle(fontWeight: FontWeight.bold),
        ),
      ],
    );
  }

  Widget _buildMemoryCard(BuildContext context, SystemLoaded state) {
    final memory = state.utilization?.memory;
    final memoryPercent = memory?.usagePercent ?? 0;
    final totalGB = (memory?.totalReal ?? 0) / 1024;
    final usedGB = (memory?.usedReal ?? 0) / 1024;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(Icons.storage, color: Colors.green),
                const SizedBox(width: 8),
                Text(
                  '内存使用率',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
              ],
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                Text(
                  '${memoryPercent.toStringAsFixed(1)}%',
                  style: Theme.of(context).textTheme.headlineLarge?.copyWith(
                    color: _getUsageColor(memoryPercent),
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: LinearProgressIndicator(
                    value: memoryPercent / 100,
                    minHeight: 10,
                    borderRadius: BorderRadius.circular(5),
                    color: _getUsageColor(memoryPercent),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Text(
              '${usedGB.toStringAsFixed(1)} GB / ${totalGB.toStringAsFixed(1)} GB',
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                color: Colors.grey,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildNetworkCard(BuildContext context, SystemLoaded state) {
    final network = state.utilization?.network;
    final rxBytes = network?.rx ?? 0;
    final txBytes = network?.tx ?? 0;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(Icons.wifi, color: Colors.blue),
                const SizedBox(width: 8),
                Text(
                  '网络速度',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
              ],
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(
                  child: _buildSpeedItem(
                    context,
                    '下载',
                    _formatSpeed(rxBytes),
                    Icons.arrow_downward,
                    Colors.blue,
                  ),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: _buildSpeedItem(
                    context,
                    '上传',
                    _formatSpeed(txBytes),
                    Icons.arrow_upward,
                    Colors.green,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSpeedItem(
    BuildContext context,
    String label,
    String speed,
    IconData icon,
    Color color,
  ) {
    return Column(
      children: [
        Icon(icon, color: color, size: 24),
        const SizedBox(height: 4),
        Text(
          speed,
          style: Theme.of(context).textTheme.titleLarge?.copyWith(
            fontWeight: FontWeight.bold,
          ),
        ),
        Text(
          label,
          style: Theme.of(context).textTheme.bodySmall,
        ),
      ],
    );
  }

  Widget _buildTemperatureCard(BuildContext context, SystemLoaded state) {
    final temp = state.info?.temperature.toDouble() ?? 0;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.thermostat, color: _getTempColor(temp)),
                const SizedBox(width: 8),
                Text(
                  '温度',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
              ],
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                Text(
                  '${temp.toStringAsFixed(0)}°C',
                  style: Theme.of(context).textTheme.headlineLarge?.copyWith(
                    color: _getTempColor(temp),
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const Spacer(),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                  decoration: BoxDecoration(
                    color: _getTempColor(temp).withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: Text(
                    temp < 50 ? '正常' : temp < 70 ? '警告' : '危险',
                    style: TextStyle(
                      color: _getTempColor(temp),
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildStorageSection(BuildContext context, SystemLoaded state) {
    final volumes = state.storage!;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(Icons.folder, color: Colors.orange),
                const SizedBox(width: 8),
                Text(
                  '存储空间',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
              ],
            ),
            const SizedBox(height: 16),
            ...volumes.map((vol) => _buildVolumeItem(context, vol)),
          ],
        ),
      ),
    );
  }

  Widget _buildVolumeItem(BuildContext context, StorageVolume volume) {
    final totalGB = volume.totalSize / (1024 * 1024 * 1024);
    final usedGB = volume.usedSize / (1024 * 1024 * 1024);
    final percent = volume.usedPercent;

    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(volume.id),
              Text(
                '${percent.toStringAsFixed(1)}%',
                style: TextStyle(
                  color: _getUsageColor(percent),
                  fontWeight: FontWeight.bold,
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          LinearProgressIndicator(
            value: percent / 100,
            minHeight: 8,
            borderRadius: BorderRadius.circular(4),
            color: _getUsageColor(percent),
          ),
          const SizedBox(height: 4),
          Text(
            '${usedGB.toStringAsFixed(1)} GB / ${totalGB.toStringAsFixed(1)} GB',
            style: Theme.of(context).textTheme.bodySmall,
          ),
        ],
      ),
    );
  }

  Widget _buildDisksSection(BuildContext context, SystemLoaded state) {
    final disks = state.utilization?.disks ?? [];

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.storage, color: Theme.of(context).colorScheme.primary),
                const SizedBox(width: 8),
                Text(
                  '硬盘信息',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
              ],
            ),
            const SizedBox(height: 16),
            ...disks.map((disk) => _buildDiskItem(context, disk)),
          ],
        ),
      ),
    );
  }

  Widget _buildDiskItem(BuildContext context, dynamic disk) {
    final displayName = disk.displayName.isNotEmpty ? disk.displayName : disk.device;
    final utilization = disk.utilization;
    final isHighUtilization = utilization > 80;

    return Container(
      padding: const EdgeInsets.all(12),
      margin: const EdgeInsets.only(bottom: 8),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surfaceContainerHighest.withAlpha(128),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        children: [
          Icon(
            Icons.storage,
            color: isHighUtilization ? Colors.orange : Theme.of(context).colorScheme.primary,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  displayName,
                  style: const TextStyle(fontWeight: FontWeight.w500),
                ),
                const SizedBox(height: 4),
                Row(
                  children: [
                    Text(
                      '使用率: $utilization%',
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                    const SizedBox(width: 12),
                    Text(
                      '读: ${disk.readAccess}',
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                    const SizedBox(width: 12),
                    Text(
                      '写: ${disk.writeAccess}',
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ],
                ),
              ],
            ),
          ),
          SizedBox(
            width: 50,
            child: LinearProgressIndicator(
              value: utilization / 100,
              minHeight: 6,
              borderRadius: BorderRadius.circular(3),
              color: _getUsageColor(utilization.toDouble()),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildNetworkInterfacesSection(BuildContext context, SystemLoaded state) {
    final interfaces = state.networkInterfaces ?? [];

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.wifi, color: Theme.of(context).colorScheme.primary),
                const SizedBox(width: 8),
                Text(
                  '网络接口',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
              ],
            ),
            const SizedBox(height: 16),
            ...interfaces.map((iface) => _buildNetworkInterfaceItem(context, iface)),
          ],
        ),
      ),
    );
  }

  Widget _buildNetworkInterfaceItem(BuildContext context, Map<String, dynamic> iface) {
    final name = iface['name']?.toString() ?? '';
    final ip = iface['ip']?['ipv4']?['address']?.toString() ?? iface['ip']?.toString() ?? '';
    final mac = iface['mac']?.toString() ?? '';
    final speed = iface['speed'] ?? 0;
    final isUp = iface['is_up'] == true || iface['up'] == true;

    return Container(
      padding: const EdgeInsets.all(12),
      margin: const EdgeInsets.only(bottom: 8),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surfaceContainerHighest.withAlpha(128),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        children: [
          Icon(
            isUp ? Icons.wifi : Icons.wifi_off,
            color: isUp ? Colors.green : Colors.grey,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Text(
                      name,
                      style: const TextStyle(fontWeight: FontWeight.w500),
                    ),
                    const SizedBox(width: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                      decoration: BoxDecoration(
                        color: isUp ? Colors.green.withAlpha(32) : Colors.grey.withAlpha(32),
                        borderRadius: BorderRadius.circular(4),
                      ),
                      child: Text(
                        isUp ? '在线' : '离线',
                        style: TextStyle(
                          fontSize: 10,
                          color: isUp ? Colors.green : Colors.grey,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                if (ip.isNotEmpty)
                  Text(
                    'IP: $ip',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                if (mac.isNotEmpty)
                  Text(
                    'MAC: $mac',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                if (speed > 0)
                  Text(
                    '速率: $speed Mbps',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildNoPermissionCard(BuildContext context) {
    return Card(
      color: Theme.of(context).colorScheme.errorContainer,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
          children: [
            Icon(
              Icons.lock_outline,
              color: Theme.of(context).colorScheme.error,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                '当前账号无权访问性能数据，请使用管理员账号登录',
                style: TextStyle(
                  color: Theme.of(context).colorScheme.error,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Color _getUsageColor(double percent) {
    if (percent < 60) return Colors.green;
    if (percent < 80) return Colors.orange;
    return Colors.red;
  }

  Color _getTempColor(double temp) {
    if (temp < 50) return Colors.green;
    if (temp < 70) return Colors.orange;
    return Colors.red;
  }

  String _formatSpeed(int bytes) {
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
