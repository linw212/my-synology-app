import '../widgets/nas_trust_prompt.dart';
import 'package:flutter/cupertino.dart' show CupertinoIcons, CupertinoSwitch;
import 'package:flutter/foundation.dart' show kDebugMode, kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../app/l10n.dart';
import '../../../core/api/lan_discovery.dart';
import '../../../core/api/nas_address.dart';
import '../../../core/auth/bloc/auth_bloc.dart';
import '../../../core/settings/preferences.dart';
import '../../../core/theme/bloc/theme_bloc.dart';
import '../../../shared/widgets/glass.dart';
import '../widgets/auth_chrome.dart';
import 'login_history_page.dart';
import 'otp_page.dart';

class LoginPage extends StatefulWidget {
  final LanDiscoveryScanner? lanScanner;
  final bool? lanDiscoverySupported;

  const LoginPage({
    super.key,
    this.lanScanner,
    this.lanDiscoverySupported,
  });

  @override
  State<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends State<LoginPage> {
  final _formKey = GlobalKey<FormState>();
  final _serverController = TextEditingController();
  final _tlsName = TextEditingController();
  final _usernameController = TextEditingController();
  final _passwordController = TextEditingController();
  final _serverFocus = FocusNode();
  final _usernameFocus = FocusNode();
  final _passwordFocus = FocusNode();

  bool _checking = false;
  bool _forceDirect = false;
  bool _customTls = false;
  ({bool success, String message})? _result;
  bool _obscurePassword = true;
  bool _useHttps = true;
  bool _rememberPassword = true;

  @override
  void initState() {
    super.initState();
    for (final node in [_serverFocus, _usernameFocus, _passwordFocus]) {
      node.addListener(_onFocusChanged);
    }
    if (kDebugMode) {
      _serverController.text = const String.fromEnvironment('DSM_DOMAIN');
      _usernameController.text = const String.fromEnvironment('DSM_USER');
      _passwordController.text = const String.fromEnvironment('DSM_PWD');
    }
  }

  void _onFocusChanged() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    for (final node in [_serverFocus, _usernameFocus, _passwordFocus]) {
      node.removeListener(_onFocusChanged);
      node.dispose();
    }
    _serverController.dispose();
    _tlsName.dispose();
    _usernameController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  String get _raw => _serverController.text.trim();
  bool get _shortName =>
      NasAddress.isId(_raw) && _raw.toLowerCase() != 'localhost';
  bool get _quick =>
      NasAddress.quickId(_raw) != null || (_shortName && !_forceDirect);

  NasAddress _address() => NasAddress.parse(
        _raw,
        https: _useHttps,
        quick: _quick,
        tlsName: !_quick && _customTls && _useHttps ? _tlsName.text : '',
      );

  NasAddress? _tryAddress() {
    try {
      return _address();
    } on FormatException {
      return null;
    }
  }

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

  void _applyPort(int port) {
    if (_raw.isEmpty) return;
    try {
      final url = NasAddress.parse(_raw, https: _useHttps, port: port).server;
      _serverController.text = url;
      _changed(url);
    } on FormatException {
      // 地址暂不完整时忽略端口切换
    }
  }

  void _toggleHttps(bool value) {
    final prefix = RegExp(r'^https?://', caseSensitive: false);
    var raw = _raw.replaceFirst(prefix, value ? 'https://' : 'http://');
    final pairs = value ? {5000: 5001, 80: 443} : {5001: 5000, 443: 80};
    raw = raw.replaceFirstMapped(
      RegExp(r'^((?:https?://)?(?:\[[^\]]+\]|[^:/]+)):(\d+)(?=/|$)',
          caseSensitive: false),
      (match) => '${match[1]}:${pairs[int.tryParse(match[2]!)] ?? match[2]}',
    );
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
    final address = _address();
    final ok = await confirmNas(context, Uri.parse(address.server));
    if (!mounted) return;
    if (!ok || _tryAddress()?.label != address.label) {
      setState(() => _checking = false);
      return;
    }
    final result = await context.read<AuthBloc>().probe(address);
    if (mounted) {
      setState(() {
        _checking = false;
        _result = result;
      });
    }
  }

  Future<void> _openHistory() async {
    FocusScope.of(context).unfocus();
    await Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => const LoginHistoryPage()),
    );
  }

  Future<void> _openLanDiscovery() async {
    FocusScope.of(context).unfocus();
    final device = await showLanDiscoverySheet(
      context,
      preferHttps: _useHttps,
      scanner: widget.lanScanner,
      supportedOverride: widget.lanDiscoverySupported,
    );
    if (!mounted || device == null) return;
    final nextAddress = device.address(https: _useHttps);
    _serverController.text = nextAddress;
    _changed(nextAddress);
    _usernameFocus.requestFocus();
  }

  Future<void> _openConnectionOptions() async {
    FocusScope.of(context).unfocus();
    await showAuthGlassSheet<void>(
      context: context,
      title: (sheetCtx) => sheetCtx.tr('连接选项'),
      trailing: Builder(
        builder: (sheetCtx) => TextButton(
          onPressed: () => Navigator.of(sheetCtx).pop(),
          child: Text(sheetCtx.tr('完成')),
        ),
      ),
      builder: (sheetCtx) => StatefulBuilder(
        builder: (ctx, setSheetState) {
          void sync(VoidCallback update) {
            update();
            if (mounted) setState(() {});
            setSheetState(() {});
          }

          final dark = isNight(ctx);
          final primary = AuthPalette.primary(dark);
          final en = ctx.english;
          final plan = _tryAddress();
          final effectiveHttps = _quick || _useHttps;
          final currentPort = plan == null
              ? (effectiveHttps ? 5001 : 5000)
              : Uri.parse(plan.server).port;
          final ports = effectiveHttps ? const [5001, 443] : const [5000, 80];

          Widget pill(String label, bool selected, VoidCallback onTap) {
            return Semantics(
              button: true,
              selected: selected,
              child: Material(
                color: selected ? primary : AuthPalette.inputFill(dark),
                borderRadius: BorderRadius.circular(12),
                clipBehavior: Clip.antiAlias,
                child: InkWell(
                  onTap: onTap,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 15,
                      vertical: 10,
                    ),
                    child: Text(
                      label,
                      style: TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w600,
                        color: selected
                            ? Colors.white
                            : Theme.of(ctx).colorScheme.onSurfaceVariant,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  ),
                ),
              ),
            );
          }

          return Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (_shortName) ...[
                Text(
                  ctx.tr('短名称解析方式'),
                  style: Theme.of(ctx).textTheme.bodySmall?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    pill(
                      'QuickConnect',
                      !_forceDirect,
                      () => sync(() {
                        _forceDirect = false;
                        _result = null;
                      }),
                    ),
                    pill(
                      en ? 'Direct host' : '直接连接主机名',
                      _forceDirect,
                      () => sync(() {
                        _forceDirect = true;
                        _result = null;
                      }),
                    ),
                  ],
                ),
                const SizedBox(height: 18),
              ],
              if (!_quick) ...[
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        ctx.tr('常用端口'),
                        style: Theme.of(ctx).textTheme.bodySmall?.copyWith(
                              fontWeight: FontWeight.w600,
                            ),
                      ),
                    ),
                    Text(
                      effectiveHttps ? 'HTTPS' : 'HTTP',
                      style: Theme.of(ctx).textTheme.bodySmall?.copyWith(
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final port in ports)
                      pill(
                        '$port',
                        currentPort == port,
                        () => sync(() => _applyPort(port)),
                      ),
                  ],
                ),
                const SizedBox(height: 18),
              ],
              if (!kIsWeb && !_quick && _useHttps && _raw.isNotEmpty) ...[
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        en
                            ? 'LAN / Tailscale certificate name'
                            : '内网 / Tailscale 证书域名',
                        style: Theme.of(ctx).textTheme.bodyMedium?.copyWith(
                              fontWeight: FontWeight.w500,
                            ),
                      ),
                    ),
                    CupertinoSwitch(
                      value: _customTls,
                      activeTrackColor: primary,
                      onChanged: (value) => sync(() {
                        _customTls = value;
                        _result = null;
                        if (!value) _tlsName.clear();
                      }),
                    ),
                  ],
                ),
                if (_customTls) ...[
                  const SizedBox(height: 10),
                  TextField(
                    controller: _tlsName,
                    autocorrect: false,
                    enableSuggestions: false,
                    keyboardType: TextInputType.url,
                    onChanged: (_) => sync(() => _result = null),
                    decoration: authInputDecoration(
                      ctx,
                      labelText: en ? 'NAS certificate hostname' : 'NAS 证书域名',
                      hintText: 'nas.example.com',
                      helperText: en
                          ? 'Connect to the IP above and verify this name.'
                          : '连接上方地址，用此域名校验证书。',
                    ),
                  ),
                ],
                const SizedBox(height: 12),
              ],
              if (!kIsWeb &&
                  !_quick &&
                  plan != null &&
                  plan.connectHost == null &&
                  _useHttps)
                NasTrustOptions(uri: Uri.parse(plan.server)),
              if (plan != null)
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Text(
                    plan.label,
                    style: Theme.of(ctx).textTheme.bodySmall?.copyWith(
                      color: AuthPalette.hint(dark),
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                ),
            ],
          );
        },
      ),
    );
  }

  ThemeBloc? _maybeThemeBloc(BuildContext context) {
    try {
      return context.read<ThemeBloc>();
    } catch (_) {
      return null;
    }
  }

  AppPreferences? _maybePreferences(BuildContext context) {
    try {
      return context.read<AppPreferences>();
    } catch (_) {
      return null;
    }
  }

  Future<void> _openAppearance() async {
    final themeBloc = _maybeThemeBloc(context);
    final prefs = _maybePreferences(context);
    if (themeBloc == null && prefs == null) return;
    FocusScope.of(context).unfocus();
    await showAuthGlassSheet<void>(
      context: context,
      title: (sheetCtx) => sheetCtx.tr('外观与语言'),
      trailing: Builder(
        builder: (sheetCtx) => TextButton(
          onPressed: () => Navigator.of(sheetCtx).pop(),
          child: Text(sheetCtx.tr('完成')),
        ),
      ),
      builder: (sheetCtx) => StatefulBuilder(
        builder: (ctx, setSheetState) {
          final dark = isNight(ctx);
          final primary = AuthPalette.primary(dark);
          final currentMode = themeBloc?.state.themeMode ?? ThemeMode.system;
          final currentLang = prefs?.language ?? 'zh';

          Widget choice(String label, bool selected, VoidCallback onTap) =>
              Material(
                color: selected ? primary : AuthPalette.inputFill(dark),
                borderRadius: BorderRadius.circular(12),
                clipBehavior: Clip.antiAlias,
                child: InkWell(
                  onTap: onTap,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 15,
                      vertical: 10,
                    ),
                    child: Text(
                      label,
                      style: TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w600,
                        color: selected
                            ? Colors.white
                            : Theme.of(ctx).colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                ),
              );

          return Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (themeBloc != null) ...[
                Text(
                  ctx.tr('主题外观'),
                  style: Theme.of(ctx).textTheme.bodySmall?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    choice(
                      ctx.tr('跟随系统'),
                      currentMode == ThemeMode.system,
                      () {
                        themeBloc.add(const ThemeChanged(ThemeMode.system));
                        setSheetState(() {});
                      },
                    ),
                    choice(
                      ctx.tr('浅色'),
                      currentMode == ThemeMode.light,
                      () {
                        themeBloc.add(const ThemeChanged(ThemeMode.light));
                        setSheetState(() {});
                      },
                    ),
                    choice(
                      ctx.tr('深色'),
                      currentMode == ThemeMode.dark,
                      () {
                        themeBloc.add(const ThemeChanged(ThemeMode.dark));
                        setSheetState(() {});
                      },
                    ),
                  ],
                ),
                const SizedBox(height: 20),
              ],
              if (prefs != null) ...[
                Text(
                  ctx.tr('界面语言'),
                  style: Theme.of(ctx).textTheme.bodySmall?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    choice(
                      '简体中文',
                      currentLang == 'zh',
                      () {
                        prefs.setLanguage('zh');
                        setSheetState(() {});
                      },
                    ),
                    choice(
                      'English',
                      currentLang == 'en',
                      () {
                        prefs.setLanguage('en');
                        setSheetState(() {});
                      },
                    ),
                  ],
                ),
              ],
            ],
          );
        },
      ),
    );
  }

  Future<void> _handleLogin() async {
    if (_checking || !_formKey.currentState!.validate()) return;
    FocusManager.instance.primaryFocus?.unfocus();
    final address = _address();
    setState(() {
      _result = null;
      _checking = true;
    });
    final ok = await confirmNas(context, Uri.parse(address.server));
    if (!mounted) return;
    setState(() => _checking = false);
    if (!ok || _tryAddress()?.label != address.label) return;
    context.read<AuthBloc>().add(AuthLoginRequested(
          server: address.server,
          connectHost: address.connectHost,
          displayServer: address.label,
          username: _usernameController.text.trim(),
          password: _passwordController.text,
          rememberPassword: _rememberPassword,
        ));
  }

  Widget _buildNoticeBanner(
    BuildContext context, {
    required bool isError,
    required bool isLoading,
    required String message,
    bool showRetry = false,
  }) {
    final dark = isNight(context);
    final theme = Theme.of(context);
    final bg = isLoading
        ? AuthPalette.primary(dark).withValues(alpha: dark ? .18 : .1)
        : isError
            ? AuthPalette.errorBg(dark)
            : AuthPalette.okBg(dark);
    final fg = isLoading
        ? (dark ? const Color(0xff7bb8ff) : AuthPalette.primary(dark))
        : isError
            ? theme.colorScheme.error
            : AuthPalette.okInk(dark);

    return Semantics(
      liveRegion: true,
      child: Container(
        margin: const EdgeInsets.only(bottom: 14),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(14),
        ),
        child: Row(
          children: [
            if (isLoading)
              SizedBox.square(
                dimension: 15,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: fg,
                ),
              )
            else
              Icon(
                isError
                    ? CupertinoIcons.exclamationmark_circle
                    : CupertinoIcons.checkmark_circle,
                size: 18,
                color: fg,
              ),
            const SizedBox(width: 9),
            Expanded(
              child: Text(
                message,
                style: TextStyle(color: fg, fontSize: 13, height: 1.38),
              ),
            ),
            if (showRetry)
              TextButton(
                onPressed: () =>
                    context.read<AuthBloc>().add(const AuthStarted()),
                style: TextButton.styleFrom(
                  foregroundColor: fg,
                  minimumSize: const Size(44, 34),
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                ),
                child: Text(context.tr('重试连接')),
              ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final dark = isNight(context);
    final state = context.watch<AuthBloc>().state;
    if (state is AuthRequiresOtp) return OtpPage(challenge: state);

    final isLoading = state is AuthLoading;
    final showConnecting =
        state is AuthLoading && (state.restoring || state.target != null);
    final plan = _tryAddress();
    final currentPort = plan == null ? null : Uri.parse(plan.server).port;
    final hasAppearance =
        _maybeThemeBloc(context) != null || _maybePreferences(context) != null;
    final en = context.english;

    final formView = AuthMistScaffold(
      body: AbsorbPointer(
        absorbing: isLoading || _checking,
        child: SafeArea(
          child: LayoutBuilder(
            builder: (context, constraints) => SingleChildScrollView(
              keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
              padding: const EdgeInsets.fromLTRB(26, 8, 26, 20),
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  minHeight: constraints.maxHeight > 28
                      ? constraints.maxHeight - 28
                      : 0,
                ),
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 400),
                    child: Form(
                      key: _formKey,
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              if (hasAppearance)
                                Align(
                                  alignment: Alignment.centerRight,
                                  child: AuthGlassCircleButton(
                                    icon: CupertinoIcons.gear,
                                    tooltip: context.tr('外观与语言'),
                                    onPressed: _openAppearance,
                                  ),
                                )
                              else
                                const SizedBox(height: 16),
                              const SizedBox(height: 18),
                              const AuthGlassHalo(child: NasMark(size: 68)),
                              const SizedBox(height: 16),
                              Text(
                                'My Synology NAS',
                                textAlign: TextAlign.center,
                                style: theme.textTheme.titleLarge?.copyWith(
                                  fontSize: 23,
                                  fontWeight: FontWeight.w700,
                                  letterSpacing: -0.4,
                                ),
                              ),
                              const SizedBox(height: 36),
                              TextFormField(
                                controller: _serverController,
                                focusNode: _serverFocus,
                                onChanged: _changed,
                                autocorrect: false,
                                enableSuggestions: false,
                                keyboardType: TextInputType.url,
                                style: const TextStyle(
                                  fontSize: 15.5,
                                  fontFeatures: [FontFeature.tabularFigures()],
                                ),
                                decoration: authInputDecoration(
                                  context,
                                  hintText: en
                                      ? 'Host, IP or QuickConnect ID'
                                      : '域名、IP 或 QuickConnect ID',
                                  focused: _serverFocus.hasFocus,
                                ),
                                textInputAction: TextInputAction.next,
                                onFieldSubmitted: (_) =>
                                    _usernameFocus.requestFocus(),
                                validator: (_) => _problem(),
                              ),
                              if (_shortName) ...[
                                const SizedBox(height: 10),
                                Wrap(
                                  alignment: WrapAlignment.spaceBetween,
                                  crossAxisAlignment: WrapCrossAlignment.center,
                                  spacing: 8,
                                  runSpacing: 6,
                                  children: [
                                    GlassPanel(
                                      blur: true,
                                      radius: 99,
                                      onTap: _openConnectionOptions,
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 11,
                                        vertical: 5,
                                      ),
                                      child: Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          Container(
                                            width: 6,
                                            height: 6,
                                            decoration: BoxDecoration(
                                              shape: BoxShape.circle,
                                              color: AuthPalette.primary(dark),
                                            ),
                                          ),
                                          const SizedBox(width: 6),
                                          Text(
                                            _quick
                                                ? 'QuickConnect · HTTPS'
                                                : (en
                                                    ? 'Direct host'
                                                    : '直接连接主机名'),
                                            style: TextStyle(
                                              fontSize: 12,
                                              fontWeight: FontWeight.w600,
                                              color: dark
                                                  ? const Color(0xff7bb8ff)
                                                  : AuthPalette.primary(dark),
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                    TextButton(
                                      onPressed: () => setState(() {
                                        _forceDirect = !_forceDirect;
                                        _result = null;
                                      }),
                                      style: TextButton.styleFrom(
                                        minimumSize: const Size(44, 34),
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 6,
                                        ),
                                        textStyle: const TextStyle(
                                          fontSize: 12.5,
                                          fontWeight: FontWeight.w500,
                                        ),
                                      ),
                                      child: Text(
                                        _quick
                                            ? (en ? 'Direct host' : '直接连接主机名')
                                            : context.tr('使用 QuickConnect'),
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                              const SizedBox(height: 12),
                              TextFormField(
                                controller: _usernameController,
                                focusNode: _usernameFocus,
                                autocorrect: false,
                                enableSuggestions: false,
                                style: const TextStyle(fontSize: 15.5),
                                decoration: authInputDecoration(
                                  context,
                                  hintText: context.tr('用户名'),
                                  focused: _usernameFocus.hasFocus,
                                  suffixIcon: IconButton(
                                    tooltip: context.tr('历史账号'),
                                    icon: const Icon(
                                      CupertinoIcons.clock,
                                      size: 20,
                                    ),
                                    onPressed: _openHistory,
                                  ),
                                ),
                                textInputAction: TextInputAction.next,
                                onFieldSubmitted: (_) =>
                                    _passwordFocus.requestFocus(),
                                validator: (value) {
                                  if (value == null || value.trim().isEmpty) {
                                    return context.tr('请输入用户名');
                                  }
                                  return null;
                                },
                              ),
                              const SizedBox(height: 12),
                              TextFormField(
                                controller: _passwordController,
                                focusNode: _passwordFocus,
                                autocorrect: false,
                                enableSuggestions: false,
                                obscureText: _obscurePassword,
                                style: const TextStyle(fontSize: 15.5),
                                decoration: authInputDecoration(
                                  context,
                                  hintText: context.tr('密码'),
                                  focused: _passwordFocus.hasFocus,
                                  suffixIcon: IconButton(
                                    tooltip: _obscurePassword
                                        ? (en ? 'Show password' : '显示密码')
                                        : (en ? 'Hide password' : '隐藏密码'),
                                    icon: Icon(
                                      _obscurePassword
                                          ? CupertinoIcons.eye_slash
                                          : CupertinoIcons.eye,
                                      size: 20,
                                    ),
                                    onPressed: () => setState(() =>
                                        _obscurePassword = !_obscurePassword),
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
                              Row(
                                children: [
                                  Flexible(
                                    child: AuthCircleCheckbox(
                                      value: _rememberPassword,
                                      label: context.tr('记住密码'),
                                      onChanged: (v) => setState(
                                        () => _rememberPassword = v,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  InkWell(
                                    borderRadius: BorderRadius.circular(12),
                                    onTap: _openConnectionOptions,
                                    child: ConstrainedBox(
                                      constraints:
                                          const BoxConstraints(minHeight: 44),
                                      child: Padding(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 4,
                                        ),
                                        child: Row(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            Text(
                                              !_quick && currentPort != null
                                                  ? '${context.tr('连接选项')} · ${en ? 'Port $currentPort' : '端口 $currentPort'}'
                                                  : context.tr('连接选项'),
                                              style: TextStyle(
                                                fontSize: 13.5,
                                                fontWeight: FontWeight.w500,
                                                color: theme.colorScheme
                                                    .onSurfaceVariant,
                                                fontFeatures: const [
                                                  FontFeature.tabularFigures(),
                                                ],
                                              ),
                                            ),
                                            if (_customTls &&
                                                !_quick &&
                                                _useHttps)
                                              Container(
                                                width: 6,
                                                height: 6,
                                                margin: const EdgeInsets.only(
                                                  left: 5,
                                                ),
                                                decoration: BoxDecoration(
                                                  shape: BoxShape.circle,
                                                  color: AuthPalette.primary(
                                                    dark,
                                                  ),
                                                ),
                                              ),
                                            const SizedBox(width: 3),
                                            Icon(
                                              CupertinoIcons.chevron_down,
                                              size: 13,
                                              color: theme
                                                  .colorScheme.onSurfaceVariant,
                                            ),
                                          ],
                                        ),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 16),
                              MergeSemantics(
                                child: InkWell(
                                  borderRadius: BorderRadius.circular(12),
                                  onTap: _quick
                                      ? null
                                      : () => _toggleHttps(!_useHttps),
                                  child: ConstrainedBox(
                                    constraints:
                                        const BoxConstraints(minHeight: 44),
                                    child: Row(
                                      children: [
                                        Expanded(
                                          child: Wrap(
                                            crossAxisAlignment:
                                                WrapCrossAlignment.center,
                                            spacing: 6,
                                            children: [
                                              Text(
                                                context.tr('HTTPS 安全访问'),
                                                style: TextStyle(
                                                  fontSize: 14,
                                                  fontWeight: FontWeight.w500,
                                                  color: theme.colorScheme
                                                      .onSurfaceVariant,
                                                ),
                                              ),
                                              if (_quick)
                                                Text(
                                                  context
                                                      .tr('QuickConnect 默认开启'),
                                                  style: TextStyle(
                                                    fontSize: 11.5,
                                                    color: AuthPalette.hint(
                                                      dark,
                                                    ),
                                                  ),
                                                ),
                                            ],
                                          ),
                                        ),
                                        CupertinoSwitch(
                                          value: _quick || _useHttps,
                                          activeTrackColor:
                                              AuthPalette.primary(dark),
                                          inactiveTrackColor:
                                              AuthPalette.switchOff(dark),
                                          onChanged:
                                              _quick ? null : _toggleHttps,
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                              const SizedBox(height: 14),
                              if (_checking)
                                _buildNoticeBanner(
                                  context,
                                  isError: false,
                                  isLoading: true,
                                  message: en
                                      ? 'Checking DSM reachability…'
                                      : '正在检测 DSM 连接…',
                                )
                              else if (_result != null)
                                _buildNoticeBanner(
                                  context,
                                  isError: !_result!.success,
                                  isLoading: false,
                                  message: _result!.success
                                      ? (en
                                              ? 'DSM reachable · '
                                              : 'DSM 连接成功 · ') +
                                          _result!.message
                                      : _result!.message,
                                )
                              else if (state is AuthError)
                                _buildNoticeBanner(
                                  context,
                                  isError: true,
                                  isLoading: false,
                                  message: state.canRetryRestore
                                      ? (en
                                          ? 'Cannot reach NAS. Your session is saved.'
                                          : '暂时无法连接 NAS，已保留登录状态。${state.message}')
                                      : state.message,
                                  showRetry: state.canRetryRestore,
                                ),
                              if (plan != null &&
                                  (_customTls || _quick) &&
                                  !_checking &&
                                  _result == null &&
                                  state is! AuthError)
                                Padding(
                                  padding: const EdgeInsets.only(bottom: 10),
                                  child: Text(
                                    plan.label,
                                    textAlign: TextAlign.center,
                                    style: theme.textTheme.bodySmall?.copyWith(
                                      color: AuthPalette.hint(dark),
                                      fontFeatures: const [
                                        FontFeature.tabularFigures(),
                                      ],
                                    ),
                                  ),
                                ),
                              SizedBox(
                                height: 52,
                                child: FilledButton(
                                  onPressed: isLoading || _checking
                                      ? null
                                      : _handleLogin,
                                  style: FilledButton.styleFrom(
                                    backgroundColor: AuthPalette.primary(dark),
                                    foregroundColor: Colors.white,
                                    elevation: 0,
                                    textStyle: const TextStyle(
                                      fontSize: 16.5,
                                      fontWeight: FontWeight.w600,
                                    ),
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(16),
                                    ),
                                  ),
                                  child: isLoading
                                      ? const SizedBox.square(
                                          dimension: 20,
                                          child: CircularProgressIndicator(
                                            strokeWidth: 2,
                                            color: Colors.white,
                                          ),
                                        )
                                      : Text(context.tr('登录')),
                                ),
                              ),
                            ],
                          ),
                          Padding(
                            padding: const EdgeInsets.only(top: 26, bottom: 4),
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Flexible(
                                  child: TextButton(
                                    onPressed: _openLanDiscovery,
                                    style: TextButton.styleFrom(
                                      foregroundColor:
                                          theme.colorScheme.onSurfaceVariant,
                                      textStyle: const TextStyle(
                                        fontSize: 13.5,
                                        fontWeight: FontWeight.w500,
                                      ),
                                    ),
                                    child: Text(
                                      context.tr('发现局域网内设备'),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                                ),
                                Container(
                                  width: 1,
                                  height: 12,
                                  margin: const EdgeInsets.symmetric(
                                    horizontal: 10,
                                  ),
                                  color: theme.dividerColor,
                                ),
                                Flexible(
                                  child: TextButton(
                                    onPressed: _checking ? null : _test,
                                    style: TextButton.styleFrom(
                                      foregroundColor:
                                          theme.colorScheme.onSurfaceVariant,
                                      textStyle: const TextStyle(
                                        fontSize: 13.5,
                                        fontWeight: FontWeight.w500,
                                      ),
                                    ),
                                    child: Text(
                                      en ? 'Test connection' : '测试连接',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );

    if (!showConnecting) return formView;
    return Stack(
      fit: StackFit.expand,
      children: [
        Visibility(
          visible: false,
          maintainState: true,
          child: formView,
        ),
        AuthConnectingScreen(
          username: state.username,
          target: state.target,
          subtitle:
              state.restoring ? context.tr('正在校验会话') : context.tr('正在登录 NAS'),
          onCancel: state.restoring
              ? () => context.read<AuthBloc>().add(const AuthLogoutRequested())
              : null,
        ),
      ],
    );
  }
}
