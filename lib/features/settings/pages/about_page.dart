import '../../../shared/widgets/glass.dart';
import 'package:flutter/cupertino.dart' show CupertinoIcons;
import '../../../app/l10n.dart';
import 'package:flutter/material.dart';

import '../../../shared/widgets/syno_card.dart';

/// 关于页面：版本信息、技术栈、开源依赖
class AboutPage extends StatelessWidget {
  const AboutPage({super.key});

  static const _appName = 'My Synology NAS';
  static const _appVersion =
      String.fromEnvironment('APP_VERSION', defaultValue: '1.3.0');

  static String versionLabel(BuildContext context) =>
      context.english ? "Version $_appVersion" : "版本 $_appVersion";

  @override
  Widget build(BuildContext context) {
    return GlassScaffold(
      appBar: GlassBar(title: Text(context.tr('关于'))),
      body: ListView(
        padding: GlassLayout.page,
        children: [
          GlassPanel(
              blur: true,
              padding: const EdgeInsets.symmetric(vertical: 24, horizontal: 16),
              child: Column(
                children: [
                  const NasMark(),
                  const SizedBox(height: 16),
                  const Text(
                    _appName,
                    style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    versionLabel(context),
                    style: TextStyle(
                      fontSize: 13,
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    context.tr('跨平台群晖 NAS 管理应用'),
                    style: TextStyle(
                      fontSize: 13,
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              )),
          const SizedBox(height: 16),
          SynoCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(context.tr('集成的群晖服务'),
                    style: Theme.of(context).textTheme.titleMedium),
                const SizedBox(height: 12),
                _buildServiceRow(
                    context, 'File Station', context.tr('文件管理与传输')),
                _buildServiceRow(
                    context, 'Download Station', context.tr('下载任务管理')),
                _buildServiceRow(
                    context, 'Synology Photos', context.tr('照片与视频')),
                _buildServiceRow(context, 'Audio Station', context.tr('音乐')),
                _buildServiceRow(
                    context, 'System Info / Utilization', context.tr('系统监控')),
                _buildServiceRow(context, 'Package Center', context.tr('套件中心')),
                _buildServiceRow(context, 'Container Manager', 'Docker'),
                _buildServiceRow(context, 'Core Storage', context.tr('存储空间')),
              ],
            ),
          ),
          const SizedBox(height: 16),
          SynoCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(context.tr('技术栈'),
                    style: Theme.of(context).textTheme.titleMedium),
                const SizedBox(height: 12),
                Text(
                  'Flutter · flutter_bloc · dio · video_player\nAndroid · Web',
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
      padding: const EdgeInsets.symmetric(vertical: 9),
      child: Row(
        children: [
          GlassGlyph(
              switch (name) {
                'File Station' => CupertinoIcons.folder_fill,
                'Synology Photos' => CupertinoIcons.photo_fill,
                'Download Station' => CupertinoIcons.arrow_down_circle_fill,
                'Audio Station' => CupertinoIcons.music_note_2,
                'Package Center' => CupertinoIcons.cube_box_fill,
                'Container Manager' => Icons.layers_rounded,
                'Core Storage' => CupertinoIcons.layers_fill,
                _ => CupertinoIcons.gauge
              },
              const Color(0xff147fee),
              size: 30),
          const SizedBox(width: 8),
          Expanded(child: Text(name, style: const TextStyle(fontSize: 14))),
          const SizedBox(width: 8),
          Flexible(
              child: Text(
            desc,
            textAlign: TextAlign.end,
            style: TextStyle(
              fontSize: 12,
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
          )),
        ],
      ),
    );
  }
}
