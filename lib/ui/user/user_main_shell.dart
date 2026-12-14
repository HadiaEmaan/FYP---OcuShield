import 'package:material_ui/material_ui.dart';
import 'package:fl_chart/fl_chart.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../core/theme.dart';
import '../../core/localization.dart';
import '../../providers/app_providers.dart';
import '../../providers/session_sync.dart';
import '../../services/firebase_bootstrap.dart';
import '../../services/location_service.dart';
import '../../services/tts_service.dart';
import '../../services/screening_classification.dart';
import '../../services/notification_service.dart';
import '../widgets.dart';
import 'vision_test_selector.dart';

class UserMainShell extends ConsumerStatefulWidget {
  const UserMainShell({super.key});

  @override
  ConsumerState<UserMainShell> createState() => _UserMainShellState();
}

class _UserMainShellState extends ConsumerState<UserMainShell> {
  int index = 0;

  @override
  Widget build(BuildContext context) {
    final language = ref.watch(languageProvider);
    final pages = const [
      _HomeScreen(),
      _HistoryScreen(),
      SizedBox.shrink(),
      _LibraryScreen(),
      _ProfileScreen(),
    ];
    return Scaffold(
      resizeToAvoidBottomInset: false,
      body: SafeArea(child: pages[index]),
      floatingActionButtonLocation: FloatingActionButtonLocation.centerDocked,
      floatingActionButton: FloatingActionButton(
        onPressed: () => context.push('/scanner'),
        elevation: 6,
        backgroundColor: AppColors.royalBlue,
        tooltip: AppStrings.tr(language, 'scanner'),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.center_focus_strong, color: Colors.white),
            const SizedBox(height: 2),
            Text(
              AppStrings.tr(language, 'scanner'),
              style: const TextStyle(
                color: Colors.white,
                fontSize: 9,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        ),
      ),
      bottomNavigationBar: BottomAppBar(
        shape: const CircularNotchedRectangle(),
        notchMargin: 8,
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceAround,
          children: [
            _nav(0, Icons.home_outlined, AppStrings.tr(language, 'home_title')),
            _nav(1, Icons.history, AppStrings.tr(language, 'history_title')),
            const SizedBox(width: 56),
            _nav(
              3,
              Icons.menu_book_outlined,
              AppStrings.tr(language, 'library_title'),
            ),
            _nav(4, Icons.person_outline, AppStrings.tr(language, 'profile')),
          ],
        ),
      ),
    );
  }

  Widget _nav(int value, IconData icon, String label) {
    final active = index == value;
    return Expanded(
      child: InkWell(
        onTap: () => setState(() => index = value),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, color: active ? AppColors.royalBlue : AppColors.caption),
            Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: active ? AppColors.royalBlue : AppColors.caption,
                fontSize: 11,
                fontWeight: active ? FontWeight.w800 : FontWeight.w500,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _HomeScreen extends ConsumerWidget {
  const _HomeScreen();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final name = ref.watch(currentUserNameProvider);
    final alerts = ref.watch(alertsEnabledProvider);
    final records = ref.watch(scanHistoryProvider);
    final reminderEnabled = ref.watch(breakReminderEnabledProvider);
    final left = _latestEyeResult(records, 'Left Eye');
    final right = _latestEyeResult(records, 'Right Eye');
    final latestScan = _latestModelRecord(records);
    final language = ref.watch(languageProvider);
    final overall = ScreeningClassifier.overall(left, right);
    final overallKey = switch (overall) {
      OverallScreeningClassification.normal => 'normal',
      OverallScreeningClassification.rednessDetected => 'redness_detected',
      OverallScreeningClassification.partial => 'partial',
      OverallScreeningClassification.notMeasured => 'scan_result_not_measured',
    };
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                AppStrings.format(language, 'welcome_back', {'name': name}),
                style: const TextStyle(
                  color: AppColors.navy,
                  fontSize: 24,
                  fontWeight: FontWeight.w900,
                ),
              ),
            ),
            IconButton(
              tooltip: AppStrings.tr(language, 'listen'),
              onPressed: () async {
                await TtsService.instance.initialize(
                  language: language,
                  speed: ref.read(speechSpeedProvider),
                  voiceName: ref.read(voiceNameProvider),
                );
                await TtsService.instance.speak(
                  '${AppStrings.tr(language, 'welcome')} $name. '
                  '${AppStrings.tr(language, 'latest_status')} '
                  '${AppStrings.tr(language, overallKey)}.',
                );
              },
              icon: const Icon(Icons.volume_up, color: AppColors.royalBlue),
            ),
          ],
        ),
        const SizedBox(height: 12),
        OcuCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  SectionTitle(AppStrings.tr(language, 'overall_health')),
                ],
              ),
              Align(
                alignment: AlignmentDirectional.centerEnd,
                child: StatusChip(
                  AppStrings.tr(language, overallKey),
                  color: overall == OverallScreeningClassification.normal
                      ? AppColors.pass
                      : overall ==
                            OverallScreeningClassification.rednessDetected
                      ? AppColors.warning
                      : AppColors.caption,
                ),
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  Expanded(
                    child: _eyeStatus(
                      AppStrings.tr(language, 'left_eye'),
                      _latestEyeResult(records, 'Left Eye'),
                      language,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: _eyeStatus(
                      AppStrings.tr(language, 'right_eye'),
                      _latestEyeResult(records, 'Right Eye'),
                      language,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 10),
        OutlinedButton.icon(
          onPressed: () => showVisionTestSelection(context, ref),
          icon: const Icon(Icons.visibility_outlined),
          label: Text(AppStrings.tr(language, 'visual_acuity')),
        ),
        if (alerts) ...[
          const SizedBox(height: 12),
          const _RegionalEyeAlertCard(),
        ],
        const SizedBox(height: 12),
        OcuCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SectionTitle(AppStrings.tr(language, 'digital_eye_break')),
              const SizedBox(height: 10),
              Text(
                AppStrings.tr(language, 'screen_time_unavailable'),
                style: const TextStyle(color: AppColors.caption),
              ),
              const SizedBox(height: 10),
              FilledButton.icon(
                onPressed: () async {
                  final enabled = !reminderEnabled;
                  try {
                    await NotificationService.instance.setBreakReminder(
                      enabled: enabled,
                      language: language,
                    );
                    await SessionSync.saveBoolSetting(
                      ref,
                      provider: breakReminderEnabledProvider,
                      prefsKey: 'breakReminderEnabled',
                      cloudField: 'breakReminderEnabled',
                      value: enabled,
                    );
                    if (context.mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: Text(
                            AppStrings.tr(
                              language,
                              enabled ? 'reminder_started' : 'reminder_stopped',
                            ),
                          ),
                        ),
                      );
                    }
                  } catch (error) {
                    if (context.mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: Text(
                            '${AppStrings.tr(language, 'reminder_failed')} $error',
                          ),
                        ),
                      );
                    }
                  }
                },
                icon: Icon(
                  reminderEnabled ? Icons.notifications_off : Icons.timer,
                ),
                label: Text(
                  AppStrings.tr(
                    language,
                    reminderEnabled
                        ? 'stop_break_reminder'
                        : 'start_break_reminder',
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        OcuCard(
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SectionTitle(AppStrings.tr(language, 'latest_scan')),
                    const SizedBox(height: 6),
                    Text(
                      latestScan == null
                          ? AppStrings.tr(language, 'no_saved_screening')
                          : '${latestScan.dateTime.day}/${latestScan.dateTime.month}/${latestScan.dateTime.year} • ${latestScan.eye}',
                      style: const TextStyle(color: AppColors.caption),
                    ),
                  ],
                ),
              ),
              Icon(
                latestScan == null
                    ? Icons.pending_outlined
                    : Icons.verified_outlined,
                color: latestScan == null ? AppColors.caption : AppColors.pass,
              ),
            ],
          ),
        ),
      ],
    );
  }

  static String _latestEyeResult(List<ScanRecord> records, String eye) {
    for (final record in records) {
      if (record.eye == eye &&
          (record.testType == 'Live Eye Capture' ||
              record.testType == 'Uploaded Photo')) {
        return ScreeningClassifier.displayLabel(record.result);
      }
    }
    return 'Not measured';
  }

  static ScanRecord? _latestModelRecord(List<ScanRecord> records) {
    for (final record in records) {
      if (record.testType == 'Live Eye Capture' ||
          record.testType == 'Uploaded Photo') {
        return record;
      }
    }
    return null;
  }

  static Widget _eyeStatus(String eye, String result, String language) {
    final classification = ScreeningClassifier.fromModelLabel(result);
    final color = classification == ScreeningClassification.normal
        ? AppColors.pass
        : classification == ScreeningClassification.rednessDetected
        ? AppColors.warning
        : AppColors.caption;
    final label = switch (classification) {
      ScreeningClassification.normal => AppStrings.tr(language, 'normal'),
      ScreeningClassification.rednessDetected => AppStrings.tr(
        language,
        'redness_detected',
      ),
      ScreeningClassification.unavailable => AppStrings.tr(
        language,
        'scan_result_not_measured',
      ),
    };
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppColors.canvas,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        children: [
          Text(eye, style: const TextStyle(color: AppColors.caption)),
          const SizedBox(height: 6),
          Text(
            label,
            style: const TextStyle(
              color: AppColors.caption,
              fontWeight: FontWeight.w800,
            ).copyWith(color: color),
          ),
        ],
      ),
    );
  }
}

