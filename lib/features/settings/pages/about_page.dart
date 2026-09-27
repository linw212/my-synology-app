import 'package:flutter/material.dart';

import '../../../shared/widgets/syno_card.dart';

/// 关于页面：版本信息、技术栈、开源依赖
class AboutPage extends StatelessWidget {
  const AboutPage({super.key});

  static const _appName = 'My Synology NAS';
  static const _appVersion = '1.0.0';

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('关于')),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          // 应用标识
          Column(
            children: [
              Container(
                width: 72,
                height: 72,
                decoration: BoxDecoration(
                  color: Theme.of(context).colorScheme.primaryContainer,
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Icon(
                  Icons.storage_rounded,
                  size: 40,
                  color: Theme.of(context).colorScheme.primary,
                ),
              ),
              const SizedBox(height: 16),
              const Text(
                _appName,
                style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 4),
              Text(
                '版本 $_appVersion',
                style: TextStyle(
                  fontSize: 13,
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                '跨平台群晖 NAS 管理应用',
                style: TextStyle(
                  fontSize: 13,
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
          const SizedBox(height: 24),

          SynoCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('集成的群晖服务',
                    style: Theme.of(context).textTheme.titleSmall),
                const SizedBox(height: 12),
                _buildServiceRow(context, 'File Station', '文件管理与传输'),
                _buildServiceRow(context, 'Download Station', '下载任务管理'),
                _buildServiceRow(context, 'Synology Photos', '照片与视频'),
                _buildServiceRow(context, 'System Info / Utilization', '系统监控'),
                _buildServiceRow(context, 'Core Storage', '存储空间'),
              ],
            ),
          ),
          const SizedBox(height: 16),

          SynoCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('技术栈', style: Theme.of(context).textTheme.titleSmall),
                const SizedBox(height: 12),
                Text(
                  'Flutter · flutter_bloc · dio · go_router\n'
                  '支持 Web / Android / iOS / 桌面端',
                  style: TextStyle(
                    fontSize: 13,
                    height: 1.6,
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

  Widget _buildServiceRow(BuildContext context, String name, String desc) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        children: [
          Icon(Icons.check_circle_outline,
              size: 16, color: Theme.of(context).colorScheme.primary),
          const SizedBox(width: 8),
          Expanded(child: Text(name, style: const TextStyle(fontSize: 14))),
          Text(
            desc,
            style: TextStyle(
              fontSize: 12,
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }
}
