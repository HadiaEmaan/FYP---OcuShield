import 'package:go_router/go_router.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/localization.dart';
import '../../core/theme.dart';
import '../../providers/app_providers.dart';
import '../widgets.dart';

class NearVisionTestScreen extends ConsumerStatefulWidget {
  const NearVisionTestScreen({super.key, this.extra});

  final Object? extra;

  @override
  ConsumerState<NearVisionTestScreen> createState() =>
      _NearVisionTestScreenState();
}

class _NearVisionTestScreenState extends ConsumerState<NearVisionTestScreen> {
  static const _levels = [
    (key: 'large', fontSize: 42.0),
    (key: 'medium', fontSize: 32.0),
    (key: 'small', fontSize: 24.0),
    (key: 'very_small', fontSize: 18.0),
    (key: 'extra_small', fontSize: 14.0),
  ];

  late String eye;
  int levelIndex = 0;
  int? lastReadableIndex;
  bool saving = false;
  bool completed = false;
  String? outcome;

  @override
  void initState() {
    super.initState();
    final extra = widget.extra is Map
        ? Map<String, dynamic>.from(widget.extra! as Map)
        : <String, dynamic>{};
    eye = extra['eye']?.toString() == 'Right Eye' ? 'Right Eye' : 'Left Eye';
  }

  Future<void> _recordResponse({required bool readable}) async {
    if (saving || completed) return;
    if (readable) lastReadableIndex = levelIndex;
    if (readable && levelIndex < _levels.length - 1) {
      setState(() => levelIndex++);
      return;
    }
    await _finish();
  }

  Future<void> _finish() async {
    if (saving || completed) return;
    setState(() => saving = true);
    final language = ref.read(languageProvider);
    final level = lastReadableIndex == null
        ? null
        : _levels[lastReadableIndex!];
    final levelLabel = level == null
        ? AppStrings.tr(language, 'scan_result_not_measured')
        : AppStrings.tr(language, 'near_test_level_${level.key}');
    final result = level == null
        ? AppStrings.tr(language, 'near_test_unmeasured')
        : AppStrings.format(language, 'near_test_result', {
            'level': levelLabel,
          });
    try {
      await ref
          .read(scanHistoryProvider.notifier)
          .add(
            ScanRecord(
              id: createScanId(),
              dateTime: DateTime.now(),
              testType: 'Near Vision',
              eye: eye,
              result: level == null
                  ? 'No readable size reported'
                  : 'Self-reported readable: ${level.key}',
              measurement: level == null
                  ? 'No display size reported readable; self-reported'
                  : 'Display tier ${level.key}; ${level.fontSize.toInt()} logical px; not physically calibrated',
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

  void _changeEye(String value) {
    if (eye == value || completed || saving) return;
    setState(() {
      eye = value;
      levelIndex = 0;
      lastReadableIndex = null;
    });
  }

  @override
  Widget build(BuildContext context) {
    final language = ref.watch(languageProvider);
    final level = _levels[levelIndex];
    final eyeLabel = AppStrings.tr(
      language,
      eye == 'Left Eye' ? 'left_eye' : 'right_eye',
    );
    return Scaffold(
      appBar: AppBar(
        title: Text(AppStrings.tr(language, 'near_test_title')),
        leading: IconButton(
          onPressed: () => context.pop(),
          tooltip: AppStrings.tr(language, 'back'),
          icon: const Icon(Icons.arrow_back),
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          if (!completed) ...[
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
              onSelectionChanged: (value) => _changeEye(value.first),
            ),
            const SizedBox(height: 12),
            OcuCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SectionTitle(
                    '$eyeLabel • ${levelIndex + 1}/${_levels.length}',
                  ),
                  const SizedBox(height: 8),
                  Text(AppStrings.tr(language, 'near_test_instructions')),
                  const SizedBox(height: 8),
                  Text(
                    AppStrings.format(language, 'near_test_level', {
                      'level': AppStrings.tr(
                        language,
                        'near_test_level_${level.key}',
                      ),
                    }),
                    style: const TextStyle(
                      color: AppColors.caption,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 20),
                  Center(
                    child: MediaQuery.withNoTextScaling(
                      child: Text(
                        AppStrings.tr(language, 'near_test_sentence'),
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: AppColors.navy,
                          fontSize: level.fontSize,
                          height: 1.25,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 20),
                  Text(
                    AppStrings.tr(language, 'vision_test_disclaimer'),
                    style: const TextStyle(
                      color: AppColors.caption,
                      fontSize: 12,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: saving
                        ? null
                        : () => _recordResponse(readable: false),
                    child: Text(
                      AppStrings.tr(language, 'near_test_unreadable'),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: FilledButton(
                    onPressed: saving
                        ? null
                        : () => _recordResponse(readable: true),
                    child: saving
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : Text(AppStrings.tr(language, 'near_test_readable')),
                  ),
                ),
              ],
            ),
          ] else
            OcuCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SectionTitle(AppStrings.tr(language, 'near_test_complete')),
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
            ),
        ],
      ),
    );
  }
}
