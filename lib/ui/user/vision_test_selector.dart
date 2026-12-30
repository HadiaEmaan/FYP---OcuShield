import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/localization.dart';
import '../../core/theme.dart';
import '../../providers/app_providers.dart';
import '../widgets.dart';

class _VisionTestOption {
  const _VisionTestOption({
    required this.titleKey,
    required this.descriptionKey,
    required this.purposeKey,
    this.route,
  });

  final String titleKey;
  final String descriptionKey;
  final String purposeKey;
  final String? route;

  bool get available => route != null;
}

const _visionTests = [
  _VisionTestOption(
    titleKey: 'tumbling_test_title',
    descriptionKey: 'tumbling_test_description',
    purposeKey: 'tumbling_test_purpose',
    route: '/tumbling-e',
  ),
  _VisionTestOption(
    titleKey: 'near_test_title',
    descriptionKey: 'near_test_description',
    purposeKey: 'near_test_purpose',
    route: '/near-vision',
  ),
  _VisionTestOption(
    titleKey: 'snellen_test_title',
    descriptionKey: 'snellen_test_description',
    purposeKey: 'snellen_unavailable',
  ),
  _VisionTestOption(
    titleKey: 'logmar_test_title',
    descriptionKey: 'logmar_test_description',
    purposeKey: 'logmar_unavailable',
  ),
  _VisionTestOption(
    titleKey: 'color_test_title',
    descriptionKey: 'color_test_description',
    purposeKey: 'color_test_unavailable',
  ),
  _VisionTestOption(
    titleKey: 'contrast_test_title',
    descriptionKey: 'contrast_test_description',
    purposeKey: 'contrast_test_unavailable',
  ),
  _VisionTestOption(
    titleKey: 'amsler_test_title',
    descriptionKey: 'amsler_test_description',
    purposeKey: 'amsler_test_unavailable',
  ),
];

Future<void> showVisionTestSelection(
  BuildContext context,
  WidgetRef ref, {
  bool returnToCaller = false,
}) async {
  final language = ref.read(languageProvider);
  var selectedEye = 'Left Eye';
  await showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (sheetContext) => FractionallySizedBox(
      heightFactor: 0.9,
      child: StatefulBuilder(
        builder: (sheetBuildContext, setState) => Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                AppStrings.tr(language, 'vision_test_selection'),
                style: const TextStyle(
                  color: AppColors.navy,
                  fontSize: 20,
                  fontWeight: FontWeight.w900,
                ),
              ),
              const SizedBox(height: 8),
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
                selected: {selectedEye},
                onSelectionChanged: (value) =>
                    setState(() => selectedEye = value.first),
              ),
              const SizedBox(height: 8),
              Expanded(
                child: ListView.separated(
                  itemCount: _visionTests.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 8),
                  itemBuilder: (context, index) {
                    final test = _visionTests[index];
                    return OcuCard(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            AppStrings.tr(language, test.titleKey),
                            style: const TextStyle(
                              color: AppColors.navy,
                              fontWeight: FontWeight.w800,
                              fontSize: 16,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(AppStrings.tr(language, test.descriptionKey)),
                          const SizedBox(height: 4),
                          Text(
                            AppStrings.tr(language, test.purposeKey),
                            style: const TextStyle(
                              color: AppColors.caption,
                              fontSize: 12,
                            ),
                          ),
                          const SizedBox(height: 8),
                          Align(
                            alignment: AlignmentDirectional.centerEnd,
                            child: FilledButton(
                              onPressed: test.available
                                  ? () {
                                      Navigator.pop(sheetContext);
                                      context.push(
                                        test.route!,
                                        extra: {
                                          'eye': selectedEye,
                                          if (returnToCaller)
                                            'returnToCaller': true,
                                        },
                                      );
                                    }
                                  : null,
                              child: Text(
                                AppStrings.tr(
                                  language,
                                  test.available
                                      ? 'start_test'
                                      : 'test_unavailable',
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}
