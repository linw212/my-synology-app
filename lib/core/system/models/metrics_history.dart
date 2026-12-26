import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';
import 'system_info.dart';

/// 五分钟保存一次本机采样，近一小时另保留内存中的高频样本。
class MetricsHistory {
  final SharedPreferences? prefs;
  final String key;
  final List<List<num>> _recent = [];
  final List<List<num>> _archive = [];
  MetricsHistory(this.prefs, this.key) {
    try {
      final rows = jsonDecode(prefs?.getString(key) ?? '[]') as List;
      for (final row in rows) {
        if (row is List && row.length == 6 && row.every((v) => v is num)) {
          _archive.add(row.cast<num>());
        }
      }
    } catch (_) {
      _archive.clear();
    }
  }

  void record(DateTime now, SystemUtilization usage, int? temperature) {
    final t = now.millisecondsSinceEpoch;
    final row = <num>[
      t,
      usage.cpu.total,
      usage.memory.usagePercent,
      usage.network.rx,
      usage.network.tx,
      temperature ?? 0
    ];
    _recent.add(row);
    _recent.removeWhere((r) => r.first < t - 3600000);
    if (_archive.isNotEmpty && t - _archive.last.first < 300000) return;
    _archive.removeWhere((r) => r.first < t - 604800000);
    _archive.add(row);
    prefs?.setString(key, jsonEncode(_archive));
  }

  List<List<num>> samples(int hours, DateTime now) {
    final cutoff = now.subtract(Duration(hours: hours)).millisecondsSinceEpoch;
    final start =
        _recent.isEmpty ? now.millisecondsSinceEpoch + 1 : _recent.first.first;
    return [
      ..._archive.where((row) => row.first >= cutoff && row.first < start),
      ..._recent.where((row) => row.first >= cutoff)
    ];
  }
}
