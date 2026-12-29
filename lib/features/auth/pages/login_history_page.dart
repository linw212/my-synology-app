import '../widgets/nas_trust_prompt.dart';
import '../../../shared/widgets/glass.dart';
import '../widgets/auth_chrome.dart';
import 'package:flutter/cupertino.dart' show CupertinoIcons;
import '../../../app/l10n.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../core/auth/bloc/auth_bloc.dart';
import '../../../core/auth/models/login_history.dart';
import '../../../core/auth/repositories/login_history_repository.dart';

class LoginHistoryPage extends StatefulWidget {
  const LoginHistoryPage({super.key});

  @override
  State<LoginHistoryPage> createState() => _LoginHistoryPageState();
}

class _LoginHistoryPageState extends State<LoginHistoryPage> {
  List<LoginHistory> _histories = [];
  bool _loading = true;
  bool _loggingIn = false; // 点击历史账号后的"登录中"状态
  LoginHistory? _connectingAccount;

  @override
  void initState() {
    super.initState();
    _loadHistory();
  }

  Future<void> _loadHistory() async {
    final prefs = await SharedPreferences.getInstance();
    final repo = LoginHistoryRepository(prefs);
    try {
      final histories = await repo.getHistory();
      if (mounted) setState(() => _histories = histories);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(context.tr('无法读取本地登录记录'))),
        );
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  final _selected = <LoginHistory>{};
  bool _selecting = false;
  void _notice(String message) {
    if (mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(message)));
    }
  }

  Future<void> _change(
      Future<void> Function(LoginHistoryRepository repo) update) async {
    try {
      final repo =
          LoginHistoryRepository(await SharedPreferences.getInstance());
      await update(repo);
      if (!mounted) return;
      setState(() {
        _selected.clear();
        _selecting = false;
      });
      await _loadHistory();
    } on FormatException catch (e) {
      _notice(e.message);
    } catch (_) {
      if (mounted) _notice(context.tr('无法更新登录记录，请检查本地存储'));
    }
  }

  Future<bool> _confirm(String title, String body) async =>
      await showDialog<bool>(
          context: context,
          builder: (ctx) => GlassAlert(
                  title: Text(title),
                  content: SingleChildScrollView(child: Text(body)),
                  actions: [
                    TextButton(
                        onPressed: () => Navigator.pop(ctx),
                        child: Text(context.tr('取消'))),
                    FilledButton(
                        onPressed: () => Navigator.pop(ctx, true),
                        child: Text(context.tr('确定'))),
                  ])) ??
      false;

  Future<String?> _input(String title, String hint,
      {String initial = '',
      bool password = false,
      bool multiline = false}) async {
    var value = initial;
    return showDialog<String>(
        context: context,
        builder: (ctx) => GlassAlert(
                title: Text(title),
                content: SingleChildScrollView(
                    child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                      Text(hint),
                      const SizedBox(height: 12),
                      TextFormField(
                          initialValue: initial,
                          autofocus: true,
                          obscureText: password,
                          autocorrect: false,
                          enableSuggestions: !password,
                          maxLines: multiline ? 5 : 1,
                          onChanged: (v) => value = v,
                          decoration: const InputDecoration(
                              border: OutlineInputBorder()))
                    ])),
                actions: [
                  TextButton(
                      onPressed: () => Navigator.pop(ctx),
                      child: Text(context.tr('取消'))),
                  FilledButton(
                      onPressed: () {
                        if (value.isNotEmpty) Navigator.pop(ctx, value);
                      },
                      child: Text(context.tr('确定'))),
                ]));
  }

  Future<void> _action(String action) async {
    switch (action) {
      case 'select':
        setState(() => _selecting = true);
        break;
      case 'export':
        if (!await _confirm(
            context.tr('导出账号'), context.tr('将服务器地址和用户名复制到剪贴板，不含密码和设备凭据。'))) {
          return;
        }
        try {
          await Clipboard.setData(ClipboardData(
              text: LoginHistoryRepository.exportAccounts(_histories)));
          if (mounted) _notice(context.tr('已复制账号列表'));
        } catch (_) {
          if (mounted) _notice(context.tr('无法写入剪贴板'));
        }
        break;
      case 'import':
        final raw = await _input(
            context.tr('导入账号'), context.tr('粘贴导出的 JSON，重复账号将自动跳过。'),
            multiline: true);
        if (raw == null || !mounted) return;
        try {
          final items = LoginHistoryRepository.parseAccounts(raw);
          if (await _confirm(context.tr('确认服务器地址'),
              items.map((h) => '${h.username} · ${h.server}').join('\n'))) {
            await _change((repo) async {
              final count = await repo.importAccounts(items);
              _notice('已导入 $count 条记录');
            });
          }
        } on FormatException {
          _notice('请检查 JSON 格式、地址和账号数量（最多 10 条）');
        }
        break;
      case 'clear':
        if (await _confirm(
            context.tr('清空所有历史记录'), context.tr('确定要清空所有登录历史吗？此操作不可撤销。'))) {
          await _change((repo) => repo.clearHistory());
        }
        break;
    }
  }

  Future<void> _remove(List<LoginHistory> items) async {
    if (await _confirm(
        context.tr('删除记录'), '确定删除选中的 ${items.length} 条记录及本机保存的凭据吗？')) {
      await _change((repo) => repo.removeMany(items));
    }
  }

  Future<void> _onTapHistory(LoginHistory history) async {
    if (_loggingIn) return;
    if (_selecting) {
      setState(() {
        if (!_selected.add(history)) _selected.remove(history);
      });
      return;
    }
    if (history.password.isEmpty) {
      final password = await _input(context.tr('请输入密码'),
          '${history.username} · ${history.server}\n登录成功后将保存此账号密码。',
          password: true);
      if (password == null || !mounted) return;
      history = history.copyWith(password: password);
    }
    setState(() {
      _loggingIn = true;
      _connectingAccount = history;
    });
    final ok = await confirmNas(context, Uri.parse(history.server));
    if (!mounted) return;
    if (!ok) {
      setState(() {
        _loggingIn = false;
        _connectingAccount = null;
      });
      return;
    }
    context.read<AuthBloc>().add(AuthHistoryRequested(history));
  }

  void _onAuthState(BuildContext context, AuthState state) {
    if (!_loggingIn) return;
    if (state is Authenticated || state is AuthRequiresOtp) {
      Navigator.of(context).pop();
    } else if (state is AuthError || state is Unauthenticated) {
      setState(() {
        _loggingIn = false;
        _connectingAccount = null;
      });
      if (state is AuthError) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(state.message)),
        );
      }
    }
  }

  Future<void> _edit(LoginHistory h) async {
    final server = await _input(
        context.tr('编辑服务器地址'), context.tr('更改地址会清除此记录的密码和设备信任。当前会话不受影响。'),
        initial: h.server);
    if (server != null) await _change((repo) => repo.editServer(h, server));
  }

  @override
  Widget build(BuildContext context) {
    final dark = isNight(context);
    final theme = Theme.of(context);
    final primary = AuthPalette.primary(dark);
    if (_loggingIn) {
      final account = _connectingAccount;
      final target = account == null
          ? ''
          : (Uri.tryParse(account.server)?.host.isNotEmpty == true
              ? Uri.parse(account.server).host
              : account.server);
      return BlocListener<AuthBloc, AuthState>(
        listener: _onAuthState,
        child: AuthConnectingScreen(
          username: account?.username,
          target: target,
          subtitle: context.tr('正在登录 NAS'),
        ),
      );
    }

    return BlocListener<AuthBloc, AuthState>(
        listener: _onAuthState,
        child: GlassScaffold(
            appBar: GlassBar(
                title: Text(_selecting
                    ? '已选择 ${_selected.length} 项'
                    : context.tr('历史登录')),
                actions: _selecting
                    ? [
                        TextButton(
                            onPressed: () => setState(() {
                                  _selecting = false;
                                  _selected.clear();
                                }),
                            child: Text(context.tr('取消'))),
                        IconButton(
                            tooltip: context.tr('删除'),
                            onPressed: _selected.isEmpty
                                ? null
                                : () => _remove(_selected.toList()),
                            icon: const Icon(CupertinoIcons.trash))
                      ]
                    : [
                        PopupMenuButton<String>(
                            icon: const Icon(CupertinoIcons.ellipsis),
                            onSelected: _action,
                            itemBuilder: (_) => [
                                  if (_histories.isNotEmpty)
                                    PopupMenuItem(
                                        value: 'select',
                                        child: Text(context.tr('批量删除'))),
                                  PopupMenuItem(
                                      value: 'import',
                                      child: Text(context.tr('导入账号'))),
                                  if (_histories.isNotEmpty)
                                    PopupMenuItem(
                                        value: 'export',
                                        child: Text(context.tr('导出账号'))),
                                  if (_histories.isNotEmpty)
                                    PopupMenuItem(
                                        value: 'clear',
                                        child: Text(context.tr('清空'))),
                                ])
                      ]),
            body: _loading
                ? const Center(child: CircularProgressIndicator())
                : _histories.isEmpty
                    ? const _EmptyState()
                    : ListView(
                        padding: GlassLayout.page,
                        children: [
                          for (final server
                              in _histories.map((h) => h.server).toSet()) ...[
                            Padding(
                              padding: const EdgeInsets.fromLTRB(4, 6, 4, 10),
                              child: Text(
                                server,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: theme.textTheme.bodySmall?.copyWith(
                                  fontWeight: FontWeight.w600,
                                  fontFeatures: const [
                                    FontFeature.tabularFigures(),
                                  ],
                                ),
                              ),
                            ),
                            for (final h
                                in _histories.where((h) => h.server == server))
                              GlassPanel(
                                margin: const EdgeInsets.only(bottom: 12),
                                radius: 18,
                                onTap: () => _onTapHistory(h),
                                padding: const EdgeInsets.fromLTRB(
                                  16,
                                  14,
                                  8,
                                  14,
                                ),
                                child: Row(
                                  children: [
                                    if (_selecting)
                                      Padding(
                                        padding:
                                            const EdgeInsets.only(right: 12),
                                        child: Container(
                                          width: 22,
                                          height: 22,
                                          decoration: BoxDecoration(
                                            shape: BoxShape.circle,
                                            color: _selected.contains(h)
                                                ? primary
                                                : Colors.transparent,
                                            border: Border.all(
                                              color: _selected.contains(h)
                                                  ? primary
                                                  : AuthPalette.hint(dark),
                                              width: 1.5,
                                            ),
                                          ),
                                          child: _selected.contains(h)
                                              ? const Icon(
                                                  CupertinoIcons.checkmark_alt,
                                                  size: 14,
                                                  color: Colors.white,
                                                )
                                              : null,
                                        ),
                                      )
                                    else
                                      Container(
                                        width: 44,
                                        height: 44,
                                        margin:
                                            const EdgeInsets.only(right: 14),
                                        decoration: BoxDecoration(
                                          shape: BoxShape.circle,
                                          color: AuthPalette.avatar(dark),
                                        ),
                                        alignment: Alignment.center,
                                        child: Text(
                                          h.username.isEmpty
                                              ? '?'
                                              : h.username.characters.first
                                                  .toUpperCase(),
                                          style: const TextStyle(
                                            color: Colors.white,
                                            fontSize: 18,
                                            fontWeight: FontWeight.w600,
                                          ),
                                        ),
                                      ),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            h.username,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: theme.textTheme.titleMedium
                                                ?.copyWith(
                                              fontSize: 16,
                                              fontWeight: FontWeight.w600,
                                            ),
                                          ),
                                          const SizedBox(height: 3),
                                          Text(
                                            [
                                              if (h.connectHost != null)
                                                h.connectHost!,
                                              h.password.isEmpty
                                                  ? context.tr('需要密码')
                                                  : h.isTrustedDevice
                                                      ? context.tr('已信任此设备')
                                                      : context.tr('已保存密码')
                                            ].join(' · '),
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: theme.textTheme.bodySmall
                                                ?.copyWith(
                                              color: AuthPalette.hint(dark),
                                              fontFeatures: const [
                                                FontFeature.tabularFigures(),
                                              ],
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                    if (!_selecting)
                                      PopupMenuButton<String>(
                                        icon: Icon(
                                          CupertinoIcons.ellipsis,
                                          size: 20,
                                          color: AuthPalette.hint(dark),
                                        ),
                                        onSelected: (value) => value == 'edit'
                                            ? _edit(h)
                                            : _remove([h]),
                                        itemBuilder: (_) => [
                                          PopupMenuItem(
                                            value: 'edit',
                                            child: Text(context.tr('编辑服务器地址')),
                                          ),
                                          PopupMenuItem(
                                            value: 'remove',
                                            child: Text(context.tr('删除')),
                                          ),
                                        ],
                                      ),
                                  ],
                                ),
                              ),
                            const SizedBox(height: 8),
                          ],
                        ],
                      )));
  }
}

class _EmptyState extends StatelessWidget {
  const _EmptyState();

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const GlassGlyph(CupertinoIcons.clock, Color(0xff007aff), size: 64),
          const SizedBox(height: 16),
          Text(
            context.tr('暂无登录历史'),
            style: Theme.of(context).textTheme.titleMedium,
          ),
          const SizedBox(height: 6),
          Text(
            context.tr('登录成功后会显示在这里'),
            style: Theme.of(context).textTheme.bodySmall,
          ),
        ],
      ),
    );
  }
}