class _HistoryScreen extends ConsumerStatefulWidget {
  const _HistoryScreen();

  @override
  ConsumerState<_HistoryScreen> createState() => _HistoryScreenState();
}

class _HistoryScreenState extends ConsumerState<_HistoryScreen> {
  String filter = 'All';

  @override
  Widget build(BuildContext context) {
    final filters = ['All', 'Left Eye', 'Right Eye'];
    final records = ref.watch(scanHistoryProvider);
    final syncStatus = ref.watch(syncStatusProvider);
    final language = ref.watch(languageProvider);
    final filtered = filter == 'All'
        ? records
        : records.where((record) => record.eye == filter).toList();
    final chartRecords = filtered
        .where((record) => record.score != null)
        .toList()
        .reversed
        .toList();
    return RefreshIndicator(
      onRefresh: () => ref.read(scanHistoryProvider.notifier).syncNow(),
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  AppStrings.tr(language, 'scan_history'),
                  style: const TextStyle(
                    color: AppColors.navy,
                    fontSize: 24,
                    fontWeight: FontWeight.w900,
                  ),
                ),
              ),
              if (FirebaseBootstrap.live)
                _SyncStatusBadge(
                  status: syncStatus,
                  language: language,
                  onSync: () =>
                      ref.read(scanHistoryProvider.notifier).syncNow(),
                ),
            ],
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            children: filters
                .map(
                  (item) => ChoiceChip(
                    label: Text(
                      AppStrings.tr(
                        language,
                        item == 'All'
                            ? 'all'
                            : item == 'Left Eye'
                            ? 'left_eye'
                            : 'right_eye',
                      ),
                    ),
                    selected: filter == item,
                    selectedColor: AppColors.royalBlue,
                    labelStyle: TextStyle(
                      color: filter == item ? Colors.white : AppColors.navy,
                    ),
                    onSelected: (_) => setState(() => filter = item),
                  ),
                )
                .toList(),
          ),
          const SizedBox(height: 12),
          if (filtered.isEmpty)
            OcuCard(
              child: Text(
                AppStrings.tr(language, 'no_history'),
                style: TextStyle(color: AppColors.caption),
              ),
            ),
          if (chartRecords.length > 1)
            OcuCard(
              child: SizedBox(
                height: 220,
                child: LineChart(
                  LineChartData(
                    minY: 0,
                    maxY: 1,
                    maxX: (chartRecords.length - 1).toDouble(),
                    titlesData: FlTitlesData(
                      leftTitles: AxisTitles(
                        sideTitles: SideTitles(
                          showTitles: true,
                          reservedSize: 36,
                          interval: .5,
                          getTitlesWidget: (value, meta) => Text(
                            '${(value * 100).round()}%',
                            style: const TextStyle(fontSize: 9),
                          ),
                        ),
                      ),
                      rightTitles: const AxisTitles(
                        sideTitles: SideTitles(showTitles: false),
                      ),
                      topTitles: const AxisTitles(
                        sideTitles: SideTitles(showTitles: false),
                      ),
                      bottomTitles: AxisTitles(
                        sideTitles: SideTitles(
                          showTitles: true,
                          reservedSize: 34,
                          getTitlesWidget: (value, meta) {
                            final index = value.toInt();
                            if (index < 0 || index >= chartRecords.length) {
                              return const SizedBox.shrink();
                            }
                            final date = chartRecords[index].dateTime;
                            return Text(
                              '${date.day}/${date.month}',
                              style: const TextStyle(fontSize: 9),
                            );
                          },
                        ),
                      ),
                    ),
                    borderData: FlBorderData(show: false),
                    gridData: const FlGridData(show: true),
                    lineBarsData: [
                      for (final eye in ['Left Eye', 'Right Eye'])
                        if (filter == 'All' || filter == eye)
                          LineChartBarData(
                            spots: [
                              for (var i = 0; i < chartRecords.length; i++)
                                if (chartRecords[i].eye == eye)
                                  FlSpot(i.toDouble(), chartRecords[i].score!),
                            ],
                            isCurved: false,
                            color: eye == 'Left Eye'
                                ? AppColors.royalBlue
                                : AppColors.warning,
                            barWidth: 3,
                            dotData: const FlDotData(show: true),
                          ),
                    ],
                  ),
                ),
              ),
            ),
          if (chartRecords.length > 1) const SizedBox(height: 12),
          if (filtered.isNotEmpty)
            ...filtered.map(
              (record) => Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: OcuCard(
                  child: ListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(
                      '${DateFormat('yyyy-MM-dd HH:mm').format(record.dateTime)} • ${AppStrings.tr(language, _eyeKey(record.eye))}',
                      style: const TextStyle(
                        color: AppColors.navy,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    subtitle: Text(
                      '${_testTypeLabel(record.testType, language)} • ${AppStrings.tr(language, record.status == 'completed' ? 'scan_status_completed' : 'scan_status_failed')}\n${record.result} • ${record.measurement}',
                    ),
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (FirebaseBootstrap.live)
                          Icon(
                            record.synced
                                ? Icons.cloud_done_outlined
                                : Icons.cloud_upload_outlined,
                            size: 18,
                            color: record.synced
                                ? AppColors.pass
                                : AppColors.warning,
                          ),
                        const SizedBox(width: 4),
                        const Icon(
                          Icons.chevron_right,
                          color: AppColors.royalBlue,
                        ),
                      ],
                    ),
                    onTap: () => _showHistoryRecord(context, record, language),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  void _showHistoryRecord(
    BuildContext context,
    ScanRecord record,
    String language,
  ) {
    showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(_testTypeLabel(record.testType, language)),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '${AppStrings.tr(language, 'eye')}: '
              '${AppStrings.tr(language, _eyeKey(record.eye))}',
            ),
            Text(
              '${AppStrings.tr(language, 'scan_status')}: '
              '${AppStrings.tr(language, record.status == 'completed' ? 'scan_status_completed' : 'scan_status_failed')}',
            ),
            const SizedBox(height: 8),
            Text(record.result),
            const SizedBox(height: 4),
            Text(record.measurement),
            const SizedBox(height: 8),
            Text(
              DateFormat('yyyy-MM-dd HH:mm').format(record.dateTime),
              style: const TextStyle(color: AppColors.caption),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(AppStrings.tr(language, 'close')),
          ),
        ],
      ),
    );
  }

  String _eyeKey(String eye) => switch (eye) {
    'Left Eye' => 'left_eye',
    'Right Eye' => 'right_eye',
    _ => 'both_eyes',
  };

  String _testTypeLabel(String testType, String language) {
    final key = switch (testType) {
      'Live Eye Capture' => 'live_eye_scan',
      'Uploaded Photo' => 'upload_photo',
      'Tumbling E' => 'tumbling_test_title',
      'Near Vision' => 'near_test_title',
      _ => null,
    };
    return key == null ? testType : AppStrings.tr(language, key);
  }
}

