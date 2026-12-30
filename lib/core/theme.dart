import 'package:material_ui/material_ui.dart';

import '../providers/app_providers.dart';

class AppColors {
  static const royalBlue = Color(0xFF1D4ED8);
  static const navy = Color(0xFF0F172A);
  static const sky = Color(0xFF0284C7);
  static const canvas = Color(0xFFF0F6FF);
  static const ink = Color(0xFF334155);
  static const caption = Color(0xFF64748B);
  static const border = Color(0xFFDBEAFE);
  static const divider = Color(0xFFCBD5E1);
  static const pass = Color(0xFF0F766E);
  static const warning = Color(0xFFD97706);
  static const severe = Color(0xFFDC2626);
}

ThemeData buildMedicalTheme(DisplaySettings settings) {
  final highContrast = settings.highContrast;
  final relaxed = settings.relaxed;
  final borderColor = highContrast ? AppColors.navy : AppColors.border;
  final borderWidth = highContrast ? 1.8 : 1.0;
  final baseText = highContrast ? const Color(0xFF000000) : AppColors.ink;
  final primaryColor = highContrast
      ? const Color(0xFF0B3B91)
      : AppColors.royalBlue;
  final scaffoldBg = highContrast ? const Color(0xFFEAF2FF) : AppColors.canvas;

  final scheme = ColorScheme.fromSeed(
    seedColor: primaryColor,
    primary: primaryColor,
    onPrimary: Colors.white,
    surface: Colors.white,
    onSurface: highContrast ? Colors.black : AppColors.navy,
  );

  var textTheme = ThemeData.light().textTheme.apply(
    bodyColor: baseText,
    displayColor: highContrast ? Colors.black : AppColors.navy,
  );
  if (relaxed) {
    textTheme = textTheme.copyWith(
      bodyLarge: textTheme.bodyLarge?.copyWith(
        height: 1.55,
        letterSpacing: 0.35,
        wordSpacing: 1.4,
      ),
      bodyMedium: textTheme.bodyMedium?.copyWith(
        height: 1.55,
        letterSpacing: 0.35,
        wordSpacing: 1.4,
      ),
      bodySmall: textTheme.bodySmall?.copyWith(
        height: 1.5,
        letterSpacing: 0.25,
        wordSpacing: 1.1,
      ),
      titleMedium: textTheme.titleMedium?.copyWith(
        height: 1.4,
        letterSpacing: 0.3,
      ),
      labelLarge: textTheme.labelLarge?.copyWith(letterSpacing: 0.35),
    );
  }

  final base = ThemeData(
    useMaterial3: true,
    colorScheme: scheme,
    scaffoldBackgroundColor: scaffoldBg,
    textTheme: textTheme,
  );
  return base.copyWith(
    appBarTheme: AppBarTheme(
      backgroundColor: scaffoldBg,
      foregroundColor: highContrast ? Colors.black : AppColors.navy,
      elevation: 0,
      centerTitle: true,
    ),
    cardTheme: CardThemeData(
      color: Colors.white,
      elevation: highContrast ? 2 : 1,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: borderColor, width: borderWidth),
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: primaryColor,
        foregroundColor: Colors.white,
        minimumSize: const Size.fromHeight(48),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: primaryColor,
        side: BorderSide(
          color: highContrast ? AppColors.navy : primaryColor,
          width: highContrast ? 1.8 : 1.0,
        ),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      enabledBorder: OutlineInputBorder(
        borderSide: BorderSide(color: borderColor, width: borderWidth),
      ),
      focusedBorder: OutlineInputBorder(
        borderSide: BorderSide(
          color: primaryColor,
          width: highContrast ? 2.2 : 1.5,
        ),
      ),
    ),
  );
}
