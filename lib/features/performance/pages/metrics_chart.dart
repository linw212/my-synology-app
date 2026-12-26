import '../../../shared/widgets/glass.dart';
import '../../../app/l10n.dart';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../../../core/system/models/metrics_history.dart';

class MetricsChart extends StatefulWidget {
  final MetricsHistory history;
  const MetricsChart(this.history, {super.key});
  @override
  State<MetricsChart> createState() => _MetricsChartState();
}

class _MetricsChartState extends State<MetricsChart> {
  int hours = 1, metric = 1;
  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final start = now.subtract(Duration(hours: hours));
    final rows = widget.history
        .samples(hours, now)
        .where((r) => metric != 5 || r[5] > 0)
        .toList();
    final maxValue =
        rows.fold<double>(0, (peak, r) => math.max(peak, r[metric].toDouble()));
    final scale = metric <= 2 ? 100.0 : math.max(1.0, maxValue);
    final date = DateFormat(hours > 24 ? 'M/d HH:mm' : 'HH:mm');
    final color = Theme.of(context).colorScheme.primary;
    final label = metric <= 2
        ? '%'
        : metric == 5
            ? '°C'
            : 'KB/s';
    return GlassPanel(
        child: Padding(
            padding: const EdgeInsets.all(16),
            child:
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                Text(context.tr('历史趋势'),
                    style: Theme.of(context).textTheme.titleMedium),
                const Spacer(),
                DropdownButton<int>(
                    value: metric,
                    items: [
                      for (final (i, name) in [
                        'CPU',
                        context.tr('内存'),
                        context.tr('下载'),
                        context.tr('上传'),
                        context.tr('温度')
                      ].indexed)
                        DropdownMenuItem(value: i + 1, child: Text(name))
                    ],
                    onChanged: (v) => setState(() => metric = v!)),
              ]),
              SizedBox(
                  width: double.infinity,
                  child: GlassSegments<int>(
                      groupValue: hours,
                      children: {
                        for (final n in [1, 6, 24, 168])
                          n: Padding(
                              padding: const EdgeInsets.symmetric(vertical: 6),
                              child: FittedBox(
                                  child: Text(
                                      n == 168
                                          ? context.tr('7 天')
                                          : context.english
                                              ? '$n h'
                                              : '$n 小时',
                                      style: Theme.of(context)
                                          .textTheme
                                          .labelMedium)))
                      },
                      onValueChanged: (n) {
                        if (n != null) setState(() => hours = n);
                      })),
              const SizedBox(height: 12),
              Text(rows.isEmpty
                  ? context.tr('暂无采样')
                  : '${context.english ? 'Peak' : '峰值'} ${(maxValue / (metric == 3 || metric == 4 ? 1024 : 1)).toStringAsFixed(1)} $label  ·  ${rows.length} ${context.english ? 'samples' : '个本地样本'}'),
              const SizedBox(height: 12),
              SizedBox(
                  height: 116,
                  width: double.infinity,
                  child: CustomPaint(
                      painter: _TrendPainter(
                          rows, metric, start, now, scale, color))),
              Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [Text(date.format(start)), Text(date.format(now))]),
            ])));
  }
}

class _TrendPainter extends CustomPainter {
  final List<List<num>> rows;
  final int metric;
  final DateTime start, end;
  final double scale;
  final Color color;
  _TrendPainter(
      this.rows, this.metric, this.start, this.end, this.scale, this.color);
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()..color = color.withValues(alpha: .14);
    for (int i = 0; i <= 4; i++) {
      final y = i * size.height / 4;
      canvas.drawLine(Offset(0, y), Offset(size.width, y), paint);
    }
    paint
      ..color = color
      ..strokeWidth = 2
      ..strokeCap = StrokeCap.round;
    Offset? prev;
    num last = 0;
    for (final row in rows) {
      final x = (row.first - start.millisecondsSinceEpoch) /
          end.difference(start).inMilliseconds *
          size.width;
      final point =
          Offset(x, size.height * (1 - (row[metric] / scale).clamp(0, 1)));
      if (prev != null && row.first - last <= 360000) {
        canvas.drawLine(prev, point, paint);
      } else {
        canvas.drawCircle(point, 2, paint);
      }
      prev = point;
      last = row.first;
    }
    if (prev != null) canvas.drawCircle(prev, 3, paint);
  }

  @override
  bool shouldRepaint(_TrendPainter old) =>
      old.metric != metric || old.end != end || old.color != color;
}
