import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/auth/bloc/auth_bloc.dart';
import '../../../core/theme/bloc/theme_bloc.dart';

class SettingsPage extends StatelessWidget {
  const SettingsPage({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('我的'),
      ),
      body: ListView(
        children: [
          // 用户信息卡片
          _buildUserCard(context),
          const SizedBox(height: 16),
          
          // 系统设置
          _buildSection(
            context,
            title: '系统设置',
            children: [
              _buildSettingsTile(
                context,
                icon: Icons.storage,
                title: '存储管理',
                onTap: () {},
              ),
              _buildSettingsTile(
                context,
                icon: Icons.network_check,
                title: '网络设置',
                onTap: () {},
              ),
              _buildSettingsTile(
                context,
                icon: Icons.security,
                title: '安全设置',
                onTap: () {},
              ),
              _buildSettingsTile(
                context,
                icon: Icons.notifications,
                title: '通知设置',
                onTap: () {},
              ),
            ],
          ),
          
          // 应用设置
          _buildSection(
            context,
            title: '应用设置',
            children: [
              _buildThemeTile(context),
              _buildSettingsTile(
                context,
                icon: Icons.language,
                title: '语言',
                subtitle: '简体中文',
                onTap: () {},
              ),
              _buildSettingsTile(
                context,
                icon: Icons.info,
                title: '关于',
                onTap: () => _showAboutDialog(context),
              ),
            ],
          ),
          
          // 其他
          _buildSection(
            context,
            title: '其他',
            children: [
              _buildSettingsTile(
                context,
                icon: Icons.help,
                title: '帮助与反馈',
                onTap: () {},
              ),
              _buildSettingsTile(
                context,
                icon: Icons.description,
                title: '用户协议',
                onTap: () {},
              ),
              _buildSettingsTile(
                context,
                icon: Icons.privacy_tip,
                title: '隐私政策',
                onTap: () {},
              ),
            ],
          ),
          
          // 退出登录
          Padding(
            padding: const EdgeInsets.all(16),
            child: OutlinedButton(
              onPressed: () => _showLogoutDialog(context),
              style: OutlinedButton.styleFrom(
                foregroundColor: Colors.red,
                side: const BorderSide(color: Colors.red),
              ),
              child: const Text('退出登录'),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildUserCard(BuildContext context) {
    return Card(
      margin: const EdgeInsets.all(16),
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Row(
          children: [
            CircleAvatar(
              radius: 30,
              backgroundColor: Theme.of(context).colorScheme.primary,
              child: Text(
                'L',
                style: TextStyle(
                  fontSize: 24,
                  color: Theme.of(context).colorScheme.onPrimary,
                ),
              ),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'admin',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'http://192.168.1.100:5000',
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
            IconButton(
              icon: const Icon(Icons.edit),
              onPressed: () {},
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSection(
    BuildContext context, {
    required String title,
    required List<Widget> children,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
          child: Text(
            title,
            style: Theme.of(context).textTheme.titleSmall?.copyWith(
              color: Theme.of(context).colorScheme.primary,
            ),
          ),
        ),
        Card(
          margin: const EdgeInsets.symmetric(horizontal: 16),
          child: Column(
            children: children,
          ),
        ),
      ],
    );
  }

  Widget _buildSettingsTile(
    BuildContext context, {
    required IconData icon,
    required String title,
    String? subtitle,
    required VoidCallback onTap,
  }) {
    return ListTile(
      leading: Icon(icon),
      title: Text(title),
      subtitle: subtitle != null ? Text(subtitle) : null,
      trailing: const Icon(Icons.chevron_right),
      onTap: onTap,
    );
  }

  Widget _buildThemeTile(BuildContext context) {
    return BlocBuilder<ThemeBloc, ThemeState>(
      builder: (context, state) {
        String themeText;
        switch (state.themeMode) {
          case ThemeMode.system:
            themeText = '跟随系统';
            break;
          case ThemeMode.light:
            themeText = '浅色模式';
            break;
          case ThemeMode.dark:
            themeText = '深色模式';
            break;
        }

        return ListTile(
          leading: const Icon(Icons.palette),
          title: const Text('主题'),
          subtitle: Text(themeText),
          trailing: const Icon(Icons.chevron_right),
          onTap: () => _showThemeDialog(context),
        );
      },
    );
  }

  void _showThemeDialog(BuildContext context) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('选择主题'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            RadioListTile<ThemeMode>(
              title: const Text('跟随系统'),
              value: ThemeMode.system,
              groupValue: context.read<ThemeBloc>().state.themeMode,
              onChanged: (value) {
                context.read<ThemeBloc>().add(ThemeEvent.themeChanged(value!));
                Navigator.pop(context);
              },
            ),
            RadioListTile<ThemeMode>(
              title: const Text('浅色模式'),
              value: ThemeMode.light,
              groupValue: context.read<ThemeBloc>().state.themeMode,
              onChanged: (value) {
                context.read<ThemeBloc>().add(ThemeEvent.themeChanged(value!));
                Navigator.pop(context);
              },
            ),
            RadioListTile<ThemeMode>(
              title: const Text('深色模式'),
              value: ThemeMode.dark,
              groupValue: context.read<ThemeBloc>().state.themeMode,
              onChanged: (value) {
                context.read<ThemeBloc>().add(ThemeEvent.themeChanged(value!));
                Navigator.pop(context);
              },
            ),
          ],
        ),
      ),
    );
  }

  void _showAboutDialog(BuildContext context) {
    showAboutDialog(
      context: context,
      applicationName: 'My Synology NAS',
      applicationVersion: '1.0.0',
      applicationIcon: Icon(
        Icons.cloud,
        size: 48,
        color: Theme.of(context).colorScheme.primary,
      ),
      children: [
        const Text('跨平台群晖 NAS 管理应用'),
        const SizedBox(height: 16),
        const Text('支持 iOS、Android、Windows、macOS、Web'),
      ],
    );
  }

  void _showLogoutDialog(BuildContext context) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('退出登录'),
        content: const Text('确定要退出登录吗？'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () {
              context.read<AuthBloc>().add(const AuthEvent.logoutRequested());
              Navigator.pop(context);
            },
            style: FilledButton.styleFrom(
              backgroundColor: Colors.red,
            ),
            child: const Text('退出'),
          ),
        ],
      ),
    );
  }
}
