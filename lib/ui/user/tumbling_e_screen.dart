import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:go_router/go_router.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/localization.dart';
import '../../core/theme.dart';
import '../../providers/app_providers.dart';
import '../../services/tts_service.dart';
import '../widgets.dart';

class TumblingEScreen extends ConsumerStatefulWidget {
  const TumblingEScreen({super.key, this.extra});
  final Object? extra;

  @override
  ConsumerState<TumblingEScreen> createState() => _TumblingEScreenState();
}

class _TumblingEScreenState extends ConsumerState<TumblingEScreen> {
  static const levels = [
    (key: 'large', size: 180.0),
    (key: 'medium', size: 130.0),
    (key: 'small', size: 90.0),
    (key: 'very_small', size: 62.0),
  ];
  static const directions = ['right', 'down', 'left', 'up'];
  int levelIndex = 0;
  int trialIndex = 0;
  int correctAtLevel = 0;
  int? lastPassedLevel;
  bool saving = false;
  bool completed = false;
  late String eye;
  String? outcome;

  @override
  void initState() {
    super.initState();
    final extra = widget.extra is Map
        ? Map<String, dynamic>.from(widget.extra! as Map)
        : <String, dynamic>{};
    eye = extra['eye']?.toString() == 'Right Eye' ? 'Right Eye' : 'Left Eye';
    unawaited(_speak());
  }

  Future<void> _speak() async {
    final language = ref.read(languageProvider);
    try {
      await TtsService.instance.initialize(
        language: language,
        speed: ref.read(speechSpeedProvider),
        voiceName: ref.read(voiceNameProvider),
      );
      await TtsService.instance.speak(
        AppStrings.format(language, 'acuity_prompt', {
          'level': AppStrings.tr(
            language,
            'near_test_level_${levels[levelIndex].key}',
          ),
        }),
      );
    } catch (error) {
      debugPrint('Tumbling E voice prompt failed: $error');
    }
  }

  double get _angle {
    final direction = directions[trialIndex];
    return switch (direction) {
      'right' => 0,
      'down' => 1.57079632679,
      'left' => 3.14159265359,
      _ => 4.71238898038,
    };
  }

  Future<void> _answer(String direction) async {
    if (saving || completed) return;
    if (direction == directions[trialIndex]) correctAtLevel++;
    if (trialIndex < directions.length - 1) {
      setState(() => trialIndex++);
      await _speak();
      return;
    }

    if (correctAtLevel >= 3) {
      lastPassedLevel = levelIndex;
      if (levelIndex == levels.length - 1) {
        await _saveResult();
        return;
      }
      setState(() {
        levelIndex++;
        trialIndex = 0;
        correctAtLevel = 0;
      });
      await _speak();
      return;
    }
    await _saveResult();
  }

