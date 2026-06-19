import 'package:flutter/material.dart';

class PerformancePage extends StatefulWidget {
  final String initialTab;

  const PerformancePage({super.key, this.initialTab = 'cpu'});

  @override
  State<PerformancePage> createState() => _PerformancePageState();
}

class _PerformancePageState extends State<PerformancePage> with SingleTickerProviderStateMixin {
  late TabController _tabController;

  @override
  void initState() {
    super.initState();
    final initialIndex = _getTabIndex(widget.initialTab);
    _tabController = TabController(length: 5, vsync: this, initialIndex: initialIndex);
  }

  int _getTabIndex(String tab) {
    switch (tab) {
      case 'cpu': return 0;
      case 'memory': return 1;
      case 'network': return 2;
      case 'temp': return 3;
      case 'disk': return 4;
      default: return 0;
    }
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('系统性能'),
        bottom: TabBar(
          controller: _tabController,
          isScrollable: true,
          tabs: const [
            Tab(text: 'CPU'),
            Tab(text: '内存'),
            Tab(text: '网络'),
            Tab(text: '温度'),
            Tab(text: '磁盘'),
          ],
        ),
      ),
      body: TabBarView(
        controller: _tabController,
        children: [
          _buildCpuTab(),
          _buildMemoryTab(),
          _buildNetworkTab(),
          _buildTemperatureTab(),
          _buildDiskTab(),
        ],
      ),
    );
  }

  Widget _buildCpuTab() {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // CPU 使用率
          _buildUsageCard(
            title: 'CPU 使用率',
            value: 45,
            unit: '%',
            color: Colors.blue,
            subtitle: 'Intel Celeron J4125 · 4核心 4线程 · 2.7 GHz',
          ),
          const SizedBox(height: 24),
          
          // 使用率曲线图
          Text(
            '使用率曲线图',
            style: Theme.of(context).textTheme.titleMedium,
          ),
          const SizedBox(height: 12),
          _buildChartPlaceholder(),
          const SizedBox(height: 24),
          
          // 各核心使用率
          Text(
            '各核心使用率',
            style: Theme.of(context).textTheme.titleMedium,
          ),
          const SizedBox(height: 12),
          _buildCoreUsageItem('CPU 1', 78),
          _buildCoreUsageItem('CPU 2', 42),
          _buildCoreUsageItem('CPU 3', 55),
          _buildCoreUsageItem('CPU 4', 30),
        ],
      ),
    );
  }

  Widget _buildMemoryTab() {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // 内存使用率
          _buildUsageCard(
            title: '内存使用率',
            value: 65,
            unit: '%',
            color: Colors.green,
            subtitle: '8.2 GB / 12 GB',
          ),
          const SizedBox(height: 24),
          
          // 内存详情
          Text(
            '内存详情',
            style: Theme.of(context).textTheme.titleMedium,
          ),
          const SizedBox(height: 12),
          _buildInfoRow('总内存', '12 GB'),
          _buildInfoRow('已使用', '8.2 GB'),
          _buildInfoRow('可用', '3.8 GB'),
          _buildInfoRow('缓存', '2.1 GB'),
          const SizedBox(height: 24),
          
          // Swap 使用情况
          Text(
            'Swap 使用情况',
            style: Theme.of(context).textTheme.titleMedium,
          ),
          const SizedBox(height: 12),
          _buildInfoRow('总 Swap', '4 GB'),
          _buildInfoRow('已使用', '0.5 GB'),
        ],
      ),
    );
  }

  Widget _buildNetworkTab() {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // 网络速度
          Row(
            children: [
              Expanded(
                child: _buildSpeedCard(
                  '下载速度',
                  '125 MB/s',
                  Icons.arrow_downward,
                  Colors.blue,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: _buildSpeedCard(
                  '上传速度',
                  '45 MB/s',
                  Icons.arrow_upward,
                  Colors.green,
                ),
              ),
            ],
          ),
          const SizedBox(height: 24),
          
          // 流量曲线图
          Text(
            '流量曲线图',
            style: Theme.of(context).textTheme.titleMedium,
          ),
          const SizedBox(height: 12),
          _buildChartPlaceholder(),
          const SizedBox(height: 24),
          
          // 网络接口
          Text(
            '网络接口',
            style: Theme.of(context).textTheme.titleMedium,
          ),
          const SizedBox(height: 12),
          _buildNetworkInterface('eth0', '192.168.1.100', '1 Gbps'),
          _buildNetworkInterface('eth1', '192.168.2.100', '1 Gbps'),
        ],
      ),
    );
  }

  Widget _buildTemperatureTab() {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // CPU 温度
          _buildTemperatureCard('CPU 温度', 42, Colors.green),
          const SizedBox(height: 16),
          
          // 硬盘温度
          Text(
            '硬盘温度',
            style: Theme.of(context).textTheme.titleMedium,
          ),
          const SizedBox(height: 12),
          _buildTemperatureCard('硬盘 1', 38, Colors.green),
          _buildTemperatureCard('硬盘 2', 41, Colors.green),
          const SizedBox(height: 24),
          
          // 温度曲线图
          Text(
            '温度曲线图',
            style: Theme.of(context).textTheme.titleMedium,
          ),
          const SizedBox(height: 12),
          _buildChartPlaceholder(),
        ],
      ),
    );
  }

  Widget _buildDiskTab() {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // 存储空间概览
          _buildStorageOverview(),
          const SizedBox(height: 24),
          
          // 存储空间详情
          Text(
            '存储空间详情',
            style: Theme.of(context).textTheme.titleMedium,
          ),
          const SizedBox(height: 12),
          _buildStorageItem('存储空间 1', 65, '4.59 TB / 6.98 TB'),
          _buildStorageItem('存储空间 2', 55, '3.86 TB / 6.98 TB'),
          const SizedBox(height: 24),
          
          // 硬盘列表
          Text(
            '硬盘列表',
            style: Theme.of(context).textTheme.titleMedium,
          ),
          const SizedBox(height: 12),
          _buildDiskItem('硬盘 1', 'WD40EFRX', '4 TB', '良好'),
          _buildDiskItem('硬盘 2', 'WD40EFRX', '4 TB', '良好'),
        ],
      ),
    );
  }

  Widget _buildUsageCard({
    required String title,
    required int value,
    required String unit,
    required Color color,
    required String subtitle,
  }) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              title,
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Text(
                  '$value$unit',
                  style: Theme.of(context).textTheme.headlineLarge?.copyWith(
                    color: color,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: LinearProgressIndicator(
                    value: value / 100,
                    minHeight: 10,
                    borderRadius: BorderRadius.circular(5),
                    color: color,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              subtitle,
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildChartPlaceholder() {
    return Container(
      height: 200,
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Center(
        child: Text(
          '图表区域',
          style: Theme.of(context).textTheme.bodyLarge?.copyWith(
            color: Theme.of(context).colorScheme.onSurfaceVariant,
          ),
        ),
      ),
    );
  }

  Widget _buildCoreUsageItem(String core, int usage) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          SizedBox(
            width: 60,
            child: Text(core),
          ),
          Expanded(
            child: LinearProgressIndicator(
              value: usage / 100,
              minHeight: 8,
              borderRadius: BorderRadius.circular(4),
            ),
          ),
          const SizedBox(width: 8),
          SizedBox(
            width: 40,
            child: Text(
              '$usage%',
              textAlign: TextAlign.right,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildInfoRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label),
          Text(
            value,
            style: const TextStyle(fontWeight: FontWeight.bold),
          ),
        ],
      ),
    );
  }

  Widget _buildSpeedCard(String label, String speed, IconData icon, Color color) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          children: [
            Icon(icon, color: color, size: 32),
            const SizedBox(height: 8),
            Text(
              speed,
              style: Theme.of(context).textTheme.titleLarge?.copyWith(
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
    );
  }

  Widget _buildNetworkInterface(String name, String ip, String speed) {
    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      child: ListTile(
        leading: const Icon(Icons.wifi),
        title: Text(name),
        subtitle: Text('$ip • $speed'),
        trailing: Container(
          width: 8,
          height: 8,
          decoration: const BoxDecoration(
            color: Colors.green,
            shape: BoxShape.circle,
          ),
        ),
      ),
    );
  }

  Widget _buildTemperatureCard(String label, int temp, Color color) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
          children: [
            Icon(Icons.thermostat, color: color, size: 32),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(label),
                  Text(
                    '$temp°C',
                    style: Theme.of(context).textTheme.titleLarge?.copyWith(
                      fontWeight: FontWeight.bold,
                      color: color,
                    ),
                  ),
                ],
              ),
            ),
            _buildTemperatureIndicator(temp),
          ],
        ),
      ),
    );
  }

  Widget _buildTemperatureIndicator(int temp) {
    Color color;
    if (temp < 50) {
      color = Colors.green;
    } else if (temp < 70) {
      color = Colors.orange;
    } else {
      color = Colors.red;
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        color: color.withOpacity(0.1),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Text(
        temp < 50 ? '正常' : temp < 70 ? '警告' : '危险',
        style: TextStyle(color: color, fontWeight: FontWeight.bold),
      ),
    );
  }

  Widget _buildStorageOverview() {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '存储空间概览',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: 16),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  '8.45 TB / 13.96 TB',
                  style: Theme.of(context).textTheme.titleLarge,
                ),
                Text(
                  '60%',
                  style: Theme.of(context).textTheme.titleLarge?.copyWith(
                    color: Theme.of(context).colorScheme.primary,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            LinearProgressIndicator(
              value: 0.6,
              minHeight: 10,
              borderRadius: BorderRadius.circular(5),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildStorageItem(String name, int percent, String size) {
    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(name),
                Text(
                  '$percent%',
                  style: TextStyle(
                    color: Theme.of(context).colorScheme.primary,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            LinearProgressIndicator(
              value: percent / 100,
              minHeight: 6,
              borderRadius: BorderRadius.circular(3),
            ),
            const SizedBox(height: 4),
            Text(
              size,
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildDiskItem(String name, String model, String size, String status) {
    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      child: ListTile(
        leading: const Icon(Icons.storage),
        title: Text(name),
        subtitle: Text('$model • $size'),
        trailing: Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
          decoration: BoxDecoration(
            color: Colors.green.withOpacity(0.1),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Text(
            status,
            style: const TextStyle(
              color: Colors.green,
              fontSize: 12,
            ),
          ),
        ),
      ),
    );
  }
}
