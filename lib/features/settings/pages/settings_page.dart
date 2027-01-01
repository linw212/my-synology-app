import '../../cinema/page.dart';
import '../../management_navigation.dart';
import '../../packages/pages/packages_page.dart';
import '../../dashboard/pages/dashboard_page.dart';
import '../../../shared/widgets/glass.dart';
import 'package:flutter/cupertino.dart' show CupertinoIcons;
import '../../../app/l10n.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/auth/bloc/auth_bloc.dart';
import '../../../core/system/bloc/system_bloc.dart';
import '../../../core/theme/bloc/theme_bloc.dart';
import '../../auth/pages/login_history_page.dart';
import 'about_page.dart';
import 'app_options.dart';
import '../../../core/settings/preferences.dart';
import '../../performance/pages/performance_page.dart';

part 'account_drawer.dart';

class SettingsPage extends StatelessWidget {
  const SettingsPage({super.key});

  @override
  Widget build(BuildContext context) {
    final prefs = context.watch<AppPreferences>();
    return SingleChildScrollView(
      primary: true,
      padding:
          EdgeInsets.only(bottom: MediaQuery.paddingOf(context).bottom + 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // 页面标题
          _buildPageTitle(context),

          // 用户信息卡片
          _buildUserCard(context),

          // 存储空间卡片
          _buildStorageCard(context),

          // 系统设置菜单
          _buildMenuSection(
            context,
            title: context.tr('系统设置'),
            items: [
              _MenuItemData(CupertinoIcons.archivebox_fill, context.tr('存储管理'),
                  description: context.tr('卷容量和磁盘负载'),
                  onTap: (ctx) => openPerformance(ctx, 'storage')),
              _MenuItemData(CupertinoIcons.film_fill, context.tr('影视库管理'),
                  description: context.tr('共享目录与媒体扫描'),
                  onTap: (context) => openCinema(context, manage: true)),
              _MenuItemData(CupertinoIcons.cube_box_fill, context.tr('套件中心'),
                  description: context.tr('套件目录与运行状态'), onTap: openPackages),
              _MenuItemData(Icons.sticky_note_2_rounded, context.tr('便签'),
                  description: context.tr('记事本、便签与待办'), onTap: openNotes),
              _MenuItemData(Icons.layers_rounded, 'Docker',
                  description: context.tr('容器、项目与资源用量'), onTap: openDocker),
              _MenuItemData(CupertinoIcons.wifi, context.tr('网络设置'),
                  description: context.tr('流量与网络接口'),
                  onTap: (ctx) => openPerformance(ctx, 'network')),
              _MenuItemData(CupertinoIcons.lock_fill, context.tr('安全设置'),
                  description: context.tr('自动退出与登录保护'),
                  onTap: (ctx) => _options(ctx, false)),
              _MenuItemData(CupertinoIcons.bell_fill, context.tr('通知设置'),
                  description: context.tr('下载与温度提醒'),
                  onTap: (ctx) => _options(ctx, true)),
            ],
          ),

          // 应用设置菜单
          _buildMenuSection(
            context,
            title: context.tr('应用设置'),
            items: [
              _MenuItemData(CupertinoIcons.paintbrush_fill, context.tr('主题'),
                  description: _getThemeText(context)),
              _MenuItemData(CupertinoIcons.globe, context.tr('语言'),
                  description: prefs.language == 'en' ? 'English' : '简体中文',
                  onTap: _language),
              _MenuItemData(
                CupertinoIcons.info_circle_fill,
                context.tr('关于'),
                description: AboutPage.versionLabel(context),
                onTap: _openAboutPage,
              ),
            ],
          ),

          // 账号管理菜单
          _buildMenuSection(
            context,
            title: context.tr('账号'),
            items: [
              _MenuItemData(
                CupertinoIcons.arrow_2_circlepath,
                context.tr('切换账号'),
                description: context.tr('选择其他已保存的账号登录'),
                onTap: _showSwitchAccount,
              ),
              _MenuItemData(
                CupertinoIcons.square_arrow_right,
                context.tr('退出登录'),
                description: context.tr('退出当前账号'),
                isDestructive: true,
                onTap: _showLogoutDialog,
              ),
            ],
          ),
        ],
      ),
    );
  }

  static void _options(BuildContext context, bool notifications) {
    Navigator.push(
        context,
        MaterialPageRoute(
            builder: (_) => AppOptions(notifications: notifications)));
  }

  void _language(BuildContext context) {
    final preferences = context.read<AppPreferences>();
    showModalBottomSheet(
        context: context,
        builder: (ctx) => SafeArea(
                child: Column(mainAxisSize: MainAxisSize.min, children: [
              for (final (code, name) in [('zh', '简体中文'), ('en', 'English')])
                ListTile(
                    title: Text(name),
                    trailing: preferences.language == code
                        ? const Icon(CupertinoIcons.check_mark)
                        : null,
                    onTap: () {
                      preferences.setLanguage(code);
                      Navigator.pop(ctx);
                    }),
            ])));
  }

  /// 切换账号：进入历史账号页面，点击其他账号即可登录
  static void _showSwitchAccount(BuildContext context) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => BlocProvider.value(
          value: context.read<AuthBloc>(),
          child: const LoginHistoryPage(),
        ),
      ),
    );
  }

  static void _openAboutPage(BuildContext context) {
    Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => const AboutPage()),
    );
  }

  String _getThemeText(BuildContext context) {
    final themeBloc = context.watch<ThemeBloc>();
    switch (themeBloc.state.themeMode) {
      case ThemeMode.system:
        return context.tr('跟随系统');
      case ThemeMode.light:
        return context.tr('浅色模式');
      case ThemeMode.dark:
        return context.tr('深色模式');
    }
  }

  Widget _buildPageTitle(BuildContext context) {
    return GlassHeading(context.tr('我的'), leading: const BackButton());
  }

  Widget _buildUserCard(BuildContext context) {
    final state = context.watch<AuthBloc>().state;
    final name =
        state is Authenticated ? state.user.username : context.tr('用户');
    return GlassPanel(
        blur: true,
        onTap: () => _showSwitchAccount(context),
        margin: const EdgeInsets.fromLTRB(18, 0, 18, 16),
        padding: GlassLayout.inset,
        child: Row(children: [
          CircleAvatar(
              radius: 28,
              backgroundColor: const Color(0xff2479e5),
              foregroundColor: Colors.white,
              child: Text(
                  name.isEmpty ? 'U' : name.characters.first.toUpperCase(),
                  style: const TextStyle(
                      fontSize: 24, fontWeight: FontWeight.w700))),
          const SizedBox(width: 14),
          Expanded(
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                Text(name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.titleLarge),
                if (state is Authenticated)
                  Padding(
                      padding: const EdgeInsets.only(top: 4),
                      child: Text(state.user.server,
                          style: Theme.of(context).textTheme.bodySmall,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis))
              ])),
          const Icon(CupertinoIcons.chevron_forward, size: 17)
        ]));
  }

  Widget _buildStorageCard(BuildContext context) {
    return BlocBuilder<SystemBloc, SystemState>(
        buildWhen: (a, b) =>
            a is! SystemLoaded || b is! SystemLoaded || a.storage != b.storage,
        builder: (context, state) {
          if (state is! SystemLoaded || state.storage?.isNotEmpty != true) {
            return const SizedBox.shrink();
          }
          return GlassPanel(
              margin: const EdgeInsets.fromLTRB(18, 0, 18, 4),
              padding: GlassLayout.inset,
              onTap: () => openPerformance(context, 'storage'),
              child: StorageSummary(state.storage!));
        });
  }

  Widget _buildMenuSection(BuildContext context,
      {required String title, required List<_MenuItemData> items}) {
    final colors = Theme.of(context).colorScheme;
    return Padding(
        padding: const EdgeInsets.fromLTRB(18, 22, 18, 0),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Padding(
              padding: const EdgeInsets.fromLTRB(12, 0, 0, 10),
              child: Text(title,
                  style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                      color: colors.onSurfaceVariant))),
          GlassPanel(
              child: Column(children: [
            for (final item in items) ...[
              if (item != items.first) const Divider(indent: 64),
              ListTile(
                  contentPadding:
                      const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                  onTap: () => (item.onTap ?? _showThemeDialog)(context),
                  leading: GlassGlyph(item.icon, _tint(item.icon), size: 36),
                  title: Text(item.label,
                      style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w500,
                          color: item.isDestructive
                              ? colors.error
                              : colors.onSurface)),
                  subtitle: item.description == null
                      ? null
                      : Text(item.description!,
                          style: TextStyle(
                              color: colors.onSurfaceVariant, fontSize: 13)),
                  trailing: Icon(CupertinoIcons.chevron_forward,
                      color: colors.onSurfaceVariant.withValues(alpha: .6),
                      size: 16))
            ]
          ]))
        ]));
  }

  Color _tint(IconData icon) {
    if (icon == CupertinoIcons.bell_fill ||
        icon == CupertinoIcons.square_arrow_right) {
      return const Color(0xffef3a4b);
    }
    if (icon == CupertinoIcons.lock_fill) return const Color(0xff18ab68);
    if (icon == CupertinoIcons.paintbrush_fill) return const Color(0xff8f54ef);
    if (icon == CupertinoIcons.globe) return const Color(0xff009daa);
    if (icon == CupertinoIcons.info_circle_fill) return const Color(0xff64748b);
    if (icon == CupertinoIcons.arrow_2_circlepath) {
      return const Color(0xfff28b18);
    }
    return const Color(0xff007aff);
  }

  static void _showLogoutDialog(BuildContext context) {
    showDialog(
      context: context,
      builder: (context) => GlassAlert(
        title: Text(context.tr('退出登录')),
        content: Text(context.tr('确定要退出登录吗？')),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(context.tr('取消')),
          ),
          TextButton(
            onPressed: () {
              Navigator.pop(context);
              context.read<AuthBloc>().add(const AuthLogoutRequested());
            },
            style: TextButton.styleFrom(
              foregroundColor: const Color(0xFFEF4444),
            ),
            child: Text(context.tr('退出')),
          ),
        ],
      ),
    );
  }

  static void _showThemeDialog(BuildContext context) {
    final bloc = context.read<ThemeBloc>();
    showModalBottomSheet(
        context: context,
        builder: (ctx) => SafeArea(
                child: Column(mainAxisSize: MainAxisSize.min, children: [
              Text(context.tr('选择主题'),
                  style: Theme.of(context).textTheme.titleMedium),
              for (final (mode, label, icon) in [
                (ThemeMode.system, '跟随系统', CupertinoIcons.circle_lefthalf_fill),
                (ThemeMode.light, '浅色模式', CupertinoIcons.sun_max),
                (ThemeMode.dark, '深色模式', CupertinoIcons.moon_fill)
              ])
                ListTile(
                    leading: Icon(icon),
                    title: Text(context.tr(label)),
                    trailing: bloc.state.themeMode == mode
                        ? const Icon(CupertinoIcons.check_mark)
                        : null,
                    onTap: () {
                      bloc.add(ThemeChanged(mode));
                      Navigator.pop(ctx);
                    })
            ])));
  }
}

class _MenuItemData {
  final IconData icon;
  final String label;
  final String? description;
  final bool isDestructive;
  final void Function(BuildContext)? onTap;

  _MenuItemData(
    this.icon,
    this.label, {
    this.description,
    this.isDestructive = false,
    this.onTap,
  });
}
