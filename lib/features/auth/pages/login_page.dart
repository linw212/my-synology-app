import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/auth/bloc/auth_bloc.dart';

class LoginPage extends StatefulWidget {
  const LoginPage({super.key});

  @override
  State<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends State<LoginPage> {
  final _formKey = GlobalKey<FormState>();
  final _serverController = TextEditingController();
  final _portController = TextEditingController();
  final _usernameController = TextEditingController();
  final _passwordController = TextEditingController();
  final _otpController = TextEditingController();
  bool _obscurePassword = true;
  bool _showOtp = false;
  bool _useHttps = false;
  bool _rememberServer = true;
  String _serverType = 'ip'; // ip, domain, quickconnect

  @override
  void initState() {
    super.initState();
    _portController.text = '5000';
  }

  @override
  void dispose() {
    _serverController.dispose();
    _portController.dispose();
    _usernameController.dispose();
    _passwordController.dispose();
    _otpController.dispose();
    super.dispose();
  }

  void _handleLogin() {
    if (_formKey.currentState!.validate()) {
      // 构建完整的服务器地址
      String server;
      if (_serverType == 'quickconnect') {
        server = 'https://${_serverController.text.trim()}.quickconnect.to';
      } else {
        final protocol = _useHttps ? 'https' : 'http';
        final port = _portController.text.trim();
        server = '$protocol://${_serverController.text.trim()}';
        if (port.isNotEmpty) {
          server += ':$port';
        }
      }
      
      context.read<AuthBloc>().add(
            AuthLoginRequested(
              server: server,
              username: _usernameController.text.trim(),
              password: _passwordController.text,
            ),
          );
    }
  }

  void _handleOtpVerify() {
    if (_otpController.text.isNotEmpty) {
      // TODO: 实现 OTP 验证
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('OTP 验证功能开发中')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: BlocListener<AuthBloc, AuthState>(
        listener: (context, state) {
          if (state is AuthError) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Text(state.message),
                backgroundColor: Theme.of(context).colorScheme.error,
              ),
            );
          } else if (state is AuthRequiresOtp) {
            setState(() {
              _showOtp = true;
            });
          }
        },
        child: Container(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [
                Theme.of(context).colorScheme.primary.withOpacity(0.1),
                Theme.of(context).colorScheme.surface,
              ],
            ),
          ),
          child: SafeArea(
            child: Center(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    // Logo 区域
                    _buildLogo(context),
                    
                    const SizedBox(height: 48),
                    
                    // 登录表单
                    _buildLoginForm(context),
                    
                    const SizedBox(height: 24),
                    
                    // 底部信息
                    _buildFooter(context),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildLogo(BuildContext context) {
    return Column(
      children: [
        // 群晖 Logo
        Container(
          width: 80,
          height: 80,
          decoration: BoxDecoration(
            color: Theme.of(context).colorScheme.primary,
            borderRadius: BorderRadius.circular(20),
            boxShadow: [
              BoxShadow(
                color: Theme.of(context).colorScheme.primary.withOpacity(0.3),
                blurRadius: 20,
                offset: const Offset(0, 8),
              ),
            ],
          ),
          child: const Icon(
            Icons.cloud_outlined,
            size: 40,
            color: Colors.white,
          ),
        ),
        
        const SizedBox(height: 16),
        
        // 应用名称
        Text(
          'My Synology NAS',
          style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                fontWeight: FontWeight.bold,
                color: Theme.of(context).colorScheme.onSurface,
              ),
        ),
        
        const SizedBox(height: 8),
        
        // 副标题
        Text(
          '连接到您的群晖 NAS',
          style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
        ),
      ],
    );
  }

  Widget _buildLoginForm(BuildContext context) {
    return Container(
      constraints: const BoxConstraints(maxWidth: 400),
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surface,
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.1),
            blurRadius: 20,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Form(
        key: _formKey,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // 标题
            Text(
              _showOtp ? 'OTP 验证' : '登录',
              style: Theme.of(context).textTheme.titleLarge?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
              textAlign: TextAlign.center,
            ),
            
            const SizedBox(height: 24),
            
            if (!_showOtp) ...[
              // 服务器类型选择
              _buildServerTypeSelector(context),
              
              const SizedBox(height: 16),
              
              // 服务器地址
              _buildServerField(context),
              
              if (_serverType != 'quickconnect') ...[
                const SizedBox(height: 12),
                
                // HTTP/HTTPS 开关和端口
                _buildProtocolAndPort(context),
              ],
              
              const SizedBox(height: 16),
              
              // 用户名
              _buildUsernameField(context),
              
              const SizedBox(height: 16),
              
              // 密码
              _buildPasswordField(context),
              
              const SizedBox(height: 8),
              
              // 记住服务器
              _buildRememberServer(context),
              
              const SizedBox(height: 24),
              
              // 登录按钮
              _buildLoginButton(context),
            ] else ...[
              // OTP 输入
              _buildOtpField(context),
              
              const SizedBox(height: 24),
              
              // 验证按钮
              _buildOtpButton(context),
              
              const SizedBox(height: 16),
              
              // 返回按钮
              TextButton(
                onPressed: () {
                  setState(() {
                    _showOtp = false;
                  });
                },
                child: const Text('返回登录'),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildServerTypeSelector(BuildContext context) {
    return Row(
      children: [
        _buildServerTypeChip(context, 'ip', 'IP 地址', Icons.language),
        const SizedBox(width: 8),
        _buildServerTypeChip(context, 'domain', '域名', Icons.link),
        const SizedBox(width: 8),
        _buildServerTypeChip(context, 'quickconnect', 'QuickConnect', Icons.cloud),
      ],
    );
  }

  Widget _buildServerTypeChip(BuildContext context, String type, String label, IconData icon) {
    final isSelected = _serverType == type;
    return Expanded(
      child: GestureDetector(
        onTap: () {
          setState(() {
            _serverType = type;
            if (type == 'quickconnect') {
              _portController.clear();
            } else {
              _portController.text = '5000';
            }
          });
        },
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 12),
          decoration: BoxDecoration(
            color: isSelected
                ? Theme.of(context).colorScheme.primary.withOpacity(0.1)
                : Theme.of(context).colorScheme.surfaceVariant.withOpacity(0.3),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: isSelected
                  ? Theme.of(context).colorScheme.primary
                  : Theme.of(context).colorScheme.outlineVariant,
            ),
          ),
          child: Column(
            children: [
              Icon(
                icon,
                size: 20,
                color: isSelected
                    ? Theme.of(context).colorScheme.primary
                    : Theme.of(context).colorScheme.onSurfaceVariant,
              ),
              const SizedBox(height: 4),
              Text(
                label,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: isSelected ? FontWeight.w600 : FontWeight.normal,
                  color: isSelected
                      ? Theme.of(context).colorScheme.primary
                      : Theme.of(context).colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildServerField(BuildContext context) {
    String hintText;
    switch (_serverType) {
      case 'ip':
        hintText = '192.168.1.100';
        break;
      case 'domain':
        hintText = 'nas.example.com';
        break;
      case 'quickconnect':
        hintText = 'my-nas';
        break;
      default:
        hintText = '192.168.1.100';
    }

    return TextFormField(
      controller: _serverController,
      decoration: InputDecoration(
        labelText: _serverType == 'quickconnect' ? 'QuickConnect ID' : '服务器地址',
        hintText: hintText,
        prefixIcon: Icon(
          _serverType == 'quickconnect' ? Icons.cloud_outlined : Icons.dns_outlined,
        ),
        suffixText: _serverType == 'quickconnect' ? '.quickconnect.to' : null,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
        ),
        filled: true,
        fillColor: Theme.of(context).colorScheme.surfaceVariant.withOpacity(0.3),
      ),
      keyboardType: _serverType == 'ip' ? TextInputType.url : TextInputType.text,
      validator: (value) {
        if (value == null || value.isEmpty) {
          return _serverType == 'quickconnect' 
              ? '请输入 QuickConnect ID' 
              : '请输入服务器地址';
        }
        return null;
      },
    );
  }

  Widget _buildProtocolAndPort(BuildContext context) {
    return Row(
      children: [
        // HTTP/HTTPS 开关
        GestureDetector(
          onTap: () {
            setState(() {
              _useHttps = !_useHttps;
              _portController.text = _useHttps ? '5001' : '5000';
            });
          },
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            decoration: BoxDecoration(
              color: _useHttps
                  ? Theme.of(context).colorScheme.primary.withOpacity(0.1)
                  : Theme.of(context).colorScheme.surfaceVariant.withOpacity(0.3),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: _useHttps
                    ? Theme.of(context).colorScheme.primary
                    : Theme.of(context).colorScheme.outlineVariant,
              ),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  _useHttps ? Icons.lock : Icons.lock_open,
                  size: 18,
                  color: _useHttps
                      ? Theme.of(context).colorScheme.primary
                      : Theme.of(context).colorScheme.onSurfaceVariant,
                ),
                const SizedBox(width: 8),
                Text(
                  _useHttps ? 'HTTPS' : 'HTTP',
                  style: TextStyle(
                    fontWeight: FontWeight.w600,
                    color: _useHttps
                        ? Theme.of(context).colorScheme.primary
                        : Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
        ),
        
        const SizedBox(width: 12),
        
        // 端口输入
        Expanded(
          child: TextFormField(
            controller: _portController,
            decoration: InputDecoration(
              labelText: '端口',
              hintText: '5000',
              prefixIcon: const Icon(Icons.numbers),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
              ),
              filled: true,
              fillColor: Theme.of(context).colorScheme.surfaceVariant.withOpacity(0.3),
            ),
            keyboardType: TextInputType.number,
          ),
        ),
      ],
    );
  }

  Widget _buildUsernameField(BuildContext context) {
    return TextFormField(
      controller: _usernameController,
      decoration: InputDecoration(
        labelText: '用户名',
        hintText: '输入您的用户名',
        prefixIcon: const Icon(Icons.person_outlined),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
        ),
        filled: true,
        fillColor: Theme.of(context).colorScheme.surfaceVariant.withOpacity(0.3),
      ),
      validator: (value) {
        if (value == null || value.isEmpty) {
          return '请输入用户名';
        }
        return null;
      },
    );
  }

  Widget _buildPasswordField(BuildContext context) {
    return TextFormField(
      controller: _passwordController,
      decoration: InputDecoration(
        labelText: '密码',
        hintText: '输入您的密码',
        prefixIcon: const Icon(Icons.lock_outlined),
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
        filled: true,
        fillColor: Theme.of(context).colorScheme.surfaceVariant.withOpacity(0.3),
      ),
      obscureText: _obscurePassword,
      validator: (value) {
        if (value == null || value.isEmpty) {
          return '请输入密码';
        }
        return null;
      },
    );
  }

  Widget _buildRememberServer(BuildContext context) {
    return Row(
      children: [
        Checkbox(
          value: _rememberServer,
          onChanged: (value) {
            setState(() {
              _rememberServer = value ?? true;
            });
          },
        ),
        Text(
          '记住服务器地址',
          style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
        ),
      ],
    );
  }

  Widget _buildLoginButton(BuildContext context) {
    return BlocBuilder<AuthBloc, AuthState>(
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
              : const Text(
                  '登录',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
                ),
        );
      },
    );
  }

  Widget _buildOtpField(BuildContext context) {
    return TextFormField(
      controller: _otpController,
      decoration: InputDecoration(
        labelText: 'OTP 验证码',
        hintText: '输入 6 位验证码',
        prefixIcon: const Icon(Icons.security_outlined),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
        ),
        filled: true,
        fillColor: Theme.of(context).colorScheme.surfaceVariant.withOpacity(0.3),
      ),
      keyboardType: TextInputType.number,
      maxLength: 6,
      textAlign: TextAlign.center,
      style: const TextStyle(
        fontSize: 24,
        fontWeight: FontWeight.bold,
        letterSpacing: 8,
      ),
    );
  }

  Widget _buildOtpButton(BuildContext context) {
    return FilledButton(
      onPressed: _handleOtpVerify,
      style: FilledButton.styleFrom(
        padding: const EdgeInsets.symmetric(vertical: 16),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
        ),
      ),
      child: const Text(
        '验证',
        style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
      ),
    );
  }

  Widget _buildFooter(BuildContext context) {
    return Column(
      children: [
        Text(
          'Synology DiskStation Manager',
          style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
        ),
        const SizedBox(height: 4),
        Text(
          'v7.2',
          style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
        ),
      ],
    );
  }
}