class _LibraryScreen extends ConsumerWidget {
  const _LibraryScreen();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final language = ref.watch(languageProvider);
    const articles = [
      (
        id: 'digital_strain',
        titleKey: 'guide_digital_title',
        icon: Icons.devices,
        summaryKey: 'guide_digital_body',
      ),
      (
        id: 'ocular_redness',
        titleKey: 'guide_redness_title',
        icon: Icons.remove_red_eye_outlined,
        summaryKey: 'guide_redness_body',
      ),
      (
        id: 'break_rule',
        titleKey: 'guide_break_title',
        icon: Icons.timer_outlined,
        summaryKey: 'guide_break_body',
      ),
      (
        id: 'dry_eye',
        titleKey: 'guide_dry_title',
        icon: Icons.air,
        summaryKey: 'guide_dry_body',
      ),
      (
        id: 'screen_ergonomics',
        titleKey: 'guide_ergonomics_title',
        icon: Icons.desktop_windows_outlined,
        summaryKey: 'guide_ergonomics_body',
      ),
      (
        id: 'eye_exam',
        titleKey: 'guide_optometrist_title',
        icon: Icons.local_hospital_outlined,
        summaryKey: 'guide_optometrist_body',
      ),
    ];
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Text(
          AppStrings.tr(language, 'library_title'),
          style: const TextStyle(
            color: AppColors.navy,
            fontSize: 24,
            fontWeight: FontWeight.w900,
          ),
        ),
        const SizedBox(height: 12),
        TextField(
          decoration: InputDecoration(
            hintText: AppStrings.tr(language, 'search_guides'),
            prefixIcon: const Icon(Icons.search),
            filled: true,
            fillColor: Colors.white,
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(14),
              borderSide: const BorderSide(color: AppColors.border),
            ),
          ),
        ),
        const SizedBox(height: 12),
        ...articles.map(
          (article) => Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: OcuCard(
              child: ListTile(
                contentPadding: EdgeInsets.zero,
                leading: CircleAvatar(
                  backgroundColor: AppColors.sky.withValues(alpha: .12),
                  child: Icon(article.icon, color: AppColors.sky),
                ),
                title: Text(
                  AppStrings.tr(language, article.titleKey),
                  style: const TextStyle(
                    color: AppColors.navy,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                subtitle: Text(AppStrings.tr(language, article.summaryKey)),
                trailing: IconButton(
                  tooltip: AppStrings.tr(language, 'listen'),
                  onPressed: () async {
                    await TtsService.instance.initialize(
                      language: ref.read(languageProvider),
                      speed: ref.read(speechSpeedProvider),
                      voiceName: ref.read(voiceNameProvider),
                    );
                    await TtsService.instance.speak(
                      '${AppStrings.tr(language, article.titleKey)}. '
                      '${AppStrings.tr(language, article.summaryKey)}',
                    );
                  },
                  icon: const Icon(Icons.volume_up, color: AppColors.royalBlue),
                ),
                onTap: () => context.push(
                  '/article',
                  extra: {
                    'guideId': article.id,
                    'titleKey': article.titleKey,
                    'bodyKey': article.summaryKey,
                  },
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _ProfileScreen extends ConsumerWidget {
  const _ProfileScreen();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final language = ref.watch(languageProvider);
    final framing = ref.watch(framingGuideProvider);
    final alerts = ref.watch(alertsEnabledProvider);
    final autoSpeak = ref.watch(autoSpeakProvider);
    final speed = ref.watch(speechSpeedProvider);
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Text(
          AppStrings.tr(language, 'profile_settings'),
          style: const TextStyle(
            color: AppColors.navy,
            fontSize: 24,
            fontWeight: FontWeight.w900,
          ),
        ),
        const SizedBox(height: 12),
        OcuCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const Icon(Icons.cloud_sync, color: AppColors.royalBlue),
                  const SizedBox(width: 8),
                  SectionTitle(AppStrings.tr(language, 'account')),
                  const Spacer(),
                  if (FirebaseBootstrap.live)
                    _SyncStatusBadge(
                      status: ref.watch(syncStatusProvider),
                      language: language,
                      onSync: () =>
                          ref.read(scanHistoryProvider.notifier).syncNow(),
                    ),
                ],
              ),
              const SizedBox(height: 8),
              Text(
                ref.watch(currentUserNameProvider),
                style: const TextStyle(
                  color: AppColors.navy,
                  fontWeight: FontWeight.w800,
                ),
              ),
              if (ref.watch(currentUserEmailProvider).isNotEmpty)
                Text(
                  ref.watch(currentUserEmailProvider),
                  style: const TextStyle(
                    color: AppColors.caption,
                    fontSize: 12,
                  ),
                ),
              const SizedBox(height: 8),
              OutlinedButton.icon(
                onPressed:
                    ref.watch(syncStatusProvider).phase == SyncPhase.syncing
                    ? null
                    : () => ref.read(scanHistoryProvider.notifier).syncNow(),
                icon: const Icon(Icons.sync),
                label: Text(AppStrings.tr(language, 'sync_now')),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        LayoutBuilder(
          builder: (context, constraints) {
            final languageCard = OcuCard(
              padding: 10,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Icon(Icons.language, color: AppColors.royalBlue),
                  const SizedBox(height: 8),
                  Text(
                    AppStrings.tr(language, 'language'),
                    style: const TextStyle(
                      color: AppColors.navy,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  DropdownButtonHideUnderline(
                    child: DropdownButton<String>(
                      dropdownColor: Colors.white,
                      value: ref.watch(languageProvider),
                      isExpanded: true,
                      iconEnabledColor: AppColors.royalBlue,
                      style: const TextStyle(color: AppColors.navy),
                      items: const [
                        DropdownMenuItem(value: 'en', child: Text('English')),
                        DropdownMenuItem(value: 'ur', child: Text('اردو')),
                        DropdownMenuItem(value: 'pa', child: Text('پنجابی')),
                        DropdownMenuItem(value: 'ps', child: Text('پښتو')),
                        DropdownMenuItem(value: 'sd', child: Text('سنڌي')),
                      ],
                      onChanged: (value) async {
                        if (value == null) return;
                        await ref
                            .read(languageProvider.notifier)
                            .setValue(value);
                        await ref.read(voiceNameProvider.notifier).setValue('');
                        final status = await TtsService.instance.initialize(
                          language: value,
                          speed: ref.read(speechSpeedProvider),
                        );
                        if (!context.mounted) return;
                        if (!status.languageAvailable) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text(
                                AppStrings.tr(
                                  value,
                                  'language_voice_unavailable',
                                ),
                              ),
                            ),
                          );
                        }
                      },
                    ),
                  ),
                ],
              ),
            );
            final modelCard = OcuCard(
              padding: 10,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Icon(Icons.memory, color: AppColors.pass),
                  const SizedBox(height: 8),
                  Text(
                    AppStrings.tr(language, 'diagnostic_engine'),
                    style: const TextStyle(
                      color: AppColors.navy,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 8),
                  const StatusChip('ONNX', color: AppColors.pass),
                  const SizedBox(height: 5),
                  Text(
                    AppStrings.tr(language, 'screening_model_detail'),
                    style: TextStyle(color: AppColors.caption, fontSize: 12),
                  ),
                ],
              ),
            );
            if (constraints.maxWidth < 320) {
              return Column(
                children: [languageCard, const SizedBox(height: 10), modelCard],
              );
            }
            return Row(
              children: [
                Expanded(child: languageCard),
                const SizedBox(width: 10),
                Expanded(child: modelCard),
              ],
            );
          },
        ),
        const SizedBox(height: 12),
        OcuCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const Icon(Icons.text_fields, color: AppColors.royalBlue),
                  const SizedBox(width: 8),
                  SectionTitle(
                    AppStrings.tr(ref.watch(languageProvider), 'text_size'),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                children: [
                  _sizePill(ref, 'small', .90),
                  _sizePill(ref, 'medium', 1),
                  _sizePill(ref, 'large', 1.18),
                ],
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 4,
                children: [
                  TextButton(
                    onPressed: () => _showAdaptiveDialog(context, ref),
                    child: Text(
                      AppStrings.tr(language, 'adaptive_display_button'),
                    ),
                  ),
                  if (ref.watch(displaySettingsProvider).relaxed ||
                      ref.watch(displaySettingsProvider).highContrast ||
                      ref.watch(displaySettingsProvider).brightness != null)
                    TextButton(
                      onPressed: () async {
                        try {
                          await SessionSync.resetStandardDisplay(ref);
                          if (context.mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(
                                content: Text(
                                  AppStrings.tr(
                                    ref.read(languageProvider),
                                    'standard_restored',
                                  ),
                                ),
                              ),
                            );
                          }
                        } catch (error) {
                          if (context.mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(
                                content: Text(
                                  AppStrings.format(
                                    ref.read(languageProvider),
                                    'brightness_failed',
                                    {'error': error.toString()},
                                  ),
                                ),
                              ),
                            );
                          }
                        }
                      },
                      child: Text(AppStrings.tr(language, 'reset_standard')),
                    ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        OcuCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const Icon(Icons.record_voice_over, color: AppColors.sky),
                  const SizedBox(width: 8),
                  SectionTitle(
                    AppStrings.tr(
                      ref.watch(languageProvider),
                      'voice_advisory',
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(
                  AppStrings.tr(ref.watch(languageProvider), 'voice_advisory'),
                ),
                subtitle: Text(
                  ref.watch(voiceNameProvider).isEmpty
                      ? AppStrings.tr(
                          ref.watch(languageProvider),
                          'device_default',
                        )
                      : ref.watch(voiceNameProvider).split('::').last,
                ),
              ),
              OutlinedButton.icon(
                onPressed: () async {
                  final voices = await TtsService.instance.getVoices();
                  if (!context.mounted) return;
                  final language = ref.read(languageProvider);
                  final matchingVoices = voices
                      .where((voice) => voice.supports(language))
                      .toList();
                  if (matchingVoices.isEmpty) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text(
                          AppStrings.tr(language, 'profile_voice_setup'),
                        ),
                      ),
                    );
                    return;
                  }
                  showModalBottomSheet<void>(
                    context: context,
                    builder: (sheetContext) => SafeArea(
                      child: ListView(
                        shrinkWrap: true,
                        children: matchingVoices
                            .map(
                              (voice) => ListTile(
                                title: Text(voice.name),
                                subtitle: Text(voice.locale),
                                onTap: () async {
                                  await ref
                                      .read(voiceNameProvider.notifier)
                                      .setValue(voice.id);
                                  final status = await TtsService.instance
                                      .initialize(
                                        language: language,
                                        speed: ref.read(speechSpeedProvider),
                                        voiceName: voice.id,
                                      );
                                  if (!sheetContext.mounted) return;
                                  Navigator.pop(sheetContext);
                                  if (!status.voiceAvailable &&
                                      context.mounted) {
                                    ScaffoldMessenger.of(context).showSnackBar(
                                      SnackBar(
                                        content: Text(
                                          AppStrings.tr(
                                            language,
                                            'voice_unavailable',
                                          ),
                                        ),
                                      ),
                                    );
                                  }
                                },
                              ),
                            )
                            .toList(),
                      ),
                    ),
                  );
                },
                icon: const Icon(Icons.manage_accounts_outlined),
                label: Text(
                  AppStrings.tr(
                    ref.watch(languageProvider),
                    'available_voices',
                  ),
                ),
              ),
              const SizedBox(height: 10),
              DropdownButtonFormField<String>(
                initialValue: ref.watch(languageProvider),
                decoration: InputDecoration(
                  labelText: AppStrings.tr(
                    ref.watch(languageProvider),
                    'voice_language',
                  ),
                  border: const OutlineInputBorder(),
                ),
                items: const [
                  DropdownMenuItem(value: 'en', child: Text('English')),
                  DropdownMenuItem(value: 'ur', child: Text('اردو')),
                  DropdownMenuItem(value: 'pa', child: Text('پنجابی')),
                  DropdownMenuItem(value: 'ps', child: Text('پښتو')),
                  DropdownMenuItem(value: 'sd', child: Text('سنڌي')),
                ],
                onChanged: (value) async {
                  if (value == null) return;
                  await ref.read(languageProvider.notifier).setValue(value);
                  await ref.read(voiceNameProvider.notifier).setValue('');
                  final status = await TtsService.instance.initialize(
                    language: value,
                    speed: ref.read(speechSpeedProvider),
                  );
                  if (!status.languageAvailable && context.mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text(
                          AppStrings.tr(value, 'language_voice_unavailable'),
                        ),
                      ),
                    );
                  }
                },
              ),
              const SizedBox(height: 10),
              Text(AppStrings.tr(ref.watch(languageProvider), 'speech_speed')),
              const SizedBox(height: 6),
              Wrap(
                spacing: 8,
                children: [
                  for (final value in const [0.5, 0.75, 1.0, 1.25])
                    ChoiceChip(
                      label: Text('${value}x'),
                      selected: speed == value,
                      selectedColor: AppColors.royalBlue,
                      labelStyle: TextStyle(
                        color: speed == value ? Colors.white : AppColors.navy,
                      ),
                      onSelected: (_) async {
                        await ref
                            .read(speechSpeedProvider.notifier)
                            .setValue(value);
                        await TtsService.instance.initialize(
                          language: ref.read(languageProvider),
                          speed: value,
                          voiceName: ref.read(voiceNameProvider),
                        );
                      },
                    ),
                ],
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(AppStrings.tr(language, 'auto_speak_diagnosis')),
                value: autoSpeak,
                activeThumbColor: AppColors.royalBlue,
                onChanged: (value) => SessionSync.saveBoolSetting(
                  ref,
                  provider: autoSpeakProvider,
                  prefsKey: 'autoSpeak',
                  cloudField: 'autoSpeak',
                  value: value,
                ),
              ),
              OutlinedButton.icon(
                onPressed: () async {
                  final language = ref.read(languageProvider);
                  final status = await TtsService.instance.initialize(
                    language: language,
                    speed: speed,
                    voiceName: ref.read(voiceNameProvider),
                  );
                  if (!status.languageAvailable && context.mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text(
                          AppStrings.tr(language, 'language_voice_unavailable'),
                        ),
                      ),
                    );
                    return;
                  }
                  await TtsService.instance.speak(
                    AppStrings.tr(language, 'test_voice_text'),
                  );
                },
                icon: const Icon(Icons.play_arrow),
                label: Text(
                  AppStrings.tr(ref.watch(languageProvider), 'test_voice'),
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
              Row(
                children: [
                  const Icon(
                    Icons.center_focus_strong,
                    color: AppColors.royalBlue,
                  ),
                  const SizedBox(width: 8),
                  SectionTitle(AppStrings.tr(language, 'scanner_alerts')),
                ],
              ),
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(AppStrings.tr(language, 'default_location')),
                subtitle: Text(ref.watch(cityProvider)),
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    IconButton(
                      tooltip: AppStrings.tr(language, 'use_current_location'),
                      icon: const Icon(
                        Icons.my_location,
                        color: AppColors.royalBlue,
                      ),
                      onPressed: () async {
                        try {
                          final detected =
                              await LocationService.detectCurrentLocation(
                                requestPermission: true,
                                language: language,
                              );
                          await SessionSync.saveLocation(
                            ref,
                            latitude: detected.latitude,
                            longitude: detected.longitude,
                            label: detected.label,
                          );
                        } on LocationException catch (error) {
                          if (!context.mounted) return;
                          final key = switch (error.issue) {
                            LocationIssue.gpsDisabled => 'gps_disabled',
                            LocationIssue.permissionRequired ||
                            LocationIssue.permissionDeniedForever =>
                              'location_permission_required',
                          };
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text(AppStrings.tr(language, key)),
                            ),
                          );
                        } catch (_) {
                          if (!context.mounted) return;
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text(
                                AppStrings.tr(
                                  language,
                                  'location_search_failed',
                                ),
                              ),
                            ),
                          );
                        }
                      },
                    ),
                    const Icon(Icons.chevron_right),
                  ],
                ),
                onTap: () => _pickCity(context, ref),
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(AppStrings.tr(language, 'photo_framing_guide')),
                value: framing,
                activeThumbColor: AppColors.royalBlue,
                onChanged: (value) => SessionSync.saveBoolSetting(
                  ref,
                  provider: framingGuideProvider,
                  prefsKey: 'framingGuide',
                  cloudField: 'framingGuide',
                  value: value,
                ),
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(AppStrings.tr(language, 'regional_alerts')),
                subtitle: Text(AppStrings.tr(language, 'regional_alerts_desc')),
                value: alerts,
                activeThumbColor: AppColors.royalBlue,
                onChanged: (value) => SessionSync.saveBoolSetting(
                  ref,
                  provider: alertsEnabledProvider,
                  prefsKey: 'alertsEnabled',
                  cloudField: 'alertsEnabled',
                  value: value,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        OcuCard(
          child: Column(
            children: [
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(AppStrings.tr(language, 'storage_cache')),
                trailing: TextButton(
                  onPressed: () => ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text(AppStrings.tr(language, 'cache_cleared')),
                    ),
                  ),
                  child: Text(
                    AppStrings.tr(language, 'clear'),
                    style: const TextStyle(
                      color: AppColors.severe,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
              ),
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(AppStrings.tr(language, 'about_ocushield')),
                trailing: const Icon(Icons.info_outline),
                onTap: () => showAboutDialog(
                  context: context,
                  applicationName: 'OcuShield',
                  applicationVersion: 'v1.0',
                  applicationLegalese: 'Preventive screening and ergonomic support tool. Not a clinical diagnosis.',
                ),
              ),
              const SizedBox(height: 8),
              OutlinedButton(
                onPressed: () async {
                  await SessionSync.signOut(ref);
                  if (context.mounted) context.go('/login');
                },
                style: OutlinedButton.styleFrom(
                  foregroundColor: AppColors.severe,
                  minimumSize: const Size.fromHeight(48),
                ),
                child: Text(AppStrings.tr(language, 'sign_out')),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _sizePill(WidgetRef ref, String label, double scale) {
    final selected = ref.watch(displaySettingsProvider).fontScale == scale;
    final language = ref.watch(languageProvider);
    return ChoiceChip(
      label: Text(AppStrings.tr(language, label)),
      selected: selected,
      selectedColor: AppColors.royalBlue,
      labelStyle: TextStyle(color: selected ? Colors.white : AppColors.navy),
      onSelected: (_) =>
          ref.read(displaySettingsProvider.notifier).setFontScale(scale),
    );
  }

  void _pickCity(BuildContext context, WidgetRef ref) {
    context.push('/location');
  }

  void _showAdaptiveDialog(BuildContext context, WidgetRef ref) {
    final language = ref.read(languageProvider);
    showDialog<void>(
      context: context,
      builder: (_) => AlertDialog(
        title: Text(AppStrings.tr(language, 'adaptive_display')),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(AppStrings.tr(language, 'adaptive_display_desc')),
            const SizedBox(height: 8),
            Text(AppStrings.tr(language, 'font_adjust')),
            Text(AppStrings.tr(language, 'spacing_adjust')),
            Text(AppStrings.tr(language, 'contrast_adjust')),
            Text(AppStrings.tr(language, 'brightness_adjust')),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(AppStrings.tr(language, 'keep_current')),
          ),
          FilledButton(
            onPressed: () async {
              try {
                await SessionSync.applyApprovedAdaptiveDisplay(ref);
                if (context.mounted) {
                  Navigator.pop(context);
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text(
                        AppStrings.tr(
                          ref.read(languageProvider),
                          'adaptive_applied',
                        ),
                      ),
                    ),
                  );
                }
              } catch (error) {
                if (context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text(
                        AppStrings.format(
                          ref.read(languageProvider),
                          'brightness_failed',
                          {'error': error.toString()},
                        ),
                      ),
                    ),
                  );
                }
              }
            },
            child: Text(AppStrings.tr(language, 'approve_apply')),
          ),
        ],
      ),
    );
  }
}

