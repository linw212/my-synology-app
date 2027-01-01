part of 'settings_page.dart';

class AccountDrawer extends StatelessWidget {
  const AccountDrawer({super.key, required this.onSettings});
  final VoidCallback onSettings;

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthBloc>().state;
    final user = auth is Authenticated ? auth.user : null;
    final name = user?.username ?? context.tr('用户');
    final theme = Theme.of(context);
    final dark = isNight(context);
    final scaffold = Scaffold.of(context);
    // Routes must use the shell's providers after the drawer is dismissed.
    void open(void Function(BuildContext) action) {
      scaffold.closeDrawer();
      action(scaffold.context);
    }

    Widget entry(
        IconData icon, String label, void Function(BuildContext) action,
        {bool destructive = false}) {
      final color = destructive ? theme.colorScheme.error : null;
      return ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 16),
        minLeadingWidth: 20,
        horizontalTitleGap: 12,
        leading: Icon(icon,
            size: 21, color: color ?? theme.colorScheme.onSurfaceVariant),
        title: Text(context.tr(label),
            style: theme.textTheme.titleSmall?.copyWith(color: color)),
        onTap: () => open(action),
      );
    }

    Widget group(List<Widget> rows) => Padding(
        padding: const EdgeInsets.only(bottom: 16),
        child: GlassPanel(radius: 16, child: Column(children: rows)));

    return Drawer(
        width: (MediaQuery.sizeOf(context).width * .83).clamp(0.0, 400.0),
        shape: const RoundedRectangleBorder(),
        elevation: 0,
        semanticLabel: context.tr('我的'),
        child: DecoratedBox(
            decoration: BoxDecoration(
                gradient: LinearGradient(
                    begin: Alignment.topRight,
                    end: Alignment.bottomRight,
                    colors: [
                  dark ? const Color(0xff202e43) : const Color(0xffdce9fb),
                  GlassLayout.background(dark)
                ],
                    stops: const [
                  0,
                  .42
                ])),
            child: SafeArea(
                child: SingleChildScrollView(
                    primary: false,
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
                    child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Align(
                              alignment: Alignment.centerRight,
                              child: FilledButton.tonalIcon(
                                  style: FilledButton.styleFrom(
                                      backgroundColor: GlassLayout.card(dark),
                                      foregroundColor:
                                          theme.colorScheme.onSurface),
                                  onPressed: () => open((_) => onSettings()),
                                  icon:
                                      const Icon(CupertinoIcons.gear, size: 18),
                                  label: Text(context.tr('设置')))),
                          Padding(
                              padding:
                                  const EdgeInsets.only(top: 12, bottom: 24),
                              child: Row(children: [
                                CircleAvatar(
                                    radius: 24,
                                    backgroundColor: const Color(0xff536985),
                                    foregroundColor: Colors.white,
                                    child: Text(
                                        name.isEmpty
                                            ? 'U'
                                            : name.characters.first
                                                .toUpperCase(),
                                        style: const TextStyle(
                                            fontSize: 21,
                                            fontWeight: FontWeight.w700))),
                                const SizedBox(width: 12),
                                Expanded(
                                    child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                      Text(name,
                                          style: theme.textTheme.titleLarge,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis),
                                      if (user != null)
                                        Text(user.server,
                                            style: theme.textTheme.bodySmall,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis),
                                      if (user?.isAdmin == true)
                                        Text(
                                            context.english
                                                ? 'Administrator'
                                                : '管理员',
                                            style: theme.textTheme.labelSmall)
                                    ]))
                              ])),
                          group([
                            entry(CupertinoIcons.paintbrush, '主题',
                                SettingsPage._showThemeDialog),
                            entry(CupertinoIcons.bell, '通知设置',
                                (ctx) => SettingsPage._options(ctx, true)),
                            entry(CupertinoIcons.lock, '安全设置',
                                (ctx) => SettingsPage._options(ctx, false)),
                          ]),
                          group([
                            entry(
                                CupertinoIcons.cube_box, '套件中心', openPackages),
                            entry(Icons.layers_rounded, 'Docker', openDocker),
                            entry(Icons.sticky_note_2_rounded, '便签', openNotes),
                            entry(CupertinoIcons.film, '影视库管理',
                                (ctx) => openCinema(ctx, manage: true)),
                            entry(CupertinoIcons.info_circle, '关于',
                                SettingsPage._openAboutPage),
                          ]),
                          group([
                            entry(CupertinoIcons.arrow_2_circlepath, '切换账号',
                                SettingsPage._showSwitchAccount),
                            entry(CupertinoIcons.square_arrow_right, '退出登录',
                                SettingsPage._showLogoutDialog,
                                destructive: true),
                          ])
                        ])))));
  }
}
