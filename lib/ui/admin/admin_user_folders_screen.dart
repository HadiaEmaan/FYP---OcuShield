import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/theme.dart';
import '../../services/firebase_sync_service.dart';
import '../../services/screening_classification.dart';
import '../widgets.dart';

class AdminUserFoldersScreen extends StatefulWidget {
  const AdminUserFoldersScreen({super.key});

  @override
  State<AdminUserFoldersScreen> createState() => _AdminUserFoldersScreenState();
}

class _AdminUserFoldersScreenState extends State<AdminUserFoldersScreen> {
  String query = '';

  @override
  Widget build(BuildContext context) {
    final sync = FirebaseSyncService.instance;
    return Scaffold(
      appBar: AppBar(title: const Text('Per-User Folders')),
      body: !sync.isReady
          ? const Padding(
              padding: EdgeInsets.all(16),
              child: OcuCard(
                child: Text(
                  'Firebase session is not active.',
                  style: TextStyle(color: AppColors.caption),
                ),
              ),
            )
          : StreamBuilder<List<UserCloudProfile>>(
              stream: sync.watchAllUsers(),
              builder: (context, snapshot) {
                if (snapshot.hasError) {
                  return Padding(
                    padding: const EdgeInsets.all(16),
                    child: OcuCard(
                      child: Text(
                        'Failed to load users: ${snapshot.error}',
                        style: const TextStyle(color: AppColors.severe),
                      ),
                    ),
                  );
                }
                if (snapshot.connectionState == ConnectionState.waiting &&
                    !snapshot.hasData) {
                  return const Center(child: CircularProgressIndicator());
                }
                final users = snapshot.data ?? const <UserCloudProfile>[];
                final lowerQuery = query.toLowerCase();
                final filtered = users.where((u) {
                  if (lowerQuery.isEmpty) return true;
                  return u.fullName.toLowerCase().contains(lowerQuery) ||
                      u.email.toLowerCase().contains(lowerQuery) ||
                      u.uid.toLowerCase().contains(lowerQuery);
                }).toList();

                return ListView(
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
                    if (filtered.isEmpty)
                      const OcuCard(
                        child: Text(
                          'No matching user folders found in Firestore.',
                          style: TextStyle(color: AppColors.caption),
                        ),
                      )
                    else
                      ...filtered.map((user) {
                        final classification =
                            ScreeningClassifier.fromModelLabel(
                              user.latestResult ?? '',
                            );
                        final chipColor = switch (classification) {
                          ScreeningClassification.normal => AppColors.pass,
                          ScreeningClassification.rednessDetected =>
                            AppColors.warning,
                          ScreeningClassification.unavailable =>
                            AppColors.caption,
                        };
                        final lastSeen = user.lastLoginAt == null
                            ? 'Never'
                            : DateFormat('MMM d, HH:mm')
                                  .format(user.lastLoginAt!);

                        return Padding(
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
                                user.fullName.isEmpty
                                    ? user.email
                                    : user.fullName,
                                style: const TextStyle(
                                  color: AppColors.navy,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                              subtitle: Text(
                                '${user.email}\n'
                                '${user.uid}  ·  ${user.scanCount} scans  ·  $lastSeen',
                              ),
                              isThreeLine: true,
                              trailing: StatusChip(
                                user.latestResult ?? 'No scans',
                                color: chipColor,
                              ),
                              onTap: () =>
                                  context.push('/admin/monitor', extra: user),
                            ),
                          ),
                        );
                      }),
                  ],
                );
              },
            ),
    );
  }
}
