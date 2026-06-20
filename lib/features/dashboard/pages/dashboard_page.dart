import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/auth/bloc/auth_bloc.dart';
import '../../../core/system/bloc/system_bloc.dart';
import '../../../core/system/models/system_info.dart';

class DashboardPage extends StatelessWidget {
  const DashboardPage({super.key});

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // 顶部欢迎栏（用户信息）
          _buildWelcomeHeader(context),
          
          // 系统性能卡片
          _buildStatusGrid(context),
          
          // 存储空间卡片
          _buildStorageCard(context),
          
          // 快捷操作
          _buildQuickActions(context),
          
          // 磁盘温度
          _buildDiskTempCard(context),
          
          const SizedBox(height: 100), // 底部导航栏空间
        ],
      ),
    );
  }

  // ===== 用户信息头部 =====

  Widget _buildWelcomeHeader(BuildContext context) {
    return BlocBuilder<AuthBloc, AuthState>(
      buildWhen: (prev, next) => prev.runtimeType != next.runtimeType,
      builder: (context, authState) {
        String username = '用户';
        String server = '';
        if (authState is Authenticated) {
          username = authState.user.username;
          server = authState.user.server;
        }

        return BlocBuilder<SystemBloc, SystemState>(
          buildWhen: (prev, next) {
            if (prev is SystemLoaded && next is SystemLoaded) {
              return prev.info?.model != next.info?.model ||
                     prev.info?.firmwareVer != next.info?.firmwareVer ||
                     prev.info?.versionString != next.info?.versionString;
            }
            return prev.runtimeType != next.runtimeType;
          },
          builder: (context, state) {
            String model = 'Synology NAS';
            String dsm = 'DSM';
            if (state is SystemLoaded && state.info != null) {
              model = state.info!.model.isNotEmpty ? state.info!.model : model;
              dsm = state.info!.dsmVersionText;
            }

            return Container(
              padding: const EdgeInsets.fromLTRB(20, 60, 20, 20),
              child: Row(
                children: [
                  // 头像
                  Container(
                    width: 56,
                    height: 56,
                    decoration: BoxDecoration(
                      gradient: const LinearGradient(
                        colors: [Color(0xFF667eea), Color(0xFF764ba2)],
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                      ),
                      borderRadius: BorderRadius.circular(28),
                    ),
                    child: Center(
                      child: Text(
                        username.isNotEmpty ? username[0].toUpperCase() : 'U',
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 24,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 16),
                  
                  // 欢迎文字
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '欢迎回来，$username',
                          style: Theme.of(context).textTheme.titleLarge?.copyWith(
                            fontWeight: FontWeight.w600,
                          ),
                          overflow: TextOverflow.ellipsis,
                        ),
                        const SizedBox(height: 4),
                        Text(
                          '$model · $dsm',
                          style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                            color: Theme.of(context).colorScheme.onSurfaceVariant,
                          ),
                        ),
                        if (server.isNotEmpty)
                          Text(
                            server,
                            style: Theme.of(context).textTheme.bodySmall?.copyWith(
                              color: Theme.of(context).colorScheme.onSurfaceVariant.withOpacity(0.6),
                            ),
                            overflow: TextOverflow.ellipsis,
                          ),
                      ],
                    ),
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }

  // ===== 性能状态卡片 =====

  Widget _buildStatusGrid(BuildContext context) {
    return BlocBuilder<SystemBloc, SystemState>(
      buildWhen: (prev, next) {
        if (prev is SystemLoaded && next is SystemLoaded) {
          return prev.utilization != next.utilization ||
                 prev.info?.temperature != next.info?.temperature ||
                 prev.info?.ramSize != next.info?.ramSize ||
                 prev.noPermission != next.noPermission;
        }
        return prev.runtimeType != next.runtimeType;
      },
      builder: (context, state) {
        // 权限不足时显示提示卡片
        if (state is SystemLoaded && state.noPermission) {
          return Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: Theme.of(context).colorScheme.surface,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: const Color(0xFFF59E0B).withOpacity(0.3),
                ),
              ),
              child: Row(
                children: [
                  const Icon(Icons.info_outline, color: Color(0xFFF59E0B), size: 20),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          '性能数据需要管理员权限',
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                            color: Color(0xFFF59E0B),
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          '当前账号无权访问系统监控 API，请使用管理员账号登录查看',
                          style: TextStyle(
                            fontSize: 11,
                            color: Theme.of(context).colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          );
        }

        double cpuPercent = 0;
        String memUsed = '--';
        String memTotal = '--';
        double memPercent = 0;
        String netRx = '--';
        String netTx = '--';
        int temperature = 0;

        if (state is SystemLoaded && state.utilization != null) {
          final u = state.utilization!;
          cpuPercent = u.cpu.total;
          memUsed = u.memory.usedText;
          memTotal = u.memory.totalText;
          memPercent = u.memory.usagePercent;
          netRx = u.network.rxText;
          netTx = u.network.txText;
        }

        // 温度从 SystemInfo 获取（不是 Utilization）
        if (state is SystemLoaded && state.info != null) {
          temperature = state.info!.temperature;
        }

        return Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20),
          child: GridView.count(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            crossAxisCount: 2,
            mainAxisSpacing: 10,
            crossAxisSpacing: 10,
            childAspectRatio: 1.8,
            children: [
              _buildStatusCard(
                context,
                icon: Icons.memory,
                label: 'CPU',
                value: '${cpuPercent.toStringAsFixed(0)}%',
                detail: state is SystemLoaded && state.info != null
                    ? 'RAM ${state.info!.ramSizeText}'
                    : '加载中...',
                color: const Color(0xFF2563EB),
                bgColor: const Color(0xFFEFF6FF),
                progress: cpuPercent / 100,
              ),
              _buildStatusCard(
                context,
                icon: Icons.storage,
                label: '内存',
                value: memUsed,
                detail: '总共 $memTotal (${memPercent.toStringAsFixed(0)}%)',
                color: const Color(0xFF10B981),
                bgColor: const Color(0xFFD1FAE5),
                progress: memPercent / 100,
              ),
              _buildStatusCard(
                context,
                icon: Icons.arrow_downward,
                label: '下载',
                value: netRx,
                detail: '上传 $netTx',
                color: const Color(0xFFF59E0B),
                bgColor: const Color(0xFFFEF3C7),
                progress: null, // 网络不用进度条
              ),
              _buildStatusCard(
                context,
                icon: Icons.thermostat,
                label: '温度',
                value: temperature > 0 ? '$temperature°C' : '--',
                detail: temperature > 50 ? '温度偏高！' : '正常运行',
                color: temperature > 50
                    ? const Color(0xFFEF4444)
                    : const Color(0xFF8B5CF6),
                bgColor: temperature > 50
                    ? const Color(0xFFFEE2E2)
                    : const Color(0xFFEDE9FE),
                progress: null,
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildStatusCard(
    BuildContext context, {
    required IconData icon,
    required String label,
    required String value,
    required String detail,
    required Color color,
    required Color bgColor,
    double? progress,
  }) {
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surface,
        borderRadius: BorderRadius.circular(12),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.08),
            blurRadius: 20,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Row(
        children: [
          // 图标
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: Theme.of(context).brightness == Brightness.dark
                  ? color.withOpacity(0.15)
                  : bgColor,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(icon, color: color, size: 20),
          ),
          const SizedBox(width: 10),
          
          // 信息
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      label,
                      style: TextStyle(
                        fontSize: 10,
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                      ),
                    ),
                    if (progress != null)
                      SizedBox(
                        width: 50,
                        height: 4,
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(2),
                          child: LinearProgressIndicator(
                            value: progress.clamp(0, 1),
                            backgroundColor: Theme.of(context).colorScheme.outlineVariant,
                            valueColor: AlwaysStoppedAnimation<Color>(color),
                          ),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 2),
                Text(
                  value,
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                Text(
                  detail,
                  style: TextStyle(
                    fontSize: 9,
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // ===== 存储空间卡片 =====

  Widget _buildStorageCard(BuildContext context) {
    return BlocBuilder<SystemBloc, SystemState>(
      buildWhen: (prev, next) {
        if (prev is SystemLoaded && next is SystemLoaded) {
          return prev.utilization?.disks != next.utilization?.disks ||
                 prev.noPermission != next.noPermission;
        }
        return prev.runtimeType != next.runtimeType;
      },
      builder: (context, state) {
        // 权限不足时显示占位
        if (state is SystemLoaded && state.noPermission) {
          return const SizedBox.shrink();
        }

        int totalUtilization = 0;
        int diskCount = 0;
        String status = '正常';
        bool isWarning = false;

        if (state is SystemLoaded && state.utilization != null) {
          for (final disk in state.utilization!.disks) {
            totalUtilization += disk.utilization;
            diskCount++;
          }
        }

        final avgUtil = diskCount > 0 ? (totalUtilization / diskCount).round() : 0;
        final ramSizeMB = state is SystemLoaded ? (state as SystemLoaded).info?.ramSize ?? 0 : 0;
        final ramText = ramSizeMB >= 1024
            ? '${(ramSizeMB / 1024).toStringAsFixed(0)} GB'
            : '$ramSizeMB MB';

        if (avgUtil > 90) {
          status = '即将满';
          isWarning = true;
        }

        return Container(
          margin: const EdgeInsets.fromLTRB(20, 16, 20, 16),
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: Theme.of(context).colorScheme.surface,
            borderRadius: BorderRadius.circular(12),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withOpacity(0.08),
                blurRadius: 20,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          child: Column(
            children: [
              // 标题行
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Text(
                    '存储空间',
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                    decoration: BoxDecoration(
                      color: isWarning
                          ? const Color(0xFFFEE2E2)
                          : const Color(0xFFD1FAE5),
                      borderRadius: BorderRadius.circular(9999),
                    ),
                    child: Text(
                      status,
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w500,
                        color: isWarning
                            ? const Color(0xFFEF4444)
                            : const Color(0xFF10B981),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              
              // 容量和百分比
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                crossAxisAlignment: CrossAxisAlignment.baseline,
                textBaseline: TextBaseline.alphabetic,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.baseline,
                    textBaseline: TextBaseline.alphabetic,
                    children: [
                      Text(
                        'RAM $ramText',
                        style: const TextStyle(
                          fontSize: 22,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(width: 6),
                      Text(
                        '$diskCount 个磁盘',
                        style: TextStyle(
                          fontSize: 13,
                          color: Theme.of(context).colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                  Text(
                    '$avgUtil%',
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                      color: isWarning
                          ? const Color(0xFFEF4444)
                          : const Color(0xFF2563EB),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              
              // 进度条
              ClipRRect(
                borderRadius: BorderRadius.circular(4),
                child: LinearProgressIndicator(
                  value: avgUtil / 100.0,
                  minHeight: 8,
                  backgroundColor: Theme.of(context).colorScheme.outlineVariant,
                  valueColor: AlwaysStoppedAnimation<Color>(
                    isWarning
                        ? const Color(0xFFEF4444)
                        : const Color(0xFF2563EB),
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  // ===== 快捷操作 =====

  Widget _buildQuickActions(BuildContext context) {
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 20),
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surface,
        borderRadius: BorderRadius.circular(20),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.08),
            blurRadius: 20,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            '快捷操作',
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 16),
          GridView.count(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            crossAxisCount: 4,
            mainAxisSpacing: 16,
            crossAxisSpacing: 16,
            children: [
              _buildActionButton(
                context,
                icon: Icons.folder_outlined,
                label: '文件管理',
                color: const Color(0xFF667eea),
              ),
              _buildActionButton(
                context,
                icon: Icons.photo_library_outlined,
                label: '图库',
                color: const Color(0xFFf093fb),
              ),
              _buildActionButton(
                context,
                icon: Icons.download_outlined,
                label: '下载',
                color: const Color(0xFF4facfe),
              ),
              _buildActionButton(
                context,
                icon: Icons.settings_outlined,
                label: '设置',
                color: const Color(0xFF434343),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildActionButton(
    BuildContext context, {
    required IconData icon,
    required String label,
    required Color color,
  }) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 48,
          height: 48,
          decoration: BoxDecoration(
            gradient: LinearGradient(
              colors: [color, color.withOpacity(0.8)],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
            borderRadius: BorderRadius.circular(14),
            boxShadow: [
              BoxShadow(
                color: color.withOpacity(0.3),
                blurRadius: 8,
                offset: const Offset(0, 3),
              ),
            ],
          ),
          child: Icon(icon, color: Colors.white, size: 22),
        ),
        const SizedBox(height: 6),
        Flexible(
          child: Text(
            label,
            style: TextStyle(
              fontSize: 11,
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
            overflow: TextOverflow.ellipsis,
            maxLines: 1,
            textAlign: TextAlign.center,
          ),
        ),
      ],
    );
  }

  // ===== 磁盘温度卡片 =====

  Widget _buildDiskTempCard(BuildContext context) {
    return BlocBuilder<SystemBloc, SystemState>(
      buildWhen: (prev, next) {
        if (prev is SystemLoaded && next is SystemLoaded) {
          return prev.utilization?.disks != next.utilization?.disks ||
                 prev.noPermission != next.noPermission;
        }
        return prev.runtimeType != next.runtimeType;
      },
      builder: (context, state) {
        if (state is! SystemLoaded || state.utilization == null || state.noPermission) {
          return const SizedBox.shrink();
        }

        final disks = state.utilization!.disks;
        if (disks.isEmpty) return const SizedBox.shrink();

        return Container(
          margin: const EdgeInsets.fromLTRB(20, 16, 20, 0),
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            color: Theme.of(context).colorScheme.surface,
            borderRadius: BorderRadius.circular(12),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withOpacity(0.08),
                blurRadius: 20,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                '硬盘状态',
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 12),
              ...disks.map((disk) => _buildDiskRow(context, disk)),
            ],
          ),
        );
      },
    );
  }

  Widget _buildDiskRow(BuildContext context, DiskInfo disk) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        children: [
          Icon(
            Icons.storage,
            size: 18,
            color: Theme.of(context).colorScheme.onSurfaceVariant,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  disk.displayName.isNotEmpty ? disk.displayName : disk.device,
                  style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w500),
                  overflow: TextOverflow.ellipsis,
                ),
                Text(
                  '${disk.type == "internal" ? "内置" : "外置"} · ${disk.device}',
                  style: TextStyle(
                    fontSize: 11,
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
            decoration: BoxDecoration(
              color: disk.utilization > 80
                  ? const Color(0xFFFEE2E2)
                  : Theme.of(context).colorScheme.surfaceVariant,
              borderRadius: BorderRadius.circular(8),
            ),
            child: Text(
              '${disk.utilization}%',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: disk.utilization > 80 ? const Color(0xFFEF4444) : null,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
