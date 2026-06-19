import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../core/di/injection.dart';
import '../../../core/api/synology_api.dart';
import '../../../core/auth/bloc/auth_bloc.dart';

class DashboardPage extends StatefulWidget {
  const DashboardPage({super.key});

  @override
  State<DashboardPage> createState() => _DashboardPageState();
}

class _DashboardPageState extends State<DashboardPage> {
  final SynologyApi _api = getIt<SynologyApi>();
  
  Map<String, dynamic>? _systemInfo;
  Map<String, dynamic>? _utilization;
  Map<String, dynamic>? _storageInfo;
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  Future<void> _loadData() async {
    setState(() => _isLoading = true);
    
    try {
      final authBloc = getIt<AuthBloc>();
      final state = authBloc.state;
      
      if (state is _Authenticated) {
        // TODO: 获取 SID 并加载数据
        setState(() {
          _systemInfo = {'model': 'DS920+', 'version': '7.2'};
          _utilization = {'cpu': 45, 'memory': 65};
          _storageInfo = {'total': '8 TB', 'used': '4.8 TB', 'percent': 60};
          _isLoading = false;
        });
      }
    } catch (e) {
      setState(() => _isLoading = false);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('加载失败: $e')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Dashboard'),
        actions: [
          IconButton(
            icon: const Icon(Icons.notifications_outlined),
            onPressed: () {},
          ),
        ],
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: _loadData,
              child: SingleChildScrollView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // 欢迎信息
                    _buildWelcomeCard(),
                    const SizedBox(height: 16),
                    
                    // 系统状态卡片
                    Text(
                      '系统状态',
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                    const SizedBox(height: 12),
                    _buildStatusGrid(),
                    const SizedBox(height: 24),
                    
                    // 存储空间
                    Text(
                      '存储空间',
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                    const SizedBox(height: 12),
                    _buildStorageCard(),
                    const SizedBox(height: 24),
                    
                    // 快捷操作
                    Text(
                      '快捷操作',
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                    const SizedBox(height: 12),
                    _buildQuickActions(),
                  ],
                ),
              ),
            ),
    );
  }

  Widget _buildWelcomeCard() {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Row(
          children: [
            CircleAvatar(
              radius: 30,
              backgroundColor: Theme.of(context).colorScheme.primary,
              child: Text(
                'L',
                style: TextStyle(
                  fontSize: 24,
                  color: Theme.of(context).colorScheme.onPrimary,
                ),
              ),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '欢迎回来',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  const SizedBox(height: 4),
                  Text(
                    _systemInfo?['model'] ?? 'Synology NAS',
                    style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
            IconButton(
              icon: const Icon(Icons.refresh),
              onPressed: _loadData,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildStatusGrid() {
    return GridView.count(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      crossAxisCount: 2,
      mainAxisSpacing: 12,
      crossAxisSpacing: 12,
      childAspectRatio: 1.5,
      children: [
        _buildStatusCard(
          icon: Icons.memory,
          label: 'CPU',
          value: '${_utilization?['cpu'] ?? 0}%',
          color: Colors.blue,
          onTap: () => context.push('/performance?tab=cpu'),
        ),
        _buildStatusCard(
          icon: Icons.storage,
          label: '内存',
          value: '${_utilization?['memory'] ?? 0}%',
          color: Colors.green,
          onTap: () => context.push('/performance?tab=memory'),
        ),
        _buildStatusCard(
          icon: Icons.network_check,
          label: '网络',
          value: '125 MB/s',
          color: Colors.orange,
          onTap: () => context.push('/performance?tab=network'),
        ),
        _buildStatusCard(
          icon: Icons.thermostat,
          label: '温度',
          value: '42°C',
          color: Colors.red,
          onTap: () => context.push('/performance?tab=temp'),
        ),
      ],
    );
  }

  Widget _buildStatusCard({
    required IconData icon,
    required String label,
    required String value,
    required Color color,
    required VoidCallback onTap,
  }) {
    return Card(
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, color: color, size: 28),
              const SizedBox(height: 8),
              Text(
                value,
                style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                  fontWeight: FontWeight.bold,
                ),
              ),
              Text(
                label,
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildStorageCard() {
    final percent = _storageInfo?['percent'] ?? 0;
    
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  '${_storageInfo?['used'] ?? '0'} / ${_storageInfo?['total'] ?? '0'}',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                Text(
                  '$percent%',
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    color: Theme.of(context).colorScheme.primary,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            LinearProgressIndicator(
              value: percent / 100,
              minHeight: 8,
              borderRadius: BorderRadius.circular(4),
            ),
            const SizedBox(height: 12),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  '已使用 ${_storageInfo?['used'] ?? '0'}',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
                Text(
                  '可用 ${_storageInfo?['free'] ?? '0'}',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildQuickActions() {
    return GridView.count(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      crossAxisCount: 4,
      mainAxisSpacing: 16,
      crossAxisSpacing: 16,
      children: [
        _buildActionButton(
          icon: Icons.folder_outlined,
          label: '文件管理',
          onTap: () => context.go('/files'),
        ),
        _buildActionButton(
          icon: Icons.photo_library_outlined,
          label: '图库',
          onTap: () => context.go('/gallery'),
        ),
        _buildActionButton(
          icon: Icons.download_outlined,
          label: '下载',
          onTap: () => context.go('/downloads'),
        ),
        _buildActionButton(
          icon: Icons.settings_outlined,
          label: '设置',
          onTap: () => context.go('/profile'),
        ),
      ],
    );
  }

  Widget _buildActionButton({
    required IconData icon,
    required String label,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: Theme.of(context).colorScheme.primaryContainer,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(
              icon,
              color: Theme.of(context).colorScheme.primary,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            label,
            style: Theme.of(context).textTheme.bodySmall,
            textAlign: TextAlign.center,
          ),
        ],
      ),
    );
  }
}
