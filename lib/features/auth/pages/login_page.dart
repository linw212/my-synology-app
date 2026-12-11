import 'package:flutter/foundation.dart' show kDebugMode;
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';

import '../../../core/auth/bloc/auth_bloc.dart';
import 'login_history_page.dart';

class LoginPage extends StatefulWidget {
  const LoginPage({super.key});

  @override
  State<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends State<LoginPage> {
  final _formKey = GlobalKey<FormState>();
  final _serverController = TextEditingController();
  final _usernameController = TextEditingController();
  final _passwordController = TextEditingController();
  // FocusNode 用来支持 server → username → password 的 tab 切换
  final _serverFocus = FocusNode();
  final _usernameFocus = FocusNode();
  final _passwordFocus = FocusNode();
  bool _obscurePassword = true;
  bool _useHttps = true; // 默认启用 HTTPS 安全访问
  bool _rememberPassword = true; // 默认勾选记住密码
  String? _errorMessage;
  
  final _otpController = TextEditingController();

  @override
  void initState() {
    super.initState();
    _loadDebugCredentials();
  }

  /// 仅在调试模式下从环境变量加载调试账号
  void _loadDebugCredentials() {
    if (!kDebugMode || !dotenv.isInitialized) return;
    final domain = dotenv.env['DSM_DOMAIN'];
    final user = dotenv.env['DSM_USER'];
    final pwd = dotenv.env['DSM_PWD'];
    
    if (domain != null && domain.isNotEmpty) {
      _serverController.text = domain;
    }
    if (user != null && user.isNotEmpty) {
      _usernameController.text = user;
    }
    if (pwd != null && pwd.isNotEmpty) {
      _passwordController.text = pwd;
    }
  }

  @override
  void dispose() {
    _serverController.dispose();
    _usernameController.dispose();
    _passwordController.dispose();
    _otpController.dispose();
    _serverFocus.dispose();
    _usernameFocus.dispose();
    _passwordFocus.dispose();
    super.dispose();
  }

  void _handleLogin() {
    if (_formKey.currentState!.validate()) {
      final raw = _serverController.text.trim();
      final protocol = _useHttps ? 'https' : 'http';
      final port = _useHttps ? '5001' : '5000';

      // 自动拼接地址 + 识别 QuickConnect ID
      // - "192.168.1.12"           → IP，加端口
      // - "192.168.1.12:8080"      → IP:端口，直接用
      // - "nas.linw.site"          → 域名，加端口
      // - "linw5214"               → QuickConnect ID，补 .synology.me
      // - "linw5214.synology.me"   → QuickConnect 完整域名，加端口
      String fullServer;
      String displayServer = raw; // 用于展示的用户原始输入
      if (raw.startsWith('http://') || raw.startsWith('https://')) {
        final parsed = Uri.tryParse(raw);
        if (parsed != null && !parsed.hasPort) {
          final schemePort = parsed.scheme == 'https' ? '5001' : '5000';
          fullServer = '${parsed.scheme}://${parsed.host}:$schemePort';
        } else {
          fullServer = raw;
        }
      } else if (raw.contains(':')) {
        fullServer = '$protocol://$raw';
      } else if (raw.contains('.')) {
        // 域名形式（含 .synology.me 或其他域名）
        if (raw.endsWith('.synology.me')) {
          // QuickConnect 完整域名
          fullServer = '$protocol://$raw:$port';
        } else {
          // 其他域名 / IP
          fullServer = '$protocol://$raw:$port';
        }
      } else {
        // 纯 ID（如 linw5214）→ 补 .synology.me 当 QuickConnect 用
        fullServer = '$protocol://$raw.synology.me:$port';
        displayServer = '$raw.synology.me';
      }

      context.read<AuthBloc>().add(
            AuthLoginRequested(
              server: fullServer,
              displayServer: displayServer,
              username: _usernameController.text.trim(),
              password: _passwordController.text,
            ),
          );
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    
    return Scaffold(
      body: BlocListener<AuthBloc, AuthState>(
        listener: (context, state) {
          if (state is AuthError) {
            setState(() {
              _errorMessage = state.message;
            });
          }
        },
        child: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(24),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 400),
                child: Form(
                  key: _formKey,
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      // Logo
                      Icon(
                        Icons.cloud_outlined,
                        size: 80,
                        color: theme.colorScheme.primary,
                      ),
                      const SizedBox(height: 16),
                      Text(
                        'My Synology NAS',
                        textAlign: TextAlign.center,
                        style: theme.textTheme.headlineMedium?.copyWith(
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        '登录到您的群晖 NAS',
                        textAlign: TextAlign.center,
                        style: theme.textTheme.bodyLarge?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                      const SizedBox(height: 48),
                      
                      // 服务器地址
                      TextFormField(
                        controller: _serverController,
                        focusNode: _serverFocus,
                        decoration: InputDecoration(
                          labelText: '服务器地址',
                          hintText: '例: linw5214 或 192.168.1.100',
                          prefixIcon: const Icon(Icons.dns_outlined),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                        textInputAction: TextInputAction.next,
                        onFieldSubmitted: (_) {
                          _usernameFocus.requestFocus();
                        },
                        validator: (value) {
                          if (value == null || value.isEmpty) {
                            return '请输入服务器地址';
                          }
                          return null;
                        },
                      ),
                      const SizedBox(height: 16),
                      
                      // 用户名
                      TextFormField(
                        controller: _usernameController,
                        focusNode: _usernameFocus,
                        decoration: InputDecoration(
                          labelText: '用户名',
                          prefixIcon: const Icon(Icons.person_outline),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                        textInputAction: TextInputAction.next,
                        onFieldSubmitted: (_) {
                          _passwordFocus.requestFocus();
                        },
                        validator: (value) {
                          if (value == null || value.isEmpty) {
                            return '请输入用户名';
                          }
                          return null;
                        },
                      ),
                      const SizedBox(height: 16),
                      
                      // 密码
                      TextFormField(
                        controller: _passwordController,
                        focusNode: _passwordFocus,
                        obscureText: _obscurePassword,
                        decoration: InputDecoration(
                          labelText: '密码',
                          prefixIcon: const Icon(Icons.lock_outline),
                          suffixIcon: IconButton(
                            icon: Icon(
                              _obscurePassword
                                  ? Icons.visibility_outlined
                                  : Icons.visibility_off_outlined,
                            ),
                            onPressed: () {
                              setState(() {
                                _obscurePassword = !_obscurePassword;
                              });
                            },
                          ),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                        textInputAction: TextInputAction.done,
                        onFieldSubmitted: (_) => _handleLogin(),
                        validator: (value) {
                          if (value == null || value.isEmpty) {
                            return '请输入密码';
                          }
                          return null;
                        },
                      ),
                      const SizedBox(height: 16),
                      
                      // 选项
                      Row(
                        children: [
                          Expanded(
                            child: CheckboxListTile(
                              title: const Text('HTTPS'),
                              value: _useHttps,
                              onChanged: (value) {
                                setState(() {
                                  _useHttps = value ?? true;
                                });
                              },
                              controlAffinity: ListTileControlAffinity.leading,
                              contentPadding: EdgeInsets.zero,
                              dense: true,
                            ),
                          ),
                          Expanded(
                            child: CheckboxListTile(
                              title: const Text('记住密码'),
                              value: _rememberPassword,
                              onChanged: (value) {
                                setState(() {
                                  _rememberPassword = value ?? true;
                                });
                              },
                              controlAffinity: ListTileControlAffinity.leading,
                              contentPadding: EdgeInsets.zero,
                              dense: true,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      
                      // 错误信息
                      if (_errorMessage != null) ...[
                        Container(
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: theme.colorScheme.errorContainer,
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Row(
                            children: [
                              Icon(
                                Icons.error_outline,
                                color: theme.colorScheme.error,
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  _errorMessage!,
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
                      
                      // 登录按钮
                      BlocBuilder<AuthBloc, AuthState>(
                        builder: (context, state) {
                          final isLoading = state is AuthLoading;
                          return FilledButton(
                            onPressed: isLoading ? null : _handleLogin,
                            style: FilledButton.styleFrom(
                              padding: const EdgeInsets.symmetric(vertical: 16),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(12),
                              ),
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
                                : const Text('登录'),
                          );
                        },
                      ),
                      const SizedBox(height: 16),
                      
                      // 历史账号
                      TextButton(
                        onPressed: () {
                          Navigator.of(context).push(
                            MaterialPageRoute(
                              builder: (_) => const LoginHistoryPage(),
                            ),
                          );
                        },
                        child: const Text('历史账号'),
                      ),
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
