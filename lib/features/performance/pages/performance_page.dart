import '../../../shared/widgets/nas_problem.dart';
import '../../../shared/widgets/glass.dart';
import 'package:flutter/cupertino.dart' show CupertinoIcons;
import '../../../app/l10n.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import '../../../core/system/bloc/system_bloc.dart';
import '../../../core/system/models/system_info.dart';

import 'metrics_chart.dart';
import '../../../core/settings/preferences.dart';

Future<void> refreshSystem(BuildContext context) async {
  final bloc = context.read<SystemBloc>();
  final done = bloc.stream.firstWhere(
      (state) =>
          state is SystemSessionExpired ||
          state is SystemLoaded && state.pending.isEmpty,
      orElse: () => bloc.state);
  bloc.add(SystemRefresh());
  await done;
}

void openPerformance(BuildContext context, [String tab = 'cpu']) {
  final bloc = context.read<SystemBloc>();
  Navigator.push(
      context,
      MaterialPageRoute(
          builder: (context) => BlocProvider.value(
              value: bloc,
              child: GlassScaffold(
                  appBar: GlassBar(
                      actions: [
                        IconButton(
                            tooltip: context.tr('刷新'),
                            icon: const Icon(CupertinoIcons.arrow_clockwise),
                            onPressed: () => bloc.add(SystemRefresh()))
                      ],
                      title: Text(tab == 'storage'
                          ? context.tr('存储管理')
                          : tab == 'network'
                              ? context.tr('网络状态')
                              : context.tr('系统监控'))),
                  body: PerformancePage(initialTab: tab)))));
}

class PerformancePage extends StatelessWidget {
  final String initialTab;

