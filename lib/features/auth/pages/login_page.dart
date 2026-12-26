import '../../../shared/widgets/glass.dart';
import 'package:flutter/cupertino.dart'
    show CupertinoIcons, CupertinoButton, CupertinoSwitch;
import '../../../app/l10n.dart';
import 'package:flutter/foundation.dart' show kDebugMode, kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/api/nas_address.dart';
import '../../../core/auth/bloc/auth_bloc.dart';
import 'login_history_page.dart';
import 'otp_page.dart';

class LoginPage extends StatefulWidget {
  const LoginPage({super.key});

  @override
  State<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends State<LoginPage> {
  final _formKey = GlobalKey<FormState>();
  final _serverController = TextEditingController();
  final _tlsName = TextEditingController();
  bool _checking = false;
  bool _forceDirect = false;
  bool _customTls = false;
  ({bool success, String message})? _result;
  final _usernameController = TextEditingController();
  final _passwordController = TextEditingController();
  // FocusNode 用来支持 server → username → password 的 tab 切换
  final _serverFocus = FocusNode();
  final _usernameFocus = FocusNode();
  final _passwordFocus = FocusNode();
  bool _obscurePassword = true;
  bool _useHttps = true; // 默认启用 HTTPS 安全访问
  bool _rememberPassword = true; // 默认勾选记住密码

  @override
  void initState() {
    super.initState();
    if (kDebugMode) {
      _serverController.text = const String.fromEnvironment('DSM_DOMAIN');
      _usernameController.text = const String.fromEnvironment('DSM_USER');
      _passwordController.text = const String.fromEnvironment('DSM_PWD');
    }
  }

  @override
  void dispose() {
    _serverController.dispose();
    _tlsName.dispose();
    _usernameController.dispose();
    _passwordController.dispose();
    _serverFocus.dispose();
    _usernameFocus.dispose();
    _passwordFocus.dispose();
    super.dispose();
  }

  String get _raw => _serverController.text.trim();
  bool get _shortName =>
      NasAddress.isId(_raw) && _raw.toLowerCase() != 'localhost';
  bool get _quick =>
      NasAddress.quickId(_raw) != null || (_shortName && !_forceDirect);
  NasAddress _address() => NasAddress.parse(_raw,
      https: _useHttps,
      quick: _quick,
      tlsName: !_quick && _customTls && _useHttps ? _tlsName.text : '');
  String? _problem() {
    if (_raw.isEmpty) return context.tr('请输入服务器地址');
    if (!_quick && _customTls && _useHttps && _tlsName.text.trim().isEmpty) {
      return context.english
          ? 'Enter the hostname on the certificate'
          : '请填写 NAS 证书域名';
    }
    try {
      _address();
      return null;
    } on FormatException {
      return context.tr('请输入有效的 NAS 地址');
    }
  }

  void _changed(String value) {
    setState(() {
      _result = null;
      final scheme = Uri.tryParse(value.trim())?.scheme;
      if (scheme == 'https' || scheme == 'http') _useHttps = scheme == 'https';
      if (!_shortName) _forceDirect = false;
      if (value.trim().isEmpty) {
        _tlsName.clear();
        _customTls = false;
      }
    });
  }

  void _port(int port) {
    final url = NasAddress.parse(_raw, https: _useHttps, port: port).server;
    _serverController.text = url;
    _changed(url);
  }

  void _toggleHttps(bool value) {
    final prefix = RegExp(r'^https?://', caseSensitive: false);
    var raw = _raw.replaceFirst(prefix, value ? 'https://' : 'http://');
    // 切换协议时同步常用端口，保留显式填写的自定义端口和路径。
    final pairs = value ? {5000: 5001, 80: 443} : {5001: 5000, 443: 80};
    raw = raw.replaceFirstMapped(
        RegExp(r'^((?:https?://)?(?:\[[^\]]+\]|[^:/]+)):(\d+)(?=/|$)',
            caseSensitive: false),
        (match) => '${match[1]}:${pairs[int.tryParse(match[2]!)] ?? match[2]}');
    if (raw != _raw) _serverController.text = raw;
    setState(() {
      _useHttps = value;
      _result = null;
      if (!value) {
        _customTls = false;
        _tlsName.clear();
      }
    });
  }

  Future<void> _test() async {
    if (_checking) return;
    final issue = _problem();
    if (issue != null) {
      setState(() => _result = (success: false, message: issue));
      return;
    }
    FocusScope.of(context).unfocus();
    setState(() {
      _checking = true;
      _result = null;
    });
    final result = await context.read<AuthBloc>().probe(_address());
    if (mounted) {
      setState(() {
        _checking = false;
        _result = result;
      });
    }
  }

  Widget _connectionOptions() {
    final en = context.english;
    NasAddress? plan;
    try {
      plan = _address();
    } on FormatException {
      plan = null;
    }
    final scheme = _quick || _useHttps;
    final port = plan == null ? null : Uri.parse(plan.server).port;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      if (_shortName)
        Wrap(spacing: 8, children: [
          ChoiceChip(
              label: const Text('QuickConnect'),
              selected: !_forceDirect,
              onSelected: (_) => setState(() {
                    _forceDirect = false;
                    _result = null;
                  })),
          ChoiceChip(
              label: Text(en ? 'Direct host' : '直接连接主机名'),
              selected: _forceDirect,
              onSelected: (_) => setState(() {
                    _forceDirect = true;
                    _result = null;
                  })),
        ]),
      Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            if (!_quick && port != null)
              PopupMenuButton<int>(
                  tooltip: en ? 'Choose port' : '选择端口',
                  onSelected: _port,
                  itemBuilder: (_) => [
                        for (final n in scheme ? [5001, 443] : [5000, 80])
                          PopupMenuItem(value: n, child: Text('$n')),
                      ],
                  child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 10),
                      child: Row(mainAxisSize: MainAxisSize.min, children: [
                        Text(en ? 'Port $port' : '端口 $port'),
                        const Icon(CupertinoIcons.chevron_down, size: 18)
                      ])))
            else
              Text(_quick
                  ? 'QuickConnect · HTTPS'
                  : en
                      ? 'Address or ID'
                      : '域名、IP 或 ID'),
            TextButton.icon(
                onPressed: _checking ? null : _test,
                icon: _checking
                    ? const SizedBox.square(
                        dimension: 16,
                        child: CircularProgressIndicator(strokeWidth: 2))
                    : const Icon(CupertinoIcons.waveform_path_ecg, size: 18),
                label: Text(en ? 'Test connection' : '测试连接')),
          ]),
      if (!kIsWeb && !_quick && _useHttps && _raw.isNotEmpty) ...[
        InkWell(
            onTap: () => setState(() {
                  _customTls = !_customTls;
                  _result = null;
                }),
            child: Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Row(children: [
                  Icon(
                      _customTls
                          ? CupertinoIcons.chevron_up
                          : CupertinoIcons.chevron_down,
                      size: 19),
                  const SizedBox(width: 4),
                  Expanded(
                      child: Text(
                          en
                              ? 'LAN / Tailscale certificate name'
                              : '内网 / Tailscale 证书域名',
                          style: Theme.of(context).textTheme.bodyMedium))
                ]))),
        if (_customTls)
          TextField(
              controller: _tlsName,
              autocorrect: false,
              enableSuggestions: false,
              keyboardType: TextInputType.url,
              onChanged: (_) => setState(() => _result = null),
              decoration: InputDecoration(
                  labelText: en ? 'NAS certificate hostname' : 'NAS 证书域名',
                  hintText: 'nas.example.com',
                  helperText: en
                      ? 'Connect to the IP above and verify this name.'
                      : '连接上方地址，用此域名校验证书。',
                  border: const OutlineInputBorder())),
      ],
      if (plan != null && (_customTls || _quick))
        Text(plan.label, style: Theme.of(context).textTheme.bodySmall),
      if (_result != null)
        Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Semantics(
                liveRegion: true,
                child: Text(
                    _result!.success
                        ? (en ? 'DSM reachable · ' : 'DSM 连接成功 · ') +
                            _result!.message
                        : _result!.message,
                    style: TextStyle(
                        color: _result!.success
                            ? Theme.of(context).colorScheme.primary
                            : Theme.of(context).colorScheme.error)))),
    ]);
  }

  Widget _option(String label, bool value, ValueChanged<bool>? change) {
    return MergeSemantics(
        child: InkWell(
            borderRadius: BorderRadius.circular(16),
            onTap: change == null ? null : () => change(!value),
            child: SizedBox(
                height: 48,
                child: Row(children: [
                  Expanded(
                      child: FittedBox(
                          fit: BoxFit.scaleDown,
                          alignment: Alignment.centerLeft,
                          child: Text(label,
                              style: const TextStyle(
                                  fontWeight: FontWeight.w500)))),
                  const SizedBox(width: 3),
                  CupertinoSwitch(
                      value: value,
                      onChanged: change,
                      activeTrackColor: const Color(0xff169456)),
                ]))));
  }

  void _handleLogin() {
    if (_checking || !_formKey.currentState!.validate()) return;
    FocusManager.instance.primaryFocus?.unfocus();
    final address = _address();
    setState(() => _result = null);
    context.read<AuthBloc>().add(AuthLoginRequested(
          server: address.server,
          connectHost: address.connectHost,
          displayServer: address.label,
          username: _usernameController.text.trim(),
          password: _passwordController.text,
          rememberPassword: _rememberPassword,
        ));
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final state = context.watch<AuthBloc>().state;
    if (state is AuthRequiresOtp) return OtpPage(challenge: state);
    final isLoading = state is AuthLoading;
    return GlassScaffold(
      vivid: true,
      body: AbsorbPointer(
        absorbing: isLoading || _checking,
        child: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 26),
              keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 430),
                child: Form(
                  key: _formKey,
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const NasMark(size: 82),
                      const SizedBox(height: 16),
                      Text(
                        'My Synology NAS',
                        textAlign: TextAlign.center,
                        style: theme.textTheme.headlineMedium?.copyWith(
                          fontWeight: FontWeight.w700,
                          fontSize: 29,
                          letterSpacing: -.8,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        context.tr('登录到您的群晖 NAS'),
                        textAlign: TextAlign.center,
                        style: theme.textTheme.bodyLarge?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                      const SizedBox(height: 24),
                      GlassPanel(
                          blur: true,
                          radius: 32,
                          padding: const EdgeInsets.fromLTRB(18, 22, 18, 18),
                          child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                // 服务器地址
                                TextFormField(
                                  controller: _serverController,
                                  focusNode: _serverFocus,
                                  onChanged: _changed,
                                  autocorrect: false,
                                  enableSuggestions: false,
                                  keyboardType: TextInputType.url,
                                  decoration: InputDecoration(
                                    labelText: context.tr('服务器地址'),
                                    hintText: context.english
                                        ? 'Host:port, IPv6 or QuickConnect ID'
                                        : '域名:端口、IPv6 或 QuickConnect ID',
                                    prefixIcon:
                                        const Icon(CupertinoIcons.globe),
                                    border: OutlineInputBorder(
                                      borderRadius: BorderRadius.circular(18),
                                    ),
                                  ),
                                  textInputAction: TextInputAction.next,
                                  onFieldSubmitted: (_) {
                                    _usernameFocus.requestFocus();
                                  },
                                  validator: (_) => _problem(),
                                ),
                                _connectionOptions(),
                                const SizedBox(height: 12),
                                // 用户名
                                TextFormField(
                                  controller: _usernameController,
                                  autocorrect: false,
                                  enableSuggestions: false,
                                  focusNode: _usernameFocus,
                                  decoration: InputDecoration(
                                    labelText: context.tr('用户名'),
                                    prefixIcon:
                                        const Icon(CupertinoIcons.person),
                                    border: OutlineInputBorder(
                                      borderRadius: BorderRadius.circular(18),
                                    ),
                                  ),
                                  textInputAction: TextInputAction.next,
                                  onFieldSubmitted: (_) {
                                    _passwordFocus.requestFocus();
                                  },
                                  validator: (value) {
                                    if (value == null || value.trim().isEmpty) {
                                      return context.tr('请输入用户名');
                                    }
                                    return null;
                                  },
                                ),
                                const SizedBox(height: 16),

                                // 密码
                                TextFormField(
                                  controller: _passwordController,
                                  autocorrect: false,
                                  enableSuggestions: false,
                                  focusNode: _passwordFocus,
                                  obscureText: _obscurePassword,
                                  decoration: InputDecoration(
                                    labelText: context.tr('密码'),
                                    prefixIcon: const Icon(CupertinoIcons.lock),
                                    suffixIcon: IconButton(
                                      tooltip: _obscurePassword
                                          ? (context.english
                                              ? 'Show password'
                                              : '显示密码')
                                          : (context.english
                                              ? 'Hide password'
                                              : '隐藏密码'),
                                      icon: Icon(
                                        _obscurePassword
                                            ? CupertinoIcons.eye
                                            : CupertinoIcons.eye_slash,
                                      ),
                                      onPressed: () {
                                        setState(() {
                                          _obscurePassword = !_obscurePassword;
                                        });
                                      },
                                    ),
                                    border: OutlineInputBorder(
                                      borderRadius: BorderRadius.circular(18),
                                    ),
                                  ),
                                  textInputAction: TextInputAction.done,
                                  onFieldSubmitted: (_) => _handleLogin(),
                                  validator: (value) {
                                    if (value == null || value.isEmpty) {
                                      return context.tr('请输入密码');
                                    }
                                    return null;
                                  },
                                ),
                                const SizedBox(height: 10),

                                Row(children: [
                                  Expanded(
                                      child: _option(
                                          'HTTPS',
                                          _quick || _useHttps,
                                          _quick ? null : _toggleHttps)),
                                  const SizedBox(width: 16),
                                  Expanded(
                                      child: _option(
                                          context.tr('记住密码'),
                                          _rememberPassword,
                                          (v) => setState(
                                              () => _rememberPassword = v))),
                                ]),
                                const SizedBox(height: 12),
                                // 错误信息
                                if (state is AuthError &&
                                    _result == null &&
                                    !_checking) ...[
                                  Container(
                                    padding: const EdgeInsets.all(12),
                                    decoration: BoxDecoration(
                                      color: theme.colorScheme.errorContainer,
                                      borderRadius: BorderRadius.circular(16),
                                    ),
                                    child: Row(
                                      children: [
                                        Icon(
                                          CupertinoIcons.exclamationmark_circle,
                                          color: theme.colorScheme.error,
                                        ),
                                        const SizedBox(width: 8),
                                        Expanded(
                                          child: Text(
                                            state.message,
                                            style: TextStyle(
                                              color: theme.colorScheme.error,
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  const SizedBox(height: 16),
                                ],

                                DecoratedBox(
                                    decoration: BoxDecoration(
                                        borderRadius: BorderRadius.circular(32),
                                        gradient: const LinearGradient(
                                            begin: Alignment.topCenter,
                                            end: Alignment.bottomCenter,
                                            colors: [
                                              Color(0xff409eff),
                                              Color(0xff0573ee),
                                              Color(0xff0058da)
                                            ]),
                                        border:
                                            Border.all(color: Colors.white54),
                                        boxShadow: const [
                                          BoxShadow(
                                              color: Color(0x430050d8),
                                              offset: Offset(0, 6),
                                              blurRadius: 15)
                                        ]),
                                    child: FilledButton(
                                      onPressed: isLoading || _checking
                                          ? null
                                          : _handleLogin,
                                      style: FilledButton.styleFrom(
                                        backgroundColor: Colors.transparent,
                                        padding: const EdgeInsets.symmetric(
                                            vertical: 16),
                                        shape: const StadiumBorder(),
                                      ),
                                      child: isLoading
                                          ? const SizedBox(
                                              height: 20,
                                              width: 20,
                                              child: CircularProgressIndicator(
                                                strokeWidth: 2,
                                                color: Colors.white,
                                              ),
                                            )
                                          : Text(context.tr('登录'),
                                              style: const TextStyle(
                                                  fontSize: 17,
                                                  fontWeight: FontWeight.w600)),
                                    )),
                              ])),
                      const SizedBox(height: 10),
                      Center(
                          child: CupertinoButton(
                        onPressed: () {
                          Navigator.of(context).push(
                            MaterialPageRoute(
                              builder: (_) => const LoginHistoryPage(),
                            ),
                          );
                        },
                        child: Row(mainAxisSize: MainAxisSize.min, children: [
                          const Icon(CupertinoIcons.clock, size: 18),
                          const SizedBox(width: 7),
                          Text(context.tr('历史账号'),
                              style: const TextStyle(
                                  fontWeight: FontWeight.w600, fontSize: 15))
                        ]),
                      )),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
