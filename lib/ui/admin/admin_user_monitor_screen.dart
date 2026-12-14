import 'package:fl_chart/fl_chart.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/theme.dart';
import '../../models/scan_record.dart';
import '../../services/firebase_sync_service.dart';
import '../widgets.dart';

class AdminUserMonitorScreen extends StatelessWidget {
  const AdminUserMonitorScreen({super.key, this.extra});
  final Object? extra;

  @override
  Widget build(BuildContext context) {
    final profile = extra is UserCloudProfile
        ? extra as UserCloudProfile
        : null;
    final displayName = profile != null
        ? (profile.fullName.isNotEmpty ? profile.fullName : profile.email)
        : (extra?.toString() ?? 'User');
    final sync = FirebaseSyncService.instance;

    return Scaffold(
      appBar: AppBar(title: Text('$displayName — Health Monitor')),
      body: profile == null || !sync.isReady
          ? const Padding(
              padding: EdgeInsets.all(16),
              child: OcuCard(
                child: Text(
                  'Select a synced user from Per-User Folders to view Firestore records.',
                  style: TextStyle(color: AppColors.caption),
                ),
              ),
            )
          : StreamBuilder<List<ScanRecord>>(
              stream: sync.watchUserScans(profile.uid),
              builder: (context, snapshot) {
                if (snapshot.hasError) {
                  return Padding(
                    padding: const EdgeInsets.all(16),
                    child: OcuCard(
                      child: Text(
                        'Failed to load user scans: ${snapshot.error}',
                        style: const TextStyle(color: AppColors.severe),
                      ),
                    ),
                  );
                }
                final scans = snapshot.data ?? const <ScanRecord>[];
                final scored = scans
                    .where((s) => s.score != null)
                    .toList()
                    .reversed
                    .toList();

                return ListView(
                  padding: const EdgeInsets.all(16),
                  children: [
                    OcuCard(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            displayName,
                            style: const TextStyle(
                              color: AppColors.navy,
                              fontSize: 20,
                              fontWeight: FontWeight.w900,
                            ),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            [
                              if (profile.city != null &&
                                  profile.city!.isNotEmpty)
                                profile.city!,
                              if (profile.language != null &&
                                  profile.language!.isNotEmpty)
                                profile.language!.toUpperCase(),
                              profile.email,
                            ].join(' · '),
                            style: const TextStyle(color: AppColors.caption),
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
                          if (scored.length < 2)
                            const Text(
                              'At least two scored scans are needed to plot a trend.',
                              style: TextStyle(color: AppColors.caption),
                            )
                          else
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
                                      spots: [
                                        for (var i = 0; i < scored.length; i++)
                                          FlSpot(
                                            i.toDouble(),
                                            (scored[i].score! * 100).clamp(
                                              0.0,
                                              100.0,
                                            ),
                                          ),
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
                    const SectionTitle('Scan History'),
                    const SizedBox(height: 8),
                    if (snapshot.connectionState == ConnectionState.waiting &&
                        scans.isEmpty)
                      const Center(
                        child: Padding(
                          padding: EdgeInsets.all(16),
                          child: CircularProgressIndicator(),
                        ),
                      )
                    else if (scans.isEmpty)
                      const OcuCard(
                        child: Text(
                          'No scan records synced for this user yet.',
                          style: TextStyle(color: AppColors.caption),
                        ),
                      )
                    else
                      ...scans.map(
                        (scan) => Padding(
                          padding: const EdgeInsets.only(bottom: 8),
                          child: OcuCard(
                            child: Text(
                              '${DateFormat('yyyy-MM-dd HH:mm').format(scan.dateTime)} — '
                              '${scan.eye} (${scan.testType}): ${scan.result}'
                              '${scan.score != null ? ' · ${(scan.score! * 100).round()}%' : ''}',
                              style: const TextStyle(height: 1.5),
                            ),
                          ),
                        ),
                      ),
                  ],
                );
              },
            ),
    );
  }
}
