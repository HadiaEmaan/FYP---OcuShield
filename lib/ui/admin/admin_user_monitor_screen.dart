import 'package:material_ui/material_ui.dart';
import 'package:fl_chart/fl_chart.dart';

import '../../core/theme.dart';
import '../widgets.dart';

class AdminUserMonitorScreen extends StatelessWidget {
  const AdminUserMonitorScreen({super.key, this.extra});
  final Object? extra;

  @override
  Widget build(BuildContext context) {
    final name = extra?.toString() ?? 'Ayesha Khan';
    return Scaffold(
      appBar: AppBar(title: Text('$name — Health Monitor')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          OcuCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  name,
                  style: const TextStyle(
                    color: AppColors.navy,
                    fontSize: 20,
                    fontWeight: FontWeight.w900,
                  ),
                ),
                const SizedBox(height: 6),
                const Text(
                  'Rawalpindi · English · Baseline: Dec 1, 2026',
                  style: TextStyle(color: AppColors.caption),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          OcuCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const SectionTitle('Redness Trend'),
                const SizedBox(height: 12),
                SizedBox(
                  height: 180,
                  child: LineChart(
                    LineChartData(
                      minY: 0,
                      maxY: 100,
                      titlesData: const FlTitlesData(show: false),
                      gridData: const FlGridData(show: true),
                      borderData: FlBorderData(show: false),
                      lineBarsData: [
                        LineChartBarData(
                          spots: const [
                            FlSpot(0, 18),
                            FlSpot(1, 21),
                            FlSpot(2, 28),
                            FlSpot(3, 25),
                            FlSpot(4, 31),
                          ],
                          isCurved: true,
                          color: AppColors.sky,
                          barWidth: 3,
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          OcuCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const SectionTitle('Vision Acuity Trend'),
                const SizedBox(height: 12),
                SizedBox(
                  height: 160,
                  child: LineChart(
                    LineChartData(
                      minY: 0,
                      maxY: 6,
                      titlesData: const FlTitlesData(show: false),
                      gridData: const FlGridData(show: true),
                      borderData: FlBorderData(show: false),
                      lineBarsData: [
                        LineChartBarData(
                          spots: const [
                            FlSpot(0, 4.8),
                            FlSpot(1, 5.2),
                            FlSpot(2, 5.6),
                            FlSpot(3, 5.9),
                          ],
                          isCurved: true,
                          color: AppColors.royalBlue,
                          barWidth: 3,
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          const SectionTitle('Scan History'),
          const SizedBox(height: 8),
          for (final scan in const [
            ('Dec 12', 'Normal', 'Normal', '6/6', '25'),
            ('Dec 9', 'Normal', 'Mild redness', '6/9', '31'),
            ('Dec 5', 'Normal', 'Normal', '6/6', '21'),
          ])
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: OcuCard(
                child: Text(
                  '${scan.$1} — Left: ${scan.$2}, Right: ${scan.$3}, Acuity: ${scan.$4}, Severity: ${scan.$5}',
                  style: const TextStyle(height: 1.5),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