  const PerformancePage({super.key, this.initialTab = 'cpu'});

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<SystemBloc, SystemState>(
      builder: (context, state) {
        if (state is SystemLoading ||
            state is SystemInitial ||
            state is SystemSessionExpired) {
          return const Center(child: CircularProgressIndicator());
        }

        if (state is SystemLoaded) {
          return _buildContent(context, state);
        }

        return Center(child: Text(context.tr('无数据')));
      },
    );
  }

  Widget _buildContent(BuildContext context, SystemLoaded state) {
    Widget unavailable(SystemPart part, String empty) =>
        state.pending.contains(part)
            ? const Padding(
                padding: EdgeInsets.all(24),
                child: Center(child: CircularProgressIndicator.adaptive()))
            : NasProblem(
                message: state.errors[part] ?? empty,
                retry: () => refreshSystem(context));
    return RefreshIndicator.adaptive(
      onRefresh: () => refreshSystem(context),
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: GlassLayout.page,
        children: <Widget>[
          if (state.pending.isNotEmpty) const LinearProgressIndicator(),
          if (initialTab == 'storage') ...[
            if (state.storage?.isNotEmpty == true)
              _buildStorageSection(context, state)
            else
              unavailable(SystemPart.storage, 'NAS 未返回存储卷'),
            if (state.utilization?.disks.isNotEmpty == true)
              _buildDisksSection(context, state),
          ] else if (initialTab == 'network') ...[
            const _TimeoutSetting(),
            if (state.utilization != null) _buildNetworkCard(context, state),
            if (state.networkInterfaces?.isNotEmpty == true)
              _buildNetworkInterfacesSection(context, state)
            else ...[
              if (state.utilization?.adapters.isNotEmpty == true)
                GlassPanel(
                    padding: GlassLayout.inset,
                    child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Text(
                              context.english
                                  ? 'Traffic by interface'
                                  : '各网卡实时流量',
                              style: Theme.of(context).textTheme.titleMedium),
                          for (final adapter
                              in state.utilization!.adapters) ...[
                            const SizedBox(height: 12),
                            Text(adapter.device,
                                style: const TextStyle(
                                    fontWeight: FontWeight.w600)),
                            Wrap(spacing: 16, runSpacing: 6, children: [
                              Text('↓ ${adapter.rxText}'),
                              Text('↑ ${adapter.txText}')
                            ]),
                          ]
                        ])),
              unavailable(SystemPart.network, 'NAS 未返回网络接口'),
            ],
          ] else ...[
            if (state.utilization == null) ...[
              unavailable(SystemPart.utilization, 'NAS 暂未返回监控数据'),
            ],
            if (state.utilization != null) ...[
              MetricsChart(context.read<SystemBloc>().history),
              // CPU 使用率
              _buildCpuCard(context, state),

              // 内存使用率
              _buildMemoryCard(context, state),

              // 网络速度
              _buildNetworkCard(context, state),
            ],
            // 温度
            if ((state.info?.temperature ?? 0) > 0 ||
                state.highestDiskTemperature > 0) ...[
              _buildTemperatureCard(context, state),
            ],

            // 存储空间
            if (state.storage != null && state.storage!.isNotEmpty) ...[
              _buildStorageSection(context, state),
            ],

            // 硬盘信息
            if (state.utilization?.disks != null &&
                state.utilization!.disks.isNotEmpty) ...[
              _buildDisksSection(context, state),
            ],

            // 网络接口
            if (state.networkInterfaces != null &&
                state.networkInterfaces!.isNotEmpty) ...[
              _buildNetworkInterfacesSection(context, state),
            ],
          ],
          if (initialTab != 'network' && state.disks.isNotEmpty)
            _physicalDrives(context, state.disks),
        ]
            .map((child) => Padding(
                padding: const EdgeInsets.only(bottom: 16), child: child))
            .toList(),
      ),
    );
  }

  Widget _heading(
          BuildContext context, String label, IconData icon, Color tint) =>
      Row(children: [
        GlassGlyph(icon, tint, size: 32),
        const SizedBox(width: 10),
        Expanded(
            child: Text(context.tr(label),
                style: Theme.of(context).textTheme.titleMedium))
      ]);

  Widget _buildCpuCard(BuildContext context, SystemLoaded state) {
    final cpu = state.utilization?.cpu;
    final cpuPercent = cpu?.total ?? 0;

    return GlassPanel(
      child: Padding(
        padding: GlassLayout.inset,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _heading(context, 'CPU 使用率', CupertinoIcons.gauge,
                const Color(0xff147fee)),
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
              Wrap(
                spacing: 24,
                runSpacing: 10,
                children: [
                  _buildCpuDetail(context, context.tr('用户'), cpu.user),
                  _buildCpuDetail(context, context.tr('系统'), cpu.system),
                  _buildCpuDetail(context, context.tr('空闲'), 100 - cpu.total),
                ],
              ),
              if (cpu.coreLoads.isNotEmpty) ...[
                const SizedBox(height: 12),
                Wrap(spacing: 12, runSpacing: 4, children: [
                  for (final entry in cpu.coreLoads.entries)
                    Text(
                        'CPU ${entry.key}: ${entry.value.toStringAsFixed(1)}%'),
                ]),
              ],
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildCpuDetail(BuildContext context, String label, double value) {
    return Column(
      children: [
        Text(
          label,
          style: Theme.of(context).textTheme.bodySmall,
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

    return GlassPanel(
      child: Padding(
        padding: GlassLayout.inset,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _heading(context, '内存使用率', CupertinoIcons.layers_fill,
                const Color(0xff8151d8)),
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
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
            ),
            if (memory != null) ...[
              const SizedBox(height: 10),
              Wrap(spacing: 12, runSpacing: 4, children: [
                for (final (label, kb) in [
                  (context.english ? 'Available' : '可用', memory.availableKB),
                  (context.english ? 'Cached' : '缓存', memory.cachedKB),
                  (context.english ? 'Buffers' : '缓冲', memory.bufferKB),
                ])
                  if (kb != null)
                    Text('$label: ${(kb / 1024).toStringAsFixed(1)} MB'),
              ]),
            ],
            if (memory != null && memory.availableSwapKB != null) ...[
              const Divider(height: 24),
              Text(memory.totalSwapKB == 0
                  ? context.tr('交换空间未启用')
                  : '${context.english ? 'Swap' : '交换空间'}  ${(memory.usedSwapKB / 1024).toStringAsFixed(1)} / ${(memory.totalSwapKB / 1024).toStringAsFixed(1)} MB'),
              if (memory.totalSwapKB > 0)
                LinearProgressIndicator(
                    value: memory.usedSwapKB / memory.totalSwapKB),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildNetworkCard(BuildContext context, SystemLoaded state) {
    final network = state.utilization?.network;
    final rxBytes = network?.rx ?? 0;
    final txBytes = network?.tx ?? 0;

    return GlassPanel(
      child: Padding(
        padding: GlassLayout.inset,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _heading(
                context, '网络速度', CupertinoIcons.wifi, const Color(0xff0e9a82)),
            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(
                  child: _buildSpeedItem(
                    context,
                    context.tr('下载'),
                    _formatSpeed(rxBytes),
                    CupertinoIcons.arrow_down,
                    Colors.blue,
                  ),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: _buildSpeedItem(
                    context,
                    context.tr('上传'),
                    _formatSpeed(txBytes),
                    CupertinoIcons.arrow_up,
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
        FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              speed,
              style: Theme.of(context).textTheme.titleLarge?.copyWith(
                    fontWeight: FontWeight.bold,
                  ),
            )),
        const SizedBox(height: 5),
        Text(
          label,
          style: Theme.of(context).textTheme.bodySmall,
        ),
      ],
    );
  }

  Widget _buildTemperatureCard(BuildContext context, SystemLoaded state) {
    final system = state.info?.temperature ?? 0;
    final disk = state.highestDiskTemperature;
    return GlassPanel(
        padding: GlassLayout.inset,
        child: Column(children: [
          for (final (label, degrees) in [('系统温度', system), ('硬盘最高温度', disk)])
            if (degrees > 0)
              Padding(
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  child: Row(children: [
                    Icon(CupertinoIcons.thermometer,
                        color: _getTempColor(degrees.toDouble())),
                    const SizedBox(width: 10),
                    Expanded(
                        child: Text(context.tr(label),
                            style: Theme.of(context).textTheme.titleMedium)),
                    Text('$degrees °C',
                        style: Theme.of(context).textTheme.titleLarge),
                  ])),
        ]));
  }

  Widget _physicalDrives(BuildContext context, List<HardDiskInfo> drives) {
    final type = Theme.of(context).textTheme;
    return GlassPanel(
        padding: GlassLayout.inset,
        child:
            Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          _heading(context, '硬盘状态', CupertinoIcons.layers_fill,
              const Color(0xff147fee)),
          for (final (i, disk) in drives.indexed) ...[
            if (i > 0)
              const Divider(height: 32)
            else
              const SizedBox(height: 18),
            Row(children: [
              Icon(
                  disk.isHealthy
                      ? CupertinoIcons.layers_fill
                      : CupertinoIcons.exclamationmark_triangle,
                  color: disk.isHealthy
                      ? Theme.of(context).colorScheme.primary
                      : Theme.of(context).colorScheme.error),
              const SizedBox(width: 10),
              Expanded(child: Text(disk.id, style: type.titleMedium)),
              if (disk.temperature > 0)
                Text('${disk.temperature} °C', style: type.titleMedium),
            ]),
            if (disk.model.isNotEmpty)
              Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Text(disk.model)),
            const SizedBox(height: 6),
            Wrap(spacing: 12, runSpacing: 6, children: [
              for (final text in [
                if (disk.status.isNotEmpty)
                  disk.status == 'normal' ? context.tr('正常') : disk.status,
                if (disk.sizeTotal > 0) disk.capacityText,
                if (disk.firmware.isNotEmpty) disk.firmware,
                if (disk.badSector > 0)
                  '${context.tr("坏扇区")} ${disk.badSector}',
              ])
                Text(text, style: type.bodySmall)
            ])
          ]
        ]));
  }

  Widget _buildStorageSection(BuildContext context, SystemLoaded state) {
    final volumes = state.storage!;

    return GlassPanel(
      child: Padding(
        padding: GlassLayout.inset,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _heading(context, '存储空间', CupertinoIcons.folder_fill,
                const Color(0xfff59820)),
            const SizedBox(height: 16),
            ...volumes.map((vol) => _buildVolumeItem(context, vol)),
          ],
        ),
      ),
    );
  }

  Widget _buildVolumeItem(BuildContext context, StorageVolume volume) {
    final percent = volume.usedPercent;

    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                  child: Text(volume.name.isEmpty ? volume.id : volume.name)),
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
            '${volume.usedSizeText} / ${volume.totalSizeText}',
            style: Theme.of(context).textTheme.bodySmall,
          ),
        ],
      ),
    );
  }

  Widget _buildDisksSection(BuildContext context, SystemLoaded state) {
    final disks = state.utilization?.disks ?? [];

    return GlassPanel(
      child: Padding(
        padding: GlassLayout.inset,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _heading(context, '硬盘负载', CupertinoIcons.layers_fill,
                const Color(0xff147fee)),
            const SizedBox(height: 16),
            ...disks.map((disk) => _buildDiskItem(context, disk)),
          ],
        ),
      ),
    );
  }

  Widget _buildDiskItem(BuildContext context, DiskInfo disk) {
    final displayName =
        disk.displayName.isNotEmpty ? disk.displayName : disk.device;
    final utilization = disk.utilization;
    final isHighUtilization = utilization > 80;

    return Padding(
        padding: const EdgeInsets.symmetric(vertical: 9),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Expanded(child: Text(displayName)),
            Text('$utilization%')
          ]),
          const SizedBox(height: 8),
          LinearProgressIndicator(
              value: (utilization / 100).clamp(0, 1),
              minHeight: 6,
              borderRadius: BorderRadius.circular(4),
              color: isHighUtilization
                  ? Colors.orange
                  : Theme.of(context).colorScheme.primary),
          const SizedBox(height: 8),
          Wrap(spacing: 18, runSpacing: 6, children: [
            Text('${context.english ? "Reads" : "读取"} ${disk.readAccess}',
                style: Theme.of(context).textTheme.bodySmall),
            Text('${context.english ? "Writes" : "写入"} ${disk.writeAccess}',
                style: Theme.of(context).textTheme.bodySmall),
          ])
        ]));
  }

  Widget _buildNetworkInterfacesSection(
      BuildContext context, SystemLoaded state) {
    final interfaces = state.networkInterfaces ?? [];

    return GlassPanel(
      child: Padding(
        padding: GlassLayout.inset,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _heading(
                context, '网络接口', CupertinoIcons.wifi, const Color(0xff0e9a82)),
            const SizedBox(height: 16),
            ...interfaces
                .map((iface) => _buildNetworkInterfaceItem(context, iface)),
          ],
        ),
      ),
    );
  }

  Widget _buildNetworkInterfaceItem(
      BuildContext context, Map<String, dynamic> iface) {
    final name = (iface['name'] ?? iface['id'])?.toString() ?? '';
    final address = iface['ip'];
    final ipv4 = address is Map ? address['ipv4'] : address;
    final ip = (ipv4 is Map ? ipv4['address'] : ipv4)?.toString() ?? '';
    final mac = iface['mac']?.toString() ?? '';
    final speed = int.tryParse(iface['speed'].toString()) ?? 0;
    final isUp = iface['is_up'] == true ||
        iface['up'] == true ||
        iface['status'] == 'connected';
    final statusColor = isUp
        ? (isNight(context) ? const Color(0xff82e4ad) : const Color(0xff146641))
        : Theme.of(context).colorScheme.onSurfaceVariant;

    return Container(
      padding: const EdgeInsets.all(12),
      margin: const EdgeInsets.only(bottom: 8),
      decoration: BoxDecoration(
        color: Theme.of(context)
            .colorScheme
            .surfaceContainerHighest
            .withAlpha(128),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        children: [
          Icon(
            isUp ? CupertinoIcons.wifi : CupertinoIcons.wifi_slash,
            color: statusColor,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Flexible(
                        child: Text(
                      name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontWeight: FontWeight.w500),
                    )),
                    const SizedBox(width: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 6, vertical: 2),
                      decoration: BoxDecoration(
                        color: statusColor.withValues(alpha: .10),
                        borderRadius: BorderRadius.circular(4),
                      ),
                      child: Text(
                        isUp ? context.tr('在线') : context.tr('离线'),
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: statusColor,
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

class _TimeoutSetting extends StatelessWidget {
  const _TimeoutSetting();
  @override
  Widget build(BuildContext context) {
    final prefs = context.watch<AppPreferences>();
    return GlassPanel(
        child: ListTile(
            title: Text(context.tr('请求超时')),
            subtitle: Text(context.tr('适用于后续 NAS 接口请求')),
            trailing: DropdownButton<int>(
                value: prefs.timeout,
                items: [
                  for (final seconds in [10, 15, 30, 60, 120])
                    DropdownMenuItem(
                        value: seconds,
                        child:
                            Text(context.english ? '$seconds s' : '$seconds 秒'))
                ],
                onChanged: (v) {
                  if (v != null) prefs.setTimeout(v);
                })));
  }
}