  Future<void> _saveResult() async {
    if (saving || completed) return;
    setState(() => saving = true);
    final language = ref.read(languageProvider);
    final passed = lastPassedLevel == null ? null : levels[lastPassedLevel!];
    final passedLabel = passed == null
        ? null
        : AppStrings.tr(language, 'near_test_level_${passed.key}');
    final result = passedLabel == null
        ? AppStrings.tr(language, 'acuity_no_tier')
        : AppStrings.format(language, 'acuity_passed_tier', {
            'level': passedLabel,
          });
    try {
      await ref
          .read(scanHistoryProvider.notifier)
          .add(
            ScanRecord(
              id: createScanId(),
              dateTime: DateTime.now(),
              testType: 'Tumbling E',
              eye: eye,
              result: passed == null
                  ? 'No display tier passed'
                  : 'Self-reported tier: ${passed.key}',
              measurement: passed == null
                  ? 'No tier passed at the displayed sizes; uncalibrated'
                  : 'Display tier ${passed.key}; ${passed.size.toInt()} logical px; not physically calibrated',
              status: 'completed',
            ),
          );
      if (mounted) {
        setState(() {
          completed = true;
          outcome = result;
        });
      }
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              AppStrings.format(language, 'scan_not_saved', {
                'error': error.toString(),
              }),
            ),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final language = ref.watch(languageProvider);
    final level = levels[levelIndex];
    final eyeLabel = AppStrings.tr(
      language,
      eye == 'Left Eye' ? 'left_eye' : 'right_eye',
    );
    return Scaffold(
      appBar: AppBar(
        title: Text(AppStrings.tr(language, 'tumbling_test_title')),
        leading: IconButton(
          onPressed: () => context.pop(),
          tooltip: AppStrings.tr(language, 'back'),
          icon: const Icon(Icons.arrow_back),
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          if (completed)
            OcuCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SectionTitle(AppStrings.tr(language, 'tumbling_test_title')),
                  const SizedBox(height: 8),
                  Text('$eyeLabel: $outcome'),
                  const SizedBox(height: 8),
                  Text(
                    AppStrings.tr(language, 'vision_test_disclaimer'),
                    style: const TextStyle(
                      color: AppColors.caption,
                      fontSize: 12,
                    ),
                  ),
                  const SizedBox(height: 12),
                  FilledButton(
                    onPressed: () {
                      final returnToCaller =
                          widget.extra is Map &&
                          (widget.extra! as Map)['returnToCaller'] == true;
                      if (returnToCaller && context.canPop()) {
                        context.pop(outcome);
                      } else {
                        context.go('/app');
                      }
                    },
                    child: Text(
                      AppStrings.tr(
                        language,
                        (widget.extra is Map &&
                                (widget.extra! as Map)['returnToCaller'] ==
                                    true)
                            ? 'back_to_results'
                            : 'back_home',
                      ),
                    ),
                  ),
                ],
              ),
            )
          else ...[
            Text(AppStrings.tr(language, 'choose_test_eye')),
            const SizedBox(height: 8),
            SegmentedButton<String>(
              segments: [
                ButtonSegment(
                  value: 'Left Eye',
                  label: Text(AppStrings.tr(language, 'left_eye')),
                ),
                ButtonSegment(
                  value: 'Right Eye',
                  label: Text(AppStrings.tr(language, 'right_eye')),
                ),
              ],
              selected: {eye},
              onSelectionChanged: (value) {
                if (value.first == eye || saving) return;
                setState(() {
                  eye = value.first;
                  levelIndex = 0;
                  trialIndex = 0;
                  correctAtLevel = 0;
                  lastPassedLevel = null;
                });
              },
            ),
            const SizedBox(height: 12),
            OcuCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SectionTitle(
                    '$eyeLabel • ${AppStrings.format(language, 'acuity_level', {'level': AppStrings.tr(language, 'near_test_level_${level.key}')})}',
                  ),
                  const SizedBox(height: 8),
                  Text(AppStrings.tr(language, 'acuity_instructions')),
                  const SizedBox(height: 8),
                  Text(
                    AppStrings.format(language, 'acuity_trial', {
                      'trial': '${trialIndex + 1}',
                    }),
                    style: const TextStyle(color: AppColors.caption),
                  ),
                  const SizedBox(height: 18),
                  Center(
                    child: MediaQuery.withNoTextScaling(
                      child: Transform.rotate(
                        angle: _angle,
                        child: Text(
                          'E',
                          style: TextStyle(
                            color: AppColors.navy,
                            fontSize: level.size,
                            fontWeight: FontWeight.w900,
                            height: 1,
                          ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 18),
                  GridView.count(
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    crossAxisCount: 2,
                    mainAxisSpacing: 8,
                    crossAxisSpacing: 8,
                    childAspectRatio: 2.5,
                    children: [
                      _directionButton(Icons.arrow_upward, 'up'),
                      _directionButton(Icons.arrow_downward, 'down'),
                      _directionButton(Icons.arrow_back, 'left'),
                      _directionButton(Icons.arrow_forward, 'right'),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Text(
                    AppStrings.tr(language, 'vision_test_disclaimer'),
                    style: const TextStyle(
                      color: AppColors.caption,
                      fontSize: 12,
                    ),
                  ),
                  if (saving)
                    const Padding(
                      padding: EdgeInsets.only(top: 8),
                      child: LinearProgressIndicator(),
                    ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _directionButton(IconData icon, String label) {
    return OutlinedButton.icon(
      onPressed: saving ? null : () => _answer(label),
      icon: Icon(
        icon,
        color: AppColors.royalBlue,
        textDirection: TextDirection.ltr,
      ),
      label: Text(AppStrings.tr(ref.watch(languageProvider), label)),
    );
  }
}
