import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/theme.dart';
import '../../providers/session_sync.dart';
import '../../services/firebase_sync_service.dart';
import '../../services/screening_classification.dart';
import '../widgets.dart';

class AdminDashboardScreen extends ConsumerWidget {
  const AdminDashboardScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final syncReady = FirebaseSyncService.instance.isReady;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Admin Dashboard'),
        actions: [
          IconButton(
            tooltip: 'User folders',
            onPressed: () => context.push('/admin/folders'),
            icon: const Icon(Icons.folder_shared),
          ),
        ],
      ),
      body: syncReady
          ? _LiveAdminBody(ref: ref)
          : ListView(
              padding: const EdgeInsets.all(16),
              children: [
                const OcuCard(
                  child: Text(
                    'Firebase is not configured or no admin session is active. '
                    'Sign in with a Firebase account whose Firestore users/{uid}.role is "admin".',
                    style: TextStyle(color: AppColors.caption, height: 1.5),
                  ),
                ),
                const SizedBox(height: 12),
                OutlinedButton(
                  onPressed: () async {
                    await SessionSync.signOut(ref);
                    if (context.mounted) context.go('/login');
                  },
                  child: const Text('Sign Out'),
                ),
              ],
            ),
    );
  }
}

class _LiveAdminBody extends StatelessWidget {
  const _LiveAdminBody({required this.ref});

  final WidgetRef ref;

  @override
  Widget build(BuildContext context) {
    final sync = FirebaseSyncService.instance;
    final now = DateTime.now();

    return StreamBuilder<List<UserCloudProfile>>(
      stream: sync.watchAllUsers(),
      builder: (context, usersSnap) {
        final users = usersSnap.data ?? const <UserCloudProfile>[];
        final totalScans = users.fold<int>(0, (sum, u) => sum + u.scanCount);
        final rednessAlerts = users
            .where(
              (u) =>
                  ScreeningClassifier.fromModelLabel(u.latestResult ?? '') ==
                  ScreeningClassification.rednessDetected,
            )
            .length;

        return StreamBuilder<List<LoginLogEntry>>(
          stream: sync.watchLoginLogs(),
          builder: (context, logsSnap) {
            final logs = logsSnap.data ?? const <LoginLogEntry>[];
            final loginsToday = logs.where((log) {
              final ts = log.timestamp;
              return ts != null &&
                  ts.year == now.year &&
                  ts.month == now.month &&
                  ts.day == now.day;
            }).length;

            return ListView(
              padding: const EdgeInsets.all(16),
              children: [
                if (usersSnap.hasError || logsSnap.hasError)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: OcuCard(
                      child: Text(
                        'Unable to load admin records: ${usersSnap.error ?? logsSnap.error}',
                        style: const TextStyle(color: AppColors.severe),
                      ),
                    ),
                  ),
                GridView.count(
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  crossAxisCount: 2,
                  mainAxisSpacing: 10,
                  crossAxisSpacing: 10,
                  childAspectRatio: 1.55,
                  children: [
                    _KpiCard('Total Users', '${users.length}', Icons.people),
                    _KpiCard('Logins Today', '$loginsToday', Icons.login),
                    _KpiCard(
                      'Total Scans',
                      '$totalScans',
                      Icons.remove_red_eye,
                    ),
                    _KpiCard(
                      'Redness Alerts',
                      '$rednessAlerts',
                      Icons.warning,
                      color: AppColors.severe,
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                const SectionTitle('Real-Time Login Activity'),
                const SizedBox(height: 8),
                if (logsSnap.connectionState == ConnectionState.waiting &&
                    logs.isEmpty)
                  const Center(
                    child: Padding(
                      padding: EdgeInsets.all(16),
                      child: CircularProgressIndicator(),
                    ),
                  )
                else if (logs.isEmpty)
                  const OcuCard(
                    child: Text(
                      'No login activity recorded yet.',
                      style: TextStyle(color: AppColors.caption),
                    ),
                  )
                else
                  ...logs.map(
                    (log) => Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: OcuCard(
                        child: ListTile(
                          contentPadding: EdgeInsets.zero,
                          leading: const CircleAvatar(
                            backgroundColor: AppColors.royalBlue,
                            child: Icon(Icons.person, color: Colors.white),
                          ),
                          title: Text(
                            log.fullName.isEmpty ? log.email : log.fullName,
                            style: const TextStyle(
                              color: AppColors.navy,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          subtitle: Text(
                            '${log.email}\n'
                            '${log.timestamp == null ? 'Pending time' : DateFormat('yyyy-MM-dd HH:mm').format(log.timestamp!)} · ${log.deviceModel}',
                          ),
                          isThreeLine: true,
                        ),
                      ),
                    ),
                  ),
                const SizedBox(height: 8),
                OutlinedButton(
                  onPressed: () async {
                    await SessionSync.signOut(ref);
                    if (context.mounted) context.go('/login');
                  },
                  child: const Text('Sign Out'),
                ),
              ],
            );
          },
        );
      },
    );
  }
}

class _KpiCard extends StatelessWidget {
  const _KpiCard(
    this.label,
    this.value,
    this.icon, {
    this.color = AppColors.royalBlue,
  });

  final String label;
  final String value;
  final IconData icon;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return OcuCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(icon, color: color),
          const SizedBox(height: 6),
          Text(
            value,
            style: TextStyle(
              color: color,
              fontSize: 22,
              fontWeight: FontWeight.w900,
            ),
          ),
          Text(
            label,
            style: const TextStyle(color: AppColors.caption, fontSize: 12),
          ),
        ],
      ),
    );
  }
}
