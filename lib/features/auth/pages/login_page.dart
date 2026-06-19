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
  final _usernameController = TextEditingController();
  final _passwordController = TextEditingController();
  bool _obscurePassword = true;
  bool _useHttps = false;
  bool _rememberPassword = false;
  String? _errorMessage;
  
  // OTP 相关状态
  bool _requiresOtp = false;
  String? _otpToken;
  final _otpController = TextEditingController();

  @override
  void dispose() {
    _serverController.dispose();
    _usernameController.dispose();
    _passwordController.dispose();
    _otpController.dispose();
    super.dispose();
  }

  void _handleLogin() {
    if (_formKey.currentState!.validate()) {
      final server = _serverController.text.trim();
      final protocol = _useHttps ? 'https' : 'http';
      final port = _useHttps ? '5001' : '5000';

      // 自动拼接地址：如果用户没有输入端口，则根据协议自动添加
      String fullServer;
      if (server.contains(':')) {
        // 用户已指定端口，直接使用
        fullServer = '$protocol://$server';
      } else if (server.contains('.')) {
        // IP 或域名，自动添加端口
        fullServer = '$protocol://$server:$port';
      } else {
        // QuickConnect ID，不加端口
        fullServer = '$protocol://$server';
      }

      context.read<AuthBloc>().add(
            AuthLoginRequested(
              server: fullServer,
              username: _usernameController.text.trim(),
              password: _passwordController.text,
            ),
          );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [
              Color(0xFFE3F2FD), // 淡蓝色
              Color(0xFFF5F7FA), // 浅灰色
            ],
          ),
        ),
        child: BlocListener<AuthBloc, AuthState>(
          listener: (context, state) {
            if (state is AuthError) {
              // 调试：打印错误到控制台
              debugPrint('[Login Error] ${state.message}');
              setState(() {
                _errorMessage = state.message;
              });
            } else if (state is AuthLoading) {
              // 清除之前的错误
              setState(() {
                _errorMessage = null;
              });
            } else if (state is AuthRequiresOtp) {
              // 需要 OTP 验证
              setState(() {
                _requiresOtp = true;
                _otpToken = state.token;
                _errorMessage = null;
              });
            }
          },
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

                    // 登录表单或 OTP 验证表单
                    if (_requiresOtp)
                      _buildOtpForm(context)
                    else
                      _buildLoginForm(context),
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
          width: 72,
          height: 72,
          decoration: BoxDecoration(
            color: const Color(0xFF0078D4),
            borderRadius: BorderRadius.circular(16),
          ),
          child: const Icon(
            Icons.cloud_outlined,
            size: 36,
            color: Colors.white,
          ),
        ),

        const SizedBox(height: 16),

        // 应用名称
        const Text(
          'My Synology',
          style: TextStyle(
            fontSize: 24,
            fontWeight: FontWeight.bold,
            color: Color(0xFF1A1A1A),
          ),
        ),

        const SizedBox(height: 8),

        // 副标题
        const Text(
          '构建属于你的数字家庭',
          style: TextStyle(
            fontSize: 14,
            color: Color(0xFF666666),
          ),
        ),
      ],
    );
  }

  Widget _buildLoginForm(BuildContext context) {
    return Container(
      constraints: const BoxConstraints(maxWidth: 360),
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.05),
            blurRadius: 10,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Form(
        key: _formKey,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // 服务器地址输入
            _buildServerField(context),

            const SizedBox(height: 16),

            // 账号输入
            _buildUsernameField(context),

            const SizedBox(height: 16),

            // 密码输入
            _buildPasswordField(context),

            const SizedBox(height: 8),

            // 记住密码
            _buildRememberRow(context),

            const SizedBox(height: 20),

            // HTTPS 安全访问（飞牛风格：左文字 + 右开关，独立 row）
            _buildProtocolSwitch(context),

            const SizedBox(height: 20),

            // 错误信息（持久显示，不会消失）
            if (_errorMessage != null) _buildErrorBanner(),

            // 登录按钮
            _buildLoginButton(context),
          ],
        ),
      ),
    );
  }

  /// 服务器地址输入框 — 支持 IP / 域名 / QuickConnect ID
  Widget _buildServerField(BuildContext context) {
    return TextFormField(
      controller: _serverController,
      keyboardType: TextInputType.url,
      textInputAction: TextInputAction.next,
      style: const TextStyle(
        color: Color(0xFF1A1A1A),  // 明确设置文字颜色为深色
      ),
      decoration: InputDecoration(
        hintText: 'IP / 域名 / QuickConnect ID（端口自动添加）',
        hintStyle: const TextStyle(color: Color(0xFFBBBBBB)),
        prefixIcon: const Icon(
          Icons.dns_outlined,
          color: Color(0xFF999999),
        ),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(8),
          borderSide: const BorderSide(color: Color(0xFFE0E0E0)),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(8),
          borderSide: const BorderSide(color: Color(0xFFE0E0E0)),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(8),
          borderSide: const BorderSide(color: Color(0xFF0078D4)),
        ),
        filled: true,
        fillColor: Colors.white,
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      ),
      validator: (value) {
        if (value == null || value.trim().isEmpty) {
          return '请输入服务器地址';
        }
        return null;
      },
    );
  }

  /// HTTPS 安全访问 — 飞牛风格：左对齐文字 + 右对齐 Switch
  Widget _buildProtocolSwitch(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        const Text(
          'HTTPS 安全访问',
          style: TextStyle(
            fontSize: 14,
            color: Color(0xFF666666),
          ),
        ),
        SizedBox(
          width: 44,
          height: 24,
          child: Switch(
            value: _useHttps,
            onChanged: (value) {
              setState(() {
                _useHttps = value;
              });
            },
            activeThumbColor: Colors.white,
            activeTrackColor: const Color(0xFF0078D4),
            inactiveThumbColor: Colors.white,
            inactiveTrackColor: const Color(0xFFD0D5DD),
            materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
          ),
        ),
      ],
    );
  }

  /// 记住密码（群晖登录页只保留记住密码，无忘记密码）
  Widget _buildRememberRow(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        SizedBox(
          width: 18,
          height: 18,
          child: Checkbox(
            value: _rememberPassword,
            onChanged: (value) {
              setState(() {
                _rememberPassword = value ?? false;
              });
            },
            activeColor: const Color(0xFF0078D4),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(3),
            ),
            materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
            visualDensity: VisualDensity.compact,
          ),
        ),
        const SizedBox(width: 6),
        const Text(
          '记住密码',
          style: TextStyle(
            fontSize: 13,
            color: Color(0xFF666666),
          ),
        ),
      ],
    );
  }

  /// 错误信息横幅 — 持久显示在登录表单内
  Widget _buildErrorBanner() {
    return Container(
      margin: const EdgeInsets.only(bottom: 16),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: const Color(0xFFFEE2E2), // 浅红色背景
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: const Color(0xFFEF4444).withOpacity(0.3)),
      ),
      child: Row(
        children: [
          const Icon(
            Icons.error_outline,
            size: 18,
            color: Color(0xFFEF4444),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              _errorMessage!,
              style: const TextStyle(
                fontSize: 13,
                color: Color(0xFF991B1B),
              ),
            ),
          ),
          // 关闭按钮
          GestureDetector(
            onTap: () {
              setState(() {
                _errorMessage = null;
              });
            },
            child: const Icon(
              Icons.close,
              size: 16,
              color: Color(0xFF991B1B),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildUsernameField(BuildContext context) {
    return TextFormField(
      controller: _usernameController,
      textInputAction: TextInputAction.next,
      style: const TextStyle(
        color: Color(0xFF1A1A1A),  // 明确设置文字颜色为深色
      ),
      decoration: InputDecoration(
        hintText: '账号',
        hintStyle: const TextStyle(color: Color(0xFFBBBBBB)),
        prefixIcon: const Icon(
          Icons.person_outline,
          color: Color(0xFF999999),
        ),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(8),
          borderSide: const BorderSide(color: Color(0xFFE0E0E0)),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(8),
          borderSide: const BorderSide(color: Color(0xFFE0E0E0)),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(8),
          borderSide: const BorderSide(color: Color(0xFF0078D4)),
        ),
        filled: true,
        fillColor: Colors.white,
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      ),
      validator: (value) {
        if (value == null || value.isEmpty) {
          return '请输入账号';
        }
        return null;
      },
    );
  }

  Widget _buildPasswordField(BuildContext context) {
    return TextFormField(
      controller: _passwordController,
      textInputAction: TextInputAction.done,
      onFieldSubmitted: (_) => _handleLogin(),
      style: const TextStyle(
        color: Color(0xFF1A1A1A),  // 明确设置文字颜色为深色
      ),
      decoration: InputDecoration(
        hintText: '密码',
        hintStyle: const TextStyle(color: Color(0xFFBBBBBB)),
        prefixIcon: const Icon(
          Icons.lock_outline,
          color: Color(0xFF999999),
        ),
        suffixIcon: IconButton(
          icon: Icon(
            _obscurePassword
                ? Icons.visibility_outlined
                : Icons.visibility_off_outlined,
            color: const Color(0xFF999999),
          ),
          onPressed: () {
            setState(() {
              _obscurePassword = !_obscurePassword;
            });
          },
        ),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(8),
          borderSide: const BorderSide(color: Color(0xFFE0E0E0)),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(8),
          borderSide: const BorderSide(color: Color(0xFFE0E0E0)),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(8),
          borderSide: const BorderSide(color: Color(0xFF0078D4)),
        ),
        filled: true,
        fillColor: Colors.white,
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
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

  Widget _buildLoginButton(BuildContext context) {
    return BlocBuilder<AuthBloc, AuthState>(
      builder: (context, state) {
        final isLoading = state is AuthLoading;
        return SizedBox(
          height: 44,
          child: ElevatedButton(
            onPressed: isLoading ? null : _handleLogin,
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFF0078D4),
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(8),
              ),
              elevation: 0,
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
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
          ),
        );
      },
    );
  }

  /// OTP 验证表单
  Widget _buildOtpForm(BuildContext context) {
    return Container(
      constraints: const BoxConstraints(maxWidth: 360),
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.05),
            blurRadius: 10,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Form(
        key: _formKey,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // 标题
            const Text(
              '双重验证',
              style: TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.bold,
                color: Color(0xFF1A1A1A),
              ),
              textAlign: TextAlign.center,
            ),

            const SizedBox(height: 8),

            // 说明文字
            const Text(
              '请输入验证器应用中的验证码',
              style: TextStyle(
                fontSize: 14,
                color: Color(0xFF666666),
              ),
              textAlign: TextAlign.center,
            ),

            const SizedBox(height: 24),

            // OTP 输入框
            _buildOtpField(context),

            const SizedBox(height: 16),

            // 错误信息
            if (_errorMessage != null) _buildErrorBanner(),

            const SizedBox(height: 24),

            // 验证按钮
            _buildVerifyButton(context),

            const SizedBox(height: 16),

            // 返回登录
            TextButton(
              onPressed: () {
                setState(() {
                  _requiresOtp = false;
                  _otpToken = null;
                  _otpController.clear();
                  _errorMessage = null;
                });
              },
              child: const Text(
                '返回登录',
                style: TextStyle(
                  fontSize: 14,
                  color: Color(0xFF0078D4),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// OTP 输入框
  Widget _buildOtpField(BuildContext context) {
    return TextFormField(
      controller: _otpController,
      keyboardType: TextInputType.number,
      textInputAction: TextInputAction.done,
      maxLength: 6,
      textAlign: TextAlign.center,
      style: const TextStyle(
        fontSize: 24,
        fontWeight: FontWeight.bold,
        letterSpacing: 8,
        color: Color(0xFF1A1A1A),  // 明确设置文字颜色为深色
      ),
      decoration: InputDecoration(
        hintText: '000000',
        hintStyle: TextStyle(
          color: Colors.grey[300],
          letterSpacing: 8,
        ),
        counterText: '',
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(8),
          borderSide: const BorderSide(color: Color(0xFFE0E0E0)),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(8),
          borderSide: const BorderSide(color: Color(0xFFE0E0E0)),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(8),
          borderSide: const BorderSide(color: Color(0xFF0078D4)),
        ),
        filled: true,
        fillColor: Colors.white,
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
      ),
      validator: (value) {
        if (value == null || value.length != 6) {
          return '请输入6位验证码';
        }
        return null;
      },
    );
  }

  /// 验证按钮
  Widget _buildVerifyButton(BuildContext context) {
    return BlocBuilder<AuthBloc, AuthState>(
      builder: (context, state) {
        final isLoading = state is AuthLoading;
        return SizedBox(
          height: 44,
          child: ElevatedButton(
            onPressed: isLoading ? null : _handleOtpVerify,
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFF0078D4),
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(8),
              ),
              elevation: 0,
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
                    '验证',
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
          ),
        );
      },
    );
  }

  /// 处理 OTP 验证
  void _handleOtpVerify() {
    if (_formKey.currentState!.validate()) {
      context.read<AuthBloc>().add(
            AuthOtpVerified(
              token: _otpToken!,
              otp: _otpController.text.trim(),
            ),
          );
    }
  }
}