class _SyncStatusBadge extends StatelessWidget {
  const _SyncStatusBadge({
    required this.status,
    required this.language,
    required this.onSync,
  });

  final SyncStatusState status;
  final String language;
  final VoidCallback onSync;

  @override
  Widget build(BuildContext context) {
    final (String label, Color color) = switch (status.phase) {
      SyncPhase.syncing => (AppStrings.tr(language, 'syncing'), AppColors.sky),
      SyncPhase.synced => (AppStrings.tr(language, 'synced'), AppColors.pass),
      SyncPhase.pending => (
        AppStrings.format(language, 'sync_pending', {
          'count': status.pendingCount.toString(),
        }),
        AppColors.warning,
      ),
      SyncPhase.error => (
        AppStrings.tr(language, 'sync_failed'),
        AppColors.severe,
      ),
      SyncPhase.idle => (
        AppStrings.tr(language, 'cloud_sync'),
        AppColors.caption,
      ),
    };

    return InkWell(
      onTap: status.phase == SyncPhase.syncing ? null : onSync,
      borderRadius: BorderRadius.circular(16),
      child: StatusChip(label, color: color),
    );
  }
}

class _RegionalEyeAlertCard extends ConsumerWidget {
  const _RegionalEyeAlertCard();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final language = ref.watch(languageProvider);
    final area = ref.watch(cityProvider);
    final lat = ref.watch(latitudeProvider);
    final lon = ref.watch(longitudeProvider);

