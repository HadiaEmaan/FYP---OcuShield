import 'package:material_ui/material_ui.dart';
import 'package:go_router/go_router.dart';

import '../../core/theme.dart';
import '../widgets.dart';

class AdminUserFoldersScreen extends StatefulWidget {
  const AdminUserFoldersScreen({super.key});

  @override
  State<AdminUserFoldersScreen> createState() => _AdminUserFoldersScreenState();
}

class _AdminUserFoldersScreenState extends State<AdminUserFoldersScreen> {
  String query = '';
  final users = const [
    ('Ayesha Khan', 'ayesha@demo.com', 'uid-1001', 5, 'Normal', 'Today'),
    (
      'Muhammad Ali',
      'ali@demo.com',
      'uid-1002',
      8,
      'Mild redness',
      'Yesterday',
    ),
    (
      'Sana Malik',
      'sana@demo.com',
      'uid-1003',
      3,
      'Moderate redness',
      'Dec 10',
    ),
  ];

  @override
  Widget build(BuildContext context) {
    final filtered = users
        .where(
          (u) =>
              u.$1.toLowerCase().contains(query.toLowerCase()) ||
              u.$2.toLowerCase().contains(query.toLowerCase()),
        )
        .toList();
    return Scaffold(
      appBar: AppBar(title: const Text('Per-User Folders')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          TextField(
            decoration: const InputDecoration(
              hintText: 'Search users',
              prefixIcon: Icon(Icons.search),
              border: OutlineInputBorder(),
            ),
            onChanged: (value) => setState(() => query = value),
          ),
          const SizedBox(height: 12),
          ...filtered.map(
            (u) => Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: OcuCard(
                child: ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(
                    Icons.folder,
                    color: AppColors.royalBlue,
                    size: 42,
                  ),
                  title: Text(
                    u.$1,
                    style: const TextStyle(
                      color: AppColors.navy,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  subtitle: Text(
                    '${u.$2}\n${u.$3}  ·  ${u.$4} scans  ·  ${u.$6}',
                  ),
                  isThreeLine: true,
                  trailing: StatusChip(
                    u.$5,
                    color: u.$5 == 'Normal'
                        ? AppColors.pass
                        : u.$5 == 'Moderate redness'
                        ? AppColors.warning
                        : AppColors.warning,
                  ),
                  onTap: () => context.push('/admin/monitor', extra: u.$1),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
