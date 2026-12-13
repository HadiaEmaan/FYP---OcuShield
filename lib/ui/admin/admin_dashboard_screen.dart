import 'package:material_ui/material_ui.dart';
import 'package:go_router/go_router.dart';

import '../../core/theme.dart';
import '../widgets.dart';

class AdminDashboardScreen extends StatelessWidget {
  const AdminDashboardScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final users = const [
      ('Ayesha Khan', 'ayesha@demo.com', 'Today 10:42 AM', 'Pixel 8'),
      ('Muhammad Ali', 'ali@demo.com', 'Today 09:18 AM', 'Samsung A55'),
      ('Sana Malik', 'sana@demo.com', 'Yesterday 05:30 PM', 'Pixel 7'),
    ];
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
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          GridView.count(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            crossAxisCount: 2,
            mainAxisSpacing: 10,
            crossAxisSpacing: 10,
            childAspectRatio: 1.55,
            children: const [
              _KpiCard('Total Users', '128', Icons.people),
              _KpiCard('Logins Today', '34', Icons.login),
              _KpiCard('Total Scans', '612', Icons.remove_red_eye),
              _KpiCard(
                'High-Redness Alerts',
                '7',
                Icons.warning,
                color: AppColors.severe,
              ),
            ],
          ),
          const SizedBox(height: 16),
          const SectionTitle('Real-Time Login Activity'),
          const SizedBox(height: 8),
          ...users.map(
            (item) => Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: OcuCard(
                child: ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const CircleAvatar(
                    backgroundColor: AppColors.royalBlue,
                    child: Icon(Icons.person, color: Colors.white),
                  ),
                  title: Text(
                    item.$1,
                    style: const TextStyle(
                      color: AppColors.navy,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  subtitle: Text('${item.$2}\n${item.$3} · ${item.$4}'),
                  isThreeLine: true,
                ),
              ),
            ),
          ),
          const SizedBox(height: 8),
          OutlinedButton(
            onPressed: () => context.go('/login'),
            child: const Text('Sign Out'),
          ),
        ],
      ),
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