    if (lat == null || lon == null) {
      return OcuCard(
        child: Row(
          children: [
            const Icon(Icons.location_off_outlined, color: AppColors.warning),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                AppStrings.tr(language, 'regional_alert_no_location'),
                style: const TextStyle(height: 1.35),
              ),
            ),
            IconButton(
              tooltip: AppStrings.tr(language, 'use_current_location'),
              icon: const Icon(Icons.my_location, color: AppColors.royalBlue),
              onPressed: () => context.push('/location'),
            ),
          ],
        ),
      );
    }

    final advisoryAsync = ref.watch(regionalAdvisoryProvider);
    return advisoryAsync.when(
      loading: () => OcuCard(
        child: Row(
          children: [
            const SizedBox(
              width: 20,
              height: 20,
              child: CircularProgressIndicator(strokeWidth: 2),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                AppStrings.format(language, 'regional_alert_loading', {
                  'area': area,
                }),
                style: const TextStyle(height: 1.35),
              ),
            ),
          ],
        ),
      ),
      error: (_, _) => OcuCard(
        child: Row(
          children: [
            const Icon(Icons.warning_amber_rounded, color: AppColors.warning),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                AppStrings.format(language, 'regional_alert_offline', {
                  'area': area,
                }),
                style: const TextStyle(height: 1.35),
              ),
            ),
            IconButton(
              tooltip: AppStrings.tr(language, 'sync_now'),
              icon: const Icon(Icons.refresh, color: AppColors.royalBlue),
              onPressed: () => ref.invalidate(regionalAdvisoryProvider),
            ),
          ],
        ),
      ),
      data: (advisory) {
        if (advisory == null) return const SizedBox.shrink();
        final (
          IconData icon,
          Color color,
          String key,
        ) = switch (advisory.condition) {
          EnvironmentalCondition.dryness => (
            Icons.water_drop_outlined,
            AppColors.warning,
            'regional_alert_dryness',
          ),
          EnvironmentalCondition.highHumidity => (
            Icons.grain,
            AppColors.sky,
            'regional_alert_humidity',
          ),
          EnvironmentalCondition.windyDust => (
            Icons.air,
            AppColors.warning,
            'regional_alert_wind',
          ),
          EnvironmentalCondition.highUv => (
            Icons.wb_sunny_outlined,
            AppColors.severe,
            'regional_alert_uv',
          ),
          EnvironmentalCondition.balanced => (
            Icons.shield_outlined,
            AppColors.pass,
            'regional_alert_balanced',
          ),
        };
        final message = AppStrings.format(language, key, {
          'area': advisory.areaLabel,
          'humidity': advisory.humidityPercent.toString(),
          'temp': advisory.temperatureC.toStringAsFixed(0),
          'wind': advisory.windSpeedKmh.toStringAsFixed(0),
          'uv': advisory.uvIndex.toStringAsFixed(1),
        });
        return OcuCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(icon, color: color),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      AppStrings.tr(language, 'regional_alert_title'),
                      style: const TextStyle(
                        color: AppColors.navy,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                  StatusChip(
                    '${advisory.humidityPercent}% · ${advisory.temperatureC.toStringAsFixed(0)}°C',
                    color: color,
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Text(message, style: const TextStyle(height: 1.4)),
            ],
          ),
        );
      },
    );
  }
}
