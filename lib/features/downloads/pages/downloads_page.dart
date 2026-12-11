import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import '../../../core/downloads/bloc/download_bloc.dart';
import '../../../core/downloads/models/download_task.dart';

class DownloadsPage extends StatelessWidget {
  const DownloadsPage({super.key});

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<DownloadBloc, DownloadState>(
      builder: (context, state) {
        if (state is DownloadLoading) {
          return const Center(child: CircularProgressIndicator());
        }

        if (state is DownloadLoaded) {
          return _buildContent(context, state);
        }

        if (state is DownloadError) {
          return _buildError(context, state.message);
        }

        return const Center(child: Text('无数据'));
      },
    );
  }

  Widget _buildContent(BuildContext context, DownloadLoaded state) {
    return Column(
      children: [
        // 速度统计栏
        _buildSpeedBar(context, state),

        // 任务统计卡片
        _buildStatsCards(context, state),

        // 工具栏
        _buildToolbar(context, state),

        // 任务列表
        Expanded(
          child: _buildTaskList(context, state),
        ),
      ],
    );
  }

  Widget _buildSpeedBar(BuildContext context, DownloadLoaded state) {
    final stat = state.stat;
    final downloadSpeed = stat?.speedDownload ?? 0;
    final uploadSpeed = stat?.speedUpload ?? 0;

    return Container(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 0),
      child: Row(
        children: [
          // 下载速度
          Row(
            children: [
              Container(
                width: 8,
                height: 8,
                decoration: const BoxDecoration(
                  color: Color(0xFF2563EB),
                  shape: BoxShape.circle,
                ),
              ),
              const SizedBox(width: 8),
              Text(
                '下载:',
                style: TextStyle(
                  fontSize: 13,
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(width: 4),
              Text(
                DownloadTask.formatSpeed(downloadSpeed),
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ],
          ),

          const SizedBox(width: 24),

          // 上传速度
          Row(
            children: [
              Container(
                width: 8,
                height: 8,
                decoration: const BoxDecoration(
                  color: Color(0xFF10B981),
                  shape: BoxShape.circle,
                ),
              ),
              const SizedBox(width: 8),
              Text(
                '上传:',
                style: TextStyle(
                  fontSize: 13,
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(width: 4),
              Text(
                DownloadTask.formatSpeed(uploadSpeed),
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildStatsCards(BuildContext context, DownloadLoaded state) {
    return Container(
      margin: const EdgeInsets.fromLTRB(20, 16, 20, 0),
      child: Row(
        children: [
          Expanded(
            child: _buildStatCard(
              context,
              '${state.totalCount}',
              '全部',
              const Color(0xFF374151),
              true,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: _buildStatCard(
              context,
              '${state.downloadingCount}',
              '下载中',
              const Color(0xFF2563EB),
              false,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: _buildStatCard(
              context,
              '${state.finishedCount}',
              '已完成',
              const Color(0xFF10B981),
              false,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: _buildStatCard(
              context,
              '${state.errorCount}',
              '失败',
              const Color(0xFFEF4444),
              false,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildStatCard(
    BuildContext context,
    String count,
    String label,
    Color color,
    bool isActive,
  ) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 12),
      decoration: BoxDecoration(
        color: isActive
            ? const Color(0xFF2563EB).withValues(alpha: 0.08)
            : Theme.of(context).colorScheme.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: isActive
              ? const Color(0xFF2563EB)
              : Theme.of(context).colorScheme.outlineVariant,
          width: 1,
        ),
      ),
      child: Column(
        children: [
          Text(
            count,
            style: TextStyle(
              fontSize: 20,
              fontWeight: FontWeight.bold,
              color: color,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            label,
            style: TextStyle(
              fontSize: 12,
              color: isActive
                  ? const Color(0xFF2563EB)
                  : Theme.of(context).colorScheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildToolbar(BuildContext context, DownloadLoaded state) {
    return Container(
      margin: const EdgeInsets.fromLTRB(20, 16, 20, 0),
      child: Row(
        children: [
          Text(
            '共 ${state.totalCount} 个任务',
            style: TextStyle(
              fontSize: 13,
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
          ),
          const Spacer(),
          TextButton(
            onPressed: state.finishedCount > 0
                ? () {
                    showDialog(
                      context: context,
                      builder: (dialogCtx) => AlertDialog(
                        title: const Text('清除已完成任务'),
                        content: Text(
                          '确定要清除 ${state.finishedCount} 个已完成的下载任务吗？（不会删除已下载的文件）',
                        ),
                        actions: [
                          TextButton(
                            onPressed: () => Navigator.pop(dialogCtx),
                            child: const Text('取消'),
                          ),
                          FilledButton(
                            onPressed: () {
                              Navigator.pop(dialogCtx);
                              context
                                  .read<DownloadBloc>()
                                  .add(DownloadClearCompleted());
                            },
                            child: const Text('清除'),
                          ),
                        ],
                      ),
                    );
                  }
                : null,
            child: Text(
              '清除已完成',
              style: TextStyle(
                fontSize: 13,
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ),
          ),
          const SizedBox(width: 8),
          ElevatedButton.icon(
            onPressed: () => _pasteAndCreate(context),
            icon: const Icon(Icons.content_paste, size: 16),
            label: const Text('粘贴链接', style: TextStyle(fontSize: 13)),
            style: ElevatedButton.styleFrom(
              backgroundColor: Theme.of(context).colorScheme.surface,
              foregroundColor: Theme.of(context).colorScheme.onSurface,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(8),
                side: BorderSide(color: Theme.of(context).colorScheme.outlineVariant),
              ),
            ),
          ),
          const SizedBox(width: 8),
          ElevatedButton(
            onPressed: () => _showCreateDialog(context),
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFF2563EB),
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(8),
              ),
            ),
            child: const Text('新建', style: TextStyle(fontSize: 13)),
          ),
        ],
      ),
    );
  }

  Widget _buildTaskList(BuildContext context, DownloadLoaded state) {
    if (state.tasks.isEmpty) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              Icons.download_done,
              size: 64,
              color: Theme.of(context).colorScheme.onSurfaceVariant.withValues(alpha: 0.5),
            ),
            const SizedBox(height: 16),
            Text(
              '暂无下载任务',
              style: TextStyle(
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      );
    }

    return RefreshIndicator(
      onRefresh: () async {
        context.read<DownloadBloc>().add(DownloadLoadTasks());
        await Future.delayed(const Duration(seconds: 1));
      },
      child: ListView.builder(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 100),
        itemCount: state.tasks.length,
        itemBuilder: (context, index) {
          return _buildTaskItem(context, state.tasks[index]);
        },
      ),
    );
  }

  Widget _buildTaskItem(BuildContext context, DownloadTask task) {
    Color statusColor;
    IconData statusIcon;

    switch (task.status) {
      case 'downloading':
        statusColor = const Color(0xFF2563EB);
        statusIcon = Icons.downloading;
        break;
      case 'finished':
        statusColor = const Color(0xFF10B981);
        statusIcon = Icons.check;
        break;
      case 'error':
        statusColor = const Color(0xFFEF4444);
        statusIcon = Icons.close;
        break;
      case 'paused':
        statusColor = const Color(0xFFF59E0B);
        statusIcon = Icons.pause;
        break;
      default:
        statusColor = const Color(0xFF6B7280);
        statusIcon = Icons.hourglass_empty;
    }

    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.symmetric(vertical: 12),
      decoration: BoxDecoration(
        border: Border(
          bottom: BorderSide(
            color:
                Theme.of(context).colorScheme.outlineVariant.withValues(alpha: 0.5),
          ),
        ),
      ),
      child: Row(
        children: [
          // 状态图标
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              color: statusColor.withValues(alpha: 0.1),
              shape: BoxShape.circle,
            ),
            child: Icon(statusIcon, color: statusColor, size: 18),
          ),

          const SizedBox(width: 12),

          // 任务信息
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  task.title,
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w500,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 4),
                Row(
                  children: [
                    Text(
                      task.statusText,
                      style: TextStyle(
                        fontSize: 12,
                        color: statusColor,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Text(
                      DownloadTask.formatSize(task.size),
                      style: TextStyle(
                        fontSize: 12,
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                      ),
                    ),
                    if (task.isDownloading) ...[
                      const SizedBox(width: 12),
                      Text(
                        DownloadTask.formatSpeed(task.speed),
                        style: TextStyle(
                          fontSize: 12,
                          color: Theme.of(context).colorScheme.primary,
                        ),
                      ),
                    ],
                  ],
                ),
                if (task.isDownloading) ...[
                  const SizedBox(height: 4),
                  LinearProgressIndicator(
                    value: task.progress,
                    minHeight: 4,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ],
              ],
            ),
          ),

          // 操作按钮
          PopupMenuButton<String>(
            icon: Icon(
              Icons.more_vert,
              size: 18,
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
            onSelected: (value) => _handleAction(context, value, task),
            itemBuilder: (context) => [
              if (task.canPause)
                const PopupMenuItem(
                  value: 'pause',
                  child: Text('暂停'),
                ),
              if (task.canResume)
                const PopupMenuItem(
                  value: 'resume',
                  child: Text('继续'),
                ),
              if (task.canRetry)
                const PopupMenuItem(
                  value: 'retry',
                  child: Text('重试'),
                ),
              if (task.canDelete)
                const PopupMenuItem(
                  value: 'delete',
                  child: Text('删除'),
                ),
              const PopupMenuItem(
                value: 'details',
                child: Text('详情'),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildError(BuildContext context, String message) {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(
            Icons.error_outline,
            size: 64,
            color: Theme.of(context).colorScheme.error,
          ),
          const SizedBox(height: 16),
          Text(
            message,
            style: TextStyle(
              color: Theme.of(context).colorScheme.error,
            ),
          ),
          const SizedBox(height: 16),
          ElevatedButton(
            onPressed: () {
              context.read<DownloadBloc>().add(DownloadLoadTasks());
            },
            child: const Text('重试'),
          ),
        ],
      ),
    );
  }

  void _handleAction(BuildContext context, String action, DownloadTask task) {
    final bloc = context.read<DownloadBloc>();

    switch (action) {
      case 'pause':
        bloc.add(DownloadPauseTask(taskId: task.id));
        break;
      case 'resume':
        bloc.add(DownloadResumeTask(taskId: task.id));
        break;
      case 'retry':
        bloc.add(DownloadRetryTask(taskId: task.id));
        break;
      case 'delete':
        _showDeleteConfirm(context, task);
        break;
      case 'details':
        _showTaskDetails(context, task);
        break;
    }
  }

  void _showDeleteConfirm(BuildContext context, DownloadTask task) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('删除任务'),
        content: Text('确定要删除 "${task.title}" 吗？'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('取消'),
          ),
          TextButton(
            onPressed: () {
              Navigator.pop(context);
              context
                  .read<DownloadBloc>()
                  .add(DownloadDeleteTask(taskId: task.id));
            },
            child: const Text('删除'),
          ),
        ],
      ),
    );
  }

  void _showTaskDetails(BuildContext context, DownloadTask task) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => DraggableScrollableSheet(
        initialChildSize: 0.6,
        minChildSize: 0.3,
        maxChildSize: 0.9,
        expand: false,
        builder: (ctx, scrollController) => Container(
          padding: const EdgeInsets.all(20),
          child: ListView(
            controller: scrollController,
            children: [
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: Theme.of(ctx).colorScheme.outlineVariant,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              const SizedBox(height: 20),
              Text(
                task.title,
                style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w600),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 24),
              _buildDetailRow(ctx, '状态', task.statusText),
              _buildDetailRow(ctx, '大小', DownloadTask.formatSize(task.size)),
              _buildDetailRow(ctx, '已下载', DownloadTask.formatSize(task.downloaded)),
              if (task.isDownloading)
                _buildDetailRow(ctx, '速度', DownloadTask.formatSpeed(task.speed)),
              if (task.progress > 0)
                _buildDetailRow(ctx, '进度', '${(task.progress * 100).toStringAsFixed(1)}%'),
              if (task.url != null) ...[
                const SizedBox(height: 12),
                const Divider(),
                const SizedBox(height: 12),
                const Text('下载链接', style: TextStyle(fontWeight: FontWeight.w500)),
                const SizedBox(height: 8),
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: Theme.of(ctx).colorScheme.surfaceContainerHighest,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          task.url!,
                          style: const TextStyle(fontSize: 12),
                          maxLines: 3,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      IconButton(
                        icon: const Icon(Icons.copy, size: 18),
                        onPressed: () {
                          Clipboard.setData(ClipboardData(text: task.url!));
                          ScaffoldMessenger.of(ctx).showSnackBar(
                            const SnackBar(content: Text('已复制链接')),
                          );
                        },
                      ),
                    ],
                  ),
                ),
              ],
              if (task.destination != null) ...[
                const SizedBox(height: 12),
                const Text('保存位置', style: TextStyle(fontWeight: FontWeight.w500)),
                const SizedBox(height: 8),
                Text(task.destination!),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildDetailRow(BuildContext context, String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 80,
            child: Text(
              label,
              style: TextStyle(
                color: Theme.of(context).colorScheme.onSurfaceVariant,
                fontSize: 14,
              ),
            ),
          ),
          Expanded(
            child: Text(
              value,
              style: const TextStyle(fontSize: 14),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _pasteAndCreate(BuildContext context) async {
    try {
      final data = await Clipboard.getData(Clipboard.kTextPlain);
      final text = data?.text?.trim();

      if (text == null || text.isEmpty) {
        if (context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('剪贴板为空')),
          );
        }
        return;
      }

      // 判断是否是支持的下载链接
      if (text.startsWith('http://') ||
          text.startsWith('https://') ||
          text.startsWith('magnet:') ||
          text.startsWith('ftp://') ||
          text.startsWith('ed2k://') ||
          text.toLowerCase().endsWith('.nzb')) {
        if (context.mounted) {
          context.read<DownloadBloc>().add(DownloadCreateTask(url: text));
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('已添加下载: ${text.length > 50 ? text.substring(0, 50) : text}...')),
          );
        }
      } else {
        if (context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('剪贴板内容不是有效的下载链接')),
          );
        }
      }
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('读取剪贴板失败: $e')),
        );
      }
    }
  }

  void _showCreateDialog(BuildContext context) {
    final urlController = TextEditingController();
    final pathController = TextEditingController();
    final usernameController = TextEditingController();
    final passwordController = TextEditingController();
    final unzipPasswordController = TextEditingController();
    bool showAdvanced = false;

    showDialog(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setState) => AlertDialog(
          title: const Text('新建下载'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                TextField(
                  controller: urlController,
                  decoration: const InputDecoration(
                    labelText: '下载链接',
                    hintText: 'HTTP/HTTPS/FTP/磁力链/ED2K',
                    helperText: '支持 HTTP, HTTPS, FTP, Magnet, ED2K, NZB',
                  ),
                  autofocus: true,
                  maxLines: 2,
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: pathController,
                  decoration: const InputDecoration(
                    labelText: '保存路径（可选）',
                    hintText: '/volume1/downloads',
                    helperText: '留空则使用默认下载目录',
                  ),
                ),
                const SizedBox(height: 12),
                GestureDetector(
                  onTap: () => setState(() => showAdvanced = !showAdvanced),
                  child: Row(
                    children: [
                      Icon(
                        showAdvanced ? Icons.expand_less : Icons.expand_more,
                        size: 20,
                      ),
                      const SizedBox(width: 4),
                      Text(
                        '高级选项',
                        style: TextStyle(
                          fontSize: 13,
                          color: Theme.of(context).colorScheme.primary,
                        ),
                      ),
                    ],
                  ),
                ),
                if (showAdvanced) ...[
                  const SizedBox(height: 12),
                  const Divider(),
                  const SizedBox(height: 8),
                  const Text('认证下载', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w500)),
                  const SizedBox(height: 8),
                  TextField(
                    controller: usernameController,
                    decoration: const InputDecoration(
                      labelText: '用户名',
                      isDense: true,
                    ),
                  ),
                  const SizedBox(height: 8),
                  TextField(
                    controller: passwordController,
                    decoration: const InputDecoration(
                      labelText: '密码',
                      isDense: true,
                    ),
                    obscureText: true,
                  ),
                  const SizedBox(height: 12),
                  const Text('解压设置', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w500)),
                  const SizedBox(height: 8),
                  TextField(
                    controller: unzipPasswordController,
                    decoration: const InputDecoration(
                      labelText: '解压密码（可选）',
                      isDense: true,
                    ),
                  ),
                ],
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('取消'),
            ),
            FilledButton(
              onPressed: () {
                final url = urlController.text.trim();
                if (url.isNotEmpty) {
                  Navigator.pop(context);
                  context.read<DownloadBloc>().add(DownloadCreateTask(
                    url: url,
                    destination: pathController.text.isNotEmpty ? pathController.text : null,
                    username: usernameController.text.isNotEmpty ? usernameController.text : null,
                    password: passwordController.text.isNotEmpty ? passwordController.text : null,
                    unzipPassword: unzipPasswordController.text.isNotEmpty ? unzipPasswordController.text : null,
                  ));
                }
              },
              child: const Text('下载'),
            ),
          ],
        ),
      ),
    );
  }
}
