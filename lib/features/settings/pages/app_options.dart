import '../../../shared/widgets/glass.dart';
import 'package:flutter/cupertino.dart' show CupertinoIcons, CupertinoSwitch;
import '../../../app/l10n.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:local_auth/local_auth.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../../core/auth/repositories/login_history_repository.dart';
import '../../../core/crypto/crypto_service.dart';
import '../../../core/settings/preferences.dart';
import '../../../core/settings/alerts.dart';

Future<bool> verifyDevice() async {
  try {
    return await LocalAuthentication().authenticate(
        localizedReason: '验证身份以访问 NAS',
        options:
            const AuthenticationOptions(biometricOnly: true, stickyAuth: true));
  } catch (_) {
    return false;
  }
}

class DeviceGate extends StatefulWidget {
  final Widget child;
  const DeviceGate({super.key, required this.child});
  @override
  State<DeviceGate> createState() => _DeviceGateState();
}

class _DeviceGateState extends State<DeviceGate> {
  late bool locked = !kIsWeb && context.read<AppPreferences>().biometrics;
  bool pending = false;
  @override
  Widget build(BuildContext context) {
    if (!locked) return widget.child;
    return GlassScaffold(
        body: Center(
            child: GlassPanel(
                blur: true,
                padding: const EdgeInsets.all(24),
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  const NasMark(),
                  const SizedBox(height: 24),
                  FilledButton.icon(
                      icon: const Icon(Icons.fingerprint),
                      label: Text(context.tr('验证身份并解锁')),
                      onPressed: pending
                          ? null
                          : () async {
                              setState(() => pending = true);
                              final verified = await verifyDevice();
                              if (mounted) {
                                setState(() {
                                  locked = !verified;
                                  pending = false;
                                });
                              }
                            }),
                  TextButton(
                      onPressed: pending ? null : _reset,
                      child: Text(context.tr('清除本机账号并重新登录')))
                ]))));
  }

  Future<void> _reset() async {
    final confirmed = await showDialog<bool>(
        context: context,
        builder: (ctx) => GlassAlert(
                title: Text(context.tr('重新登录')),
                content: Text(context.tr('此操作将删除本机保存的所有账号、密码和会话，并关闭启动验证。')),
                actions: [
                  TextButton(
                      onPressed: () => Navigator.pop(ctx),
                      child: Text(context.tr('取消'))),
                  FilledButton(
                      onPressed: () => Navigator.pop(ctx, true),
                      child: Text(context.tr('确认清除')))
                ]));
    if (confirmed != true || !mounted) return;
    final settings = context.read<AppPreferences>();
    setState(() => pending = true);
    try {
      final prefs = await SharedPreferences.getInstance();
      await LoginHistoryRepository(prefs).clearHistory();
      for (final key in ['session_id', 'username', 'server']) {
        await prefs.remove(key);
      }
      await CryptoService.storage.delete(key: 'synology_session');
      await settings.toggle('biometrics', false);
      locked = false;
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(context.tr('无法清除本地数据，请重试'))));
      }
    } finally {
      if (mounted) setState(() => pending = false);
    }
  }
}

class AppOptions extends StatelessWidget {
  final bool notifications;
  const AppOptions({super.key, required this.notifications});
  @override
  Widget build(BuildContext context) {
    final settings = context.watch<AppPreferences>();
    return GlassScaffold(
        appBar: GlassBar(
            title:
                Text(notifications ? context.tr('通知设置') : context.tr('安全设置'))),
        body: ListView(padding: GlassLayout.page, children: [
          GlassPanel(
              child: Column(children: [
            if (notifications) ...[
              ListTile(
                  leading: const GlassGlyph(
                      CupertinoIcons.bell_fill, Color(0xffef415c)),
                  title: Text(context.tr('应用运行期间')),
                  subtitle: Text(context.tr('下载状态在打开下载页时更新，温度提醒依赖 NAS 监控权限。'))),
              const Divider(indent: 18, endIndent: 18),
              for (final (key, label) in [
                ('notifyDownload', context.tr('下载完成与失败')),
                ('notifyTemp', context.tr('NAS 温度过高'))
              ])
                _SwitchRow(
                    title: Text(label),
                    value: settings.enabled(key),
                    onChanged: (v) => settings.toggle(key, v)),
              if (kIsWeb || defaultTargetPlatform == TargetPlatform.android)
                _SwitchRow(
                    title: Text(context.tr(kIsWeb ? '浏览器通知' : '系统通知')),
                    subtitle: Text(context.tr('仅在应用运行时提醒，不含文件名。')),
                    value: settings.enabled('browserAlerts'),
                    onChanged: (v) async {
                      if (!v || await requestAlerts()) {
                        await settings.toggle('browserAlerts', v);
                      } else if (context.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                            content: Text(context.tr('未获得通知权限，请检查通知设置'))));
                      }
                    }),
            ] else ...[
              ListTile(
                  leading:
                      const GlassGlyph(CupertinoIcons.timer, Color(0xff007aff)),
                  title: Text(context.tr('闲置后自动退出')),
                  subtitle: Text(context.tr('退出当前会话，保留已记住的账号。'))),
              const Divider(indent: 18, endIndent: 18),
              for (final n in [0, 5, 15, 30, 60])
                ListTile(
                    selected: settings.idleMinutes == n,
                    selectedTileColor: Theme.of(context)
                        .colorScheme
                        .primary
                        .withValues(alpha: .08),
                    onTap: () => settings.setIdle(n),
                    title: Text(n == 0
                        ? context.tr('从不')
                        : context.english
                            ? '$n min'
                            : '$n 分钟'),
                    trailing: settings.idleMinutes == n
                        ? const Icon(CupertinoIcons.check_mark)
                        : null),
              const Divider(indent: 16),
              if (!kIsWeb)
                _SwitchRow(
                    title: Text(context.tr('启动时验证生物识别')),
                    value: settings.biometrics,
                    onChanged: (v) async {
                      if (await verifyDevice()) {
                        await settings.toggle('biometrics', v);
                      } else if (context.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                            content: Text(context.tr('验证失败或此设备不支持生物识别'))));
                      }
                    }),
              ListTile(
                  leading: const GlassGlyph(
                      CupertinoIcons.lock_shield_fill, Color(0xff19af70)),
                  title: Text(context.tr('登录保护')),
                  subtitle:
                      Text(context.tr('同一账号连续 5 次凭据验证失败后，本客户端将暂停尝试 1 分钟。'))),
            ],
          ]))
        ]));
  }
}

class _SwitchRow extends StatelessWidget {
  const _SwitchRow(
      {required this.title,
      this.subtitle,
      required this.value,
      required this.onChanged});
  final Widget title;
  final Widget? subtitle;
  final bool value;
  final ValueChanged<bool> onChanged;
  @override
  Widget build(BuildContext context) => MergeSemantics(
      child: ListTile(
          title: title,
          subtitle: subtitle,
          onTap: () => onChanged(!value),
          trailing: CupertinoSwitch(value: value, onChanged: onChanged)));
}
