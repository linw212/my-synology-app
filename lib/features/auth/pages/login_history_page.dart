import 'dart:async';

import 'package:flutter/material.dart';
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

  @override
  void initState() {
    super.initState();
    _loadHistory();
  }

  Future<void> _loadHistory() async {
    final prefs = await SharedPreferences.getInstance();
    final repo = LoginHistoryRepository(prefs);
    if (!mounted) return;
    setState(() {
      _histories = repo.getHistory();
      _loading = false;
    });
  }

  Future<void> _deleteHistory(LoginHistory history) async {
    final prefs = await SharedPreferences.getInstance();
    final repo = LoginHistoryRepository(prefs);
    await repo.removeHistory(history);
    if (!mounted) return;
    setState(() {
      _histories = repo.getHistory();
    });
  }

  Future<void> _clearAll() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        title: const Text('清空所有历史记录'),
        content: const Text('确定要清空所有登录历史吗？此操作不可撤销。'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('取消'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('清空', style: TextStyle(color: Color(0xFFEF4444))),
          ),
        ],
      ),
    );
    if (confirmed != true) return;

    final prefs = await SharedPreferences.getInstance();
    final repo = LoginHistoryRepository(prefs);
    await repo.clearHistory();
    if (!mounted) return;
    setState(() {
      _histories = [];
    });
  }

  /// 点击历史记录：直接登录
  void _onTapHistory(LoginHistory history) {
    setState(() => _loggingIn = true);

    // 监听登录结果
    final bloc = context.read<AuthBloc>();
    late final StreamSubscription<AuthState> sub;
    sub = bloc.stream.listen((state) {
      if (state is Authenticated || state is AuthRequiresOtp) {
        // 登录成功 / 走 OTP 流程 → 关掉历史页
        // （根 BlocBuilder 会接管 Authenticated 显示 MainShell）
        // （AuthRequiresOtp 会让 LoginPage 显示 OTP 输入框）
        sub.cancel();
        if (mounted) {
          // 延迟一点 pop，让根 BlocBuilder 先完成状态切换
          Future.microtask(() {
            if (mounted) {
              Navigator.of(context).pop();
            }
          });
        }
      } else if (state is AuthError) {
        sub.cancel();
        if (mounted) {
          setState(() => _loggingIn = false);
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('登录失败：${state.message}')),
          );
        }
      }
    });

    if (history.isTrustedDevice) {
      // 已信任设备 → 直接 device_token 登录（跳过 OTP）
      bloc.add(AuthLoginByDeviceRequested(history));
    } else {
      // 未信任设备 → 跳到普通登录
      bloc.add(AuthLoginRequested(
        server: history.server,
        username: history.username,
        password: history.password,
      ));
    }
  }

  /// 弹出操作菜单（删除/编辑等）
  void _showMoreMenu(LoginHistory history, Offset offset) async {
    final selected = await showMenu<String>(
      context: context,
      position: RelativeRect.fromLTRB(
        offset.dx,
        offset.dy,
        MediaQuery.of(context).size.width - offset.dx,
        0,
      ),
      items: const [
        PopupMenuItem<String>(
          value: 'delete',
          child: Row(
            children: [
              Icon(Icons.delete_outline, color: Color(0xFFEF4444), size: 18),
              SizedBox(width: 8),
              Text('删除', style: TextStyle(color: Color(0xFFEF4444))),
            ],
          ),
        ),
      ],
    );
    if (selected == 'delete') {
      await _deleteHistory(history);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF6F0EE), // 飞牛风格的浅米色背景
      appBar: AppBar(
        title: const Text(
          '历史登录',
          style: TextStyle(
            fontSize: 17,
            fontWeight: FontWeight.w600,
            color: Color(0xFF1A1A1A),
          ),
        ),
        centerTitle: true,
        backgroundColor: const Color(0xFFF6F0EE),
        elevation: 0,
        foregroundColor: const Color(0xFF1A1A1A),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back, color: Color(0xFF1A1A1A)),
          onPressed: () => Navigator.pop(context),
        ),
        actions: [
          if (_histories.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: TextButton(
                onPressed: _clearAll,
                child: const Text(
                  '清空',
                  style: TextStyle(
                    color: Color(0xFF666666),
                    fontSize: 14,
                  ),
                ),
              ),
            ),
        ],
      ),
      body: Stack(
        children: [
          _loading
              ? const Center(child: CircularProgressIndicator())
              : _histories.isEmpty
                  ? const _EmptyState()
                  : _buildHistoryList(),
          // 登录中蒙层（点击历史账号后）
          if (_loggingIn)
            Positioned.fill(
              child: AbsorbPointer(
                absorbing: true,
                child: Container(
                  color: Colors.white.withValues(alpha: 0.85),
                  child: const Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        CircularProgressIndicator(
                          valueColor: AlwaysStoppedAnimation<Color>(
                              Color(0xFF0078D4)),
                        ),
                        SizedBox(height: 16),
                        Text(
                          '登录中...',
                          style: TextStyle(
                            fontSize: 14,
                            color: Color(0xFF666666),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildHistoryList() {
    // 归一化 server：去掉协议头和端口
    // 这样 "https://x.com:5001" 和 "x.com" 会被分到同一组
    String normalize(String s) {
      var x = s;
      if (x.startsWith('https://')) x = x.substring(8);
      if (x.startsWith('http://')) x = x.substring(7);
      // 去掉端口
      final colonIdx = x.lastIndexOf(':');
      // 只有当冒号后面是数字时才是端口
      if (colonIdx > 0) {
        final tail = x.substring(colonIdx + 1);
        if (RegExp(r'^\d+$').hasMatch(tail)) {
          x = x.substring(0, colonIdx);
        }
      }
      return x;
    }

    // 按服务器分组（用归一化后的 server 作为 key）
    final grouped = <String, List<LoginHistory>>{};
    final normalizedMap = <String, String>{}; // 原 server → 归一化 server
    for (final h in _histories) {
      final norm = normalize(h.server);
      normalizedMap[h.server] = norm;
      grouped.putIfAbsent(norm, () => []).add(h);
    }

    // 保留服务器顺序（按首次出现顺序）
    final serverOrder = <String>[];
    for (final h in _histories) {
      final norm = normalizedMap[h.server]!;
      if (!serverOrder.contains(norm)) {
        serverOrder.add(norm);
      }
    }

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
      children: [
        for (final server in serverOrder) ...[
          // 容器：包含分组标题 + 卡片
          Container(
            margin: const EdgeInsets.only(bottom: 12),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // 服务器分组标题
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
                  child: Text(
                    server,
                    style: const TextStyle(
                      fontSize: 13,
                      color: Color(0xFF999999),
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ),
                for (var i = 0; i < grouped[server]!.length; i++) ...[
                  if (i > 0)
                    const Divider(
                      height: 1,
                      thickness: 0.5,
                      color: Color(0xFFEEEEEE),
                      indent: 68,
                    ),
                  _HistoryTile(
                    history: grouped[server]![i],
                    onTap: () => _onTapHistory(grouped[server]![i]),
                    onMore: (offset) =>
                        _showMoreMenu(grouped[server]![i], offset),
                  ),
                ],
              ],
            ),
          ),
        ],
      ],
    );
  }
}

class _HistoryTile extends StatelessWidget {
  final LoginHistory history;
  final VoidCallback onTap;
  final void Function(Offset) onMore;

  const _HistoryTile({
    required this.history,
    required this.onTap,
    required this.onMore,
  });

  String get _serverDisplay {
    // 去掉协议头和端口号，只保留 IP / 域名 / QuickConnect ID
    var s = history.server.trim();
    if (s.startsWith('https://')) s = s.substring(8);
    if (s.startsWith('http://')) s = s.substring(7);
    // 去掉端口（只在冒号后是纯数字时）
    final colonIdx = s.lastIndexOf(':');
    if (colonIdx > 0 && RegExp(r'^\d+$').hasMatch(s.substring(colonIdx + 1))) {
      s = s.substring(0, colonIdx);
    }
    return s;
  }

  /// 头像背景色：根据用户名 hash 选一个稳定颜色
  Color _avatarColor(String username) {
    const colors = [
      [Color(0xFF607D8B), Color(0xFF455A64)], // blue grey
      [Color(0xFF8D6E63), Color(0xFF5D4037)], // brown
      [Color(0xFF26A69A), Color(0xFF00897B)], // teal
      [Color(0xFF7E57C2), Color(0xFF5E35B1)], // purple
      [Color(0xFF42A5F5), Color(0xFF1976D2)], // blue
    ];
    final hash = username.codeUnits.fold<int>(0, (a, b) => a + b);
    final pair = colors[hash % colors.length];
    return pair[0]; // 取第一个色作为主色
  }

  @override
  Widget build(BuildContext context) {
    final initial = history.username.isNotEmpty
        ? history.username[0].toUpperCase()
        : '?';

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          child: Row(
            children: [
              // 头像：圆形 + 渐变色
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: _avatarColor(history.username),
                  shape: BoxShape.circle,
                ),
                child: Center(
                  child: Text(
                    initial,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 18,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 14),
              // 账号信息
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            history.username,
                            style: const TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w600,
                              color: Color(0xFF1A1A1A),
                            ),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        if (history.isTrustedDevice) ...[
                          const SizedBox(width: 6),
                          Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 5, vertical: 1),
                            decoration: BoxDecoration(
                              color: const Color(0xFF10B981).withValues(alpha: 0.1),
                              borderRadius: BorderRadius.circular(3),
                            ),
                            child: const Text(
                              '已信任',
                              style: TextStyle(
                                fontSize: 9,
                                color: Color(0xFF10B981),
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 2),
                    Text(
                      _serverDisplay,
                      style: const TextStyle(
                        fontSize: 12,
                        color: Color(0xFF999999),
                      ),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
              // 右侧三点菜单
              Builder(
                builder: (innerContext) {
                  return IconButton(
                    icon: const Icon(
                      Icons.more_horiz,
                      color: Color(0xFF999999),
                    ),
                    onPressed: () {
                      final box = innerContext.findRenderObject() as RenderBox?;
                      if (box == null) return;
                      final pos = box.localToGlobal(Offset.zero);
                      onMore(pos + const Offset(0, 40));
                    },
                    padding: EdgeInsets.zero,
                    constraints: const BoxConstraints(),
                  );
                },
              ),
            ],
          ),
        ),
      ),
    );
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
          Container(
            width: 80,
            height: 80,
            decoration: BoxDecoration(
              color: const Color(0xFFE3F2FD),
              borderRadius: BorderRadius.circular(40),
            ),
            child: const Icon(
              Icons.history,
              size: 36,
              color: Color(0xFF0078D4),
            ),
          ),
          const SizedBox(height: 16),
          const Text(
            '暂无登录历史',
            style: TextStyle(
              fontSize: 16,
              color: Color(0xFF666666),
              fontWeight: FontWeight.w500,
            ),
          ),
          const SizedBox(height: 6),
          const Text(
            '登录成功后会显示在这里',
            style: TextStyle(fontSize: 13, color: Color(0xFF999999)),
          ),
        ],
      ),
    );
  }
}
