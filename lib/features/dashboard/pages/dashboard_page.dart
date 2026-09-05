import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/auth/bloc/auth_bloc.dart';
import '../../../core/system/bloc/system_bloc.dart';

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
                              color: Theme.of(context).colorScheme.onSurfaceVariant.withValues(alpha: 0.6),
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
        // 权限不足时显示提示卡片（优先判断）
        if (state is SystemLoaded && state.noPermission) {
          return Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: Theme.of(context).colorScheme.surface,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: const Color(0xFFF59E0B).withValues(alpha: 0.3),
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

        // 数据未就绪：骨架屏（utilization 加载中）
        final isDataReady = state is SystemLoaded && state.utilization != null;
        if (state is SystemLoading || state is SystemInitial || !isDataReady) {
          return _buildStatusGridSkeleton(context);
        }

        double cpuPercent = 0;
        String memUsed = '--';
        String memTotal = '--';
        double memPercent = 0;
        String netRx = '--';
        String netTx = '--';
        int temperature = 0;

        // 注：此处 state 已被类型提升为 SystemLoaded（见上方 isDataReady 判断）
        if (state.utilization != null) {
          final u = state.utilization!;
          cpuPercent = u.cpu.total;
          memUsed = u.memory.usedText;
          memTotal = u.memory.totalText;
          memPercent = u.memory.usagePercent;
          netRx = u.network.rxText;
          netTx = u.network.txText;
        }

        // 温度从 SystemInfo 获取（不是 Utilization）
        if (state.info != null) {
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
                detail: state.info != null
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
            color: Colors.black.withValues(alpha: 0.08),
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
                  ? color.withValues(alpha: 0.15)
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

  // ===== 骨架屏：脉冲占位块 =====

  Widget _shimmerBlock(BuildContext context, {double? width, double height = 14, BorderRadius? radius}) {
    return _PulseBlock(
      width: width,
      height: height,
      borderRadius: radius ?? BorderRadius.circular(4),
    );
  }

  // ===== 骨架屏：性能卡片 =====

  Widget _buildStatusGridSkeleton(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20),
      child: GridView.count(
        shrinkWrap: true,
        physics: const NeverScrollableScrollPhysics(),
        crossAxisCount: 2,
        mainAxisSpacing: 10,
        crossAxisSpacing: 10,
        childAspectRatio: 1.8,
        children: List.generate(4, (_) => _buildStatusCardSkeleton(context)),
      ),
    );
  }

  Widget _buildStatusCardSkeleton(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surface,
        borderRadius: BorderRadius.circular(12),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.08),
            blurRadius: 20,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Row(
        children: [
          _shimmerBlock(context, width: 40, height: 40, radius: BorderRadius.circular(10)),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                _shimmerBlock(context, width: 32, height: 10),
                const SizedBox(height: 6),
                _shimmerBlock(context, width: 56, height: 16),
                const SizedBox(height: 4),
                _shimmerBlock(context, width: 80, height: 9),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // ===== 骨架屏：存储卡片 =====

  Widget _buildStorageSkeleton(BuildContext context) {
    return Container(
      margin: const EdgeInsets.fromLTRB(20, 16, 20, 0),
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surface,
        borderRadius: BorderRadius.circular(12),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.08),
            blurRadius: 20,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _shimmerBlock(context, width: 80, height: 15),
          const SizedBox(height: 12),
          ClipRRect(
            borderRadius: BorderRadius.circular(8),
            child: SizedBox(
              width: double.infinity,
              height: 8,
              child: _shimmerBlock(context, height: 8),
            ),
          ),
          const SizedBox(height: 14),
          _shimmerBlock(context, width: double.infinity, height: 14),
          const SizedBox(height: 10),
          _shimmerBlock(context, width: double.infinity, height: 14),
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
                 prev.info?.ramSize != next.info?.ramSize ||
                 prev.storage != next.storage ||
                 prev.storageNoPermission != next.storageNoPermission ||
                 prev.noPermission != next.noPermission;
        }
        return prev.runtimeType != next.runtimeType;
      },
      builder: (context, state) {
        // 权限不足时显示占位提示
        if (state is SystemLoaded && state.noPermission) {
          return Container(
            margin: const EdgeInsets.fromLTRB(20, 16, 20, 0),
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              color: Theme.of(context).colorScheme.surface,
              borderRadius: BorderRadius.circular(12),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.04),
                  blurRadius: 12,
                  offset: const Offset(0, 2),
                ),
              ],
            ),
            child: Row(
              children: [
                Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    color: const Color(0xFFFEF3C7),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: const Icon(
                    Icons.lock_outline,
                    color: Color(0xFFF59E0B),
                    size: 20,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        '存储空间需要管理员权限',
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        '请使用管理员账号登录查看存储空间使用情况',
                        style: TextStyle(
                          fontSize: 12,
                          color: Theme.of(context).colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          );
        }

        int totalUtilization = 0;
        int diskCount = 0;
        bool isWarning = false;

        if (state is SystemLoaded && state.utilization != null) {
          for (final disk in state.utilization!.disks) {
            totalUtilization += disk.utilization;
            diskCount++;
          }
        }

        // 加载中或数据未就绪：骨架屏
        if (state is SystemLoading || state is SystemInitial) {
          return _buildStorageSkeleton(context);
        }

        if (state is! SystemLoaded) {
          return _buildStorageSkeleton(context);
        }

        // 优先使用 Storage API 返回的卷容量数据
        final storageVolumes = state.storage;
        if (storageVolumes != null && storageVolumes.isNotEmpty) {
          // 累加所有卷的容量
          int totalAll = 0;
          int usedAll = 0;
          for (final v in storageVolumes) {
            totalAll += v.totalSize;
            usedAll += v.usedSize;
          }
          final usedPercent = totalAll > 0
              ? ((usedAll / totalAll) * 100).round()
              : 0;
          final isStorageWarn = usedPercent > 90;

          return Container(
            margin: const EdgeInsets.fromLTRB(20, 16, 20, 16),
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: Theme.of(context).colorScheme.surface,
              borderRadius: BorderRadius.circular(12),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.08),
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
                        color: isStorageWarn
                            ? const Color(0xFFFEE2E2)
                            : const Color(0xFFD1FAE5),
                        borderRadius: BorderRadius.circular(9999),
                      ),
                      child: Text(
                        isStorageWarn ? '即将满' : '正常',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w500,
                          color: isStorageWarn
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
                    Flexible(
                      child: Text(
                        '${_formatSize(usedAll)} / ${_formatSize(totalAll)}',
                        style: const TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.w700,
                        ),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      '$usedPercent%',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                        color: isStorageWarn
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
                    value: usedPercent / 100.0,
                    minHeight: 8,
                    backgroundColor: Theme.of(context).colorScheme.outlineVariant,
                    valueColor: AlwaysStoppedAnimation<Color>(
                      isStorageWarn
                          ? const Color(0xFFEF4444)
                          : const Color(0xFF2563EB),
                    ),
                  ),
                ),

                // 如果有多个卷，列出每个卷
                if (storageVolumes.length > 1) ...[
                  const SizedBox(height: 12),
                  ...storageVolumes.map((v) => Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: Row(
                      children: [
                        Icon(
                          Icons.storage_rounded,
                          size: 14,
                          color: Theme.of(context).colorScheme.onSurfaceVariant,
                        ),
                        const SizedBox(width: 6),
                        Text(
                          v.name.isNotEmpty ? v.name : 'volume${v.id}',
                          style: TextStyle(
                            fontSize: 12,
                            color: Theme.of(context).colorScheme.onSurfaceVariant,
                          ),
                        ),
                        const Spacer(),
                        Text(
                          '${v.usedSizeText} / ${v.totalSizeText}',
                          style: TextStyle(
                            fontSize: 12,
                            color: Theme.of(context).colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  )),
                ],
              ],
            ),
          );
        }

        // 兜底：没有 storage 数据时，仅显示磁盘 IO 利用率（不再混 RAM 信息）
        final avgUtil = diskCount > 0 ? (totalUtilization / diskCount).round() : 0;

        // 磁盘 IO 利用率过高时标记为警告状态（控制进度条/文字配色）
        if (avgUtil > 90) {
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
                color: Colors.black.withValues(alpha: 0.08),
                blurRadius: 20,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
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
                          : const Color(0xFFFEE2E2),
                      borderRadius: BorderRadius.circular(9999),
                    ),
                    child: const Text(
                      '无法获取',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w500,
                        color: Color(0xFFEF4444),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),

              const Text(
                '暂无法读取卷容量信息',
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                '检测到 $diskCount 块磁盘 · 平均 I/O ${avgUtil}%',
                style: TextStyle(
                  fontSize: 12,
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 10),
              ClipRRect(
                borderRadius: BorderRadius.circular(4),
                child: LinearProgressIndicator(
                  value: avgUtil / 100.0,
                  minHeight: 8,
                  backgroundColor: Theme.of(context).colorScheme.outlineVariant,
                  valueColor: const AlwaysStoppedAnimation<Color>(Color(0xFF2563EB)),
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
      padding: const EdgeInsets.fromLTRB(16, 20, 16, 20),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surface,
        borderRadius: BorderRadius.circular(20),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.08),
            blurRadius: 20,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Padding(
            padding: EdgeInsets.symmetric(horizontal: 4),
            child: Text(
              '快捷操作',
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          const SizedBox(height: 16),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: _buildActionButton(
                  context,
                  icon: Icons.folder_outlined,
                  label: '文件管理',
                  color: const Color(0xFF667eea),
                ),
              ),
              Expanded(
                child: _buildActionButton(
                  context,
                  icon: Icons.photo_library_outlined,
                  label: '图库',
                  color: const Color(0xFFf093fb),
                ),
              ),
              Expanded(
                child: _buildActionButton(
                  context,
                  icon: Icons.download_outlined,
                  label: '下载',
                  color: const Color(0xFF4facfe),
                ),
              ),
              Expanded(
                child: _buildActionButton(
                  context,
                  icon: Icons.settings_outlined,
                  label: '设置',
                  color: const Color(0xFF434343),
                ),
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
              colors: [color, color.withValues(alpha: 0.8)],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
            borderRadius: BorderRadius.circular(14),
            boxShadow: [
              BoxShadow(
                color: color.withValues(alpha: 0.3),
                blurRadius: 8,
                offset: const Offset(0, 3),
              ),
            ],
          ),
          child: Icon(icon, color: Colors.white, size: 22),
        ),
        const SizedBox(height: 6),
        // 使用 Padding 给文字留出左右边距，避免贴边
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 2),
          child: Text(
            label,
            style: TextStyle(
              fontSize: 11,
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
            // 允许换行，最长 2 行
            maxLines: 2,
            textAlign: TextAlign.center,
            softWrap: true,
          ),
        ),
      ],
    );
  }


  // ===== 磁盘温度卡片已移除 =====
  // 之前 _buildDiskTempCard 显示 Drive 1/Drive 2 的 I/O 利用率，
  // 与设计文档（"系统监控详细设计文档"）不符（设计里磁盘监控在专门的系统监控页面带 Tab 切换），
  // 故删除。硬盘详情可到系统监控入口查看。

  /// 格式化字节数为可读字符串（自动选择 B/KB/MB/GB/TB/PB）
  /// 用十进制（SI）单位，和群晖 DSM 一致
  String _formatSize(int bytes) {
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

/// 骨架占位块 — 使用 FadeTransition 做透明度脉冲，web 兼容
class _PulseBlock extends StatefulWidget {
  final double? width;
  final double height;
  final BorderRadius borderRadius;

  const _PulseBlock({
    this.width,
    required this.height,
    required this.borderRadius,
  });

  @override
  State<_PulseBlock> createState() => _PulseBlockState();
}

class _PulseBlockState extends State<_PulseBlock>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      duration: const Duration(milliseconds: 1400),
      vsync: this,
    )..repeat(reverse: true);
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    // 浅色模式: 灰色块, 深色模式: 浅灰色块
    final skeletonColor = isDark
        ? const Color(0xFF3A3F47)
        : const Color(0xFFE2E8F0);
    return FadeTransition(
      opacity: Tween<double>(begin: 1.0, end: 0.4).animate(
        CurvedAnimation(parent: _ctrl, curve: Curves.easeInOut),
      ),
      child: Container(
        width: widget.width,
        height: widget.height,
        decoration: BoxDecoration(
          color: skeletonColor,
          borderRadius: widget.borderRadius,
        ),
      ),
    );
  }
}
