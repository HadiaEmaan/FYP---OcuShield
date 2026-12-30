import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:ocushield/core/theme.dart';
import 'package:ocushield/providers/app_providers.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('DisplaySettingsNotifier persists and clears brightness', () async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final notifier = DisplaySettingsNotifier(prefs);

    await notifier.apply(
      fontScale: 1.18,
      relaxed: true,
      highContrast: true,
      brightness: 0.62,
      syncCloud: false,
    );
    expect(notifier.state.fontScale, 1.18);
    expect(notifier.state.relaxed, isTrue);
    expect(notifier.state.highContrast, isTrue);
    expect(notifier.state.brightness, 0.62);
    expect(prefs.getDouble('adaptiveBrightness'), 0.62);

    await notifier.apply(
      fontScale: 1.0,
      relaxed: false,
      highContrast: false,
      clearBrightness: true,
      syncCloud: false,
    );
    expect(notifier.state.brightness, isNull);
    expect(prefs.getDouble('adaptiveBrightness'), isNull);
  });

  test(
    'buildMedicalTheme applies relaxed spacing and high contrast borders',
    () {
      final standard = buildMedicalTheme(const DisplaySettings());
      final adapted = buildMedicalTheme(
        const DisplaySettings(
          fontScale: 1.18,
          relaxed: true,
          highContrast: true,
          brightness: 0.62,
        ),
      );

      expect(standard.textTheme.bodyMedium?.letterSpacing, isNull);
      expect(adapted.textTheme.bodyMedium?.height, 1.55);
      expect(adapted.textTheme.bodyMedium?.letterSpacing, 0.35);
      expect(adapted.textTheme.bodyMedium?.wordSpacing, 1.4);

      final cardShape = adapted.cardTheme.shape! as RoundedRectangleBorder;
      expect(cardShape.side.width, 1.8);
      expect(cardShape.side.color, AppColors.navy);
    },
  );
}
