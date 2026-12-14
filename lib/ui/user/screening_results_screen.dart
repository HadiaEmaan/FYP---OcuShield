import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/localization.dart';
import '../../core/theme.dart';
import '../../providers/app_providers.dart';
import '../../providers/session_sync.dart';
import '../../services/tts_service.dart';
import '../../services/screening_classification.dart';
import '../widgets.dart';
import 'vision_test_selector.dart';

class ScreeningResultsScreen extends ConsumerStatefulWidget {
  const ScreeningResultsScreen({super.key, this.extra});
  final Object? extra;

  @override
  ConsumerState<ScreeningResultsScreen> createState() =>
      _ScreeningResultsScreenState();
}

class _ScreeningResultsScreenState
    extends ConsumerState<ScreeningResultsScreen> {
  bool paused = false;
  late String leftResult;
  late String rightResult;
  late final DateTime _openedAt = DateTime.now();

  @override
  void initState() {
    super.initState();
    final extra = widget.extra is Map
        ? Map<String, dynamic>.from(widget.extra! as Map)
        : <String, dynamic>{};
    leftResult = ScreeningClassifier.displayLabel(
      extra['left']?.toString() ?? 'Not Measured',
    );
    rightResult = ScreeningClassifier.displayLabel(
      extra['right']?.toString() ?? 'Not Measured',
    );
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (ref.read(autoSpeakProvider)) speak();
    });
  }

  Future<void> speak() async {
    await TtsService.instance.initialize(
      language: ref.read(languageProvider),
      speed: ref.read(speechSpeedProvider),
      voiceName: ref.read(voiceNameProvider),
    );
    await TtsService.instance.speak(
      AppStrings.format(
        ref.read(languageProvider),
        'screening_results_speech',
        {'left': leftResult, 'right': rightResult},
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final extra = widget.extra is Map
        ? Map<String, dynamic>.from(widget.extra! as Map)
        : <String, dynamic>{};
    final language = ref.watch(languageProvider);
    final left = leftResult;
    final right = rightResult;
    final records = ref.watch(scanHistoryProvider);
    final sessionAcuityRecords = records
        .where(
          (r) =>
              (r.testType == 'Tumbling E' || r.testType == 'Near Vision') &&
              !r.dateTime.isBefore(_openedAt),
        )
        .toList();
    final String acuity;
    final bool acuityMeasured;
    if (sessionAcuityRecords.isNotEmpty) {
      final latest = sessionAcuityRecords.first;
      final eyeTag = AppStrings.tr(
        language,
        latest.eye == 'Left Eye' ? 'left_eye' : 'right_eye',
      );
      acuity = '$eyeTag: ${latest.result}';
      acuityMeasured = true;
    } else if (extra['acuity'] != null &&
        extra['acuity'].toString().trim().isNotEmpty) {
      acuity = extra['acuity'].toString();
      acuityMeasured = true;
    } else {
      acuity = AppStrings.tr(language, 'scan_result_not_measured');
      acuityMeasured = false;
    }
    final needsAdvisory = [left, right].any(
      (value) =>
          ScreeningClassifier.fromModelLabel(value) ==
          ScreeningClassification.rednessDetected,
    );

    return Scaffold(
      appBar: AppBar(title: Text(AppStrings.tr(language, 'screening_results'))),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Row(
            children: [
              Expanded(
                child: _eyeCard(
                  AppStrings.tr(language, 'left_eye'),
                  left,
                  language,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _eyeCard(
                  AppStrings.tr(language, 'right_eye'),
                  right,
                  language,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Card(
            child: InkWell(
              borderRadius: BorderRadius.circular(16),
              onTap: () =>
                  showVisionTestSelection(context, ref, returnToCaller: true),
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Expanded(
                          child: SectionTitle(
                            AppStrings.tr(language, 'visual_acuity'),
                          ),
                        ),
                        const SizedBox(width: 8),
                        StatusChip(
                          acuityMeasured
                              ? acuity
                              : AppStrings.tr(
                                  language,
                                  'scan_result_not_measured',
                                ),
                          color: acuityMeasured
                              ? AppColors.royalBlue
                              : AppColors.warning,
                        ),
                        const SizedBox(width: 4),
                        const Icon(
                          Icons.chevron_right,
                          color: AppColors.royalBlue,
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Text(
                      AppStrings.tr(language, 'tap_to_test'),
                      style: const TextStyle(
                        color: AppColors.caption,
                        fontSize: 12,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(height: 12),
          OcuCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SectionTitle(AppStrings.tr(language, 'plain_language_advice')),
                const SizedBox(height: 8),
                Text(AppStrings.tr(language, 'eye_rest_advice')),
              ],
            ),
          ),
          if (needsAdvisory) ...[
            const SizedBox(height: 12),
            OcuCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const Icon(
                        Icons.medical_services_outlined,
                        color: AppColors.sky,
                      ),
                      const SizedBox(width: 8),
                      SectionTitle(
                        AppStrings.tr(language, 'optometrist_advisory'),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Text(AppStrings.tr(language, 'optometrist_recommend')),
                  const SizedBox(height: 8),
                  Text(
                    AppStrings.tr(language, 'screening_disclaimer'),
                    style: TextStyle(
                      color: AppColors.caption,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
            ),
          ],
          const SizedBox(height: 12),
          OcuCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SectionTitle(AppStrings.tr(language, 'voice_accessibility')),
                const SizedBox(height: 8),
                Row(
                  children: [
                    IconButton(
                      onPressed: speak,
                      icon: const Icon(
                        Icons.play_arrow,
                        color: AppColors.royalBlue,
                      ),
                    ),
                    IconButton(
                      onPressed: () async {
                        if (paused) {
                          await speak();
                        } else {
                          await TtsService.instance.stop();
                        }
                        setState(() => paused = !paused);
                      },
                      icon: Icon(paused ? Icons.play_circle : Icons.pause),
                    ),
                    IconButton(
                      onPressed: speak,
                      icon: const Icon(Icons.replay),
                    ),
                    const Spacer(),
                    Text(
                      AppStrings.tr(language, 'device_voice'),
                      style: TextStyle(color: AppColors.caption),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          FilledButton(
            onPressed: () => _showAdaptiveApproval(context),
            child: Text(AppStrings.tr(language, 'review_adaptive')),
          ),
          TextButton(
            onPressed: () => context.go('/app'),
            child: Text(AppStrings.tr(language, 'back_home')),
          ),
        ],
      ),
    );
  }

  Widget _eyeCard(String eye, String grade, String language) {
    final classification = ScreeningClassifier.fromModelLabel(grade);
    final displayGrade = switch (classification) {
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
    final color = classification == ScreeningClassification.normal
        ? AppColors.pass
        : classification == ScreeningClassification.rednessDetected
        ? AppColors.warning
        : AppColors.caption;
    return OcuCard(
      child: Column(
        children: [
          Text(eye, style: const TextStyle(color: AppColors.caption)),
          const SizedBox(height: 8),
          StatusChip(displayGrade, color: color),
        ],
      ),
    );
  }

  void _showAdaptiveApproval(BuildContext context) {
    final language = ref.read(languageProvider);
    showDialog<void>(
      context: context,
      builder: (_) => AlertDialog(
        title: Text(AppStrings.tr(language, 'adaptive_approval')),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(AppStrings.tr(language, 'current_recommended')),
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
            child: Text(
              AppStrings.tr(ref.read(languageProvider), 'keep_current'),
            ),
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
                        AppStrings.format(language, 'brightness_failed', {
                          'error': error.toString(),
                        }),
                      ),
                    ),
                  );
                }
              }
            },
            child: Text(
              AppStrings.tr(ref.read(languageProvider), 'approve_apply'),
            ),
          ),
        ],
      ),
    );
  }
}
