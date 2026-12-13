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
  final borderColor = settings.highContrast
      ? AppColors.royalBlue
      : AppColors.border;
  final baseText = settings.highContrast
      ? const Color(0xFF020617)
      : AppColors.ink;
  final scheme = ColorScheme.fromSeed(
    seedColor: AppColors.royalBlue,
    primary: AppColors.royalBlue,
    onPrimary: Colors.white,
    surface: Colors.white,
  );
  final base = ThemeData(
    useMaterial3: true,
    colorScheme: scheme,
    scaffoldBackgroundColor: AppColors.canvas,
    textTheme: ThemeData.light().textTheme.apply(
      bodyColor: baseText,
      displayColor: AppColors.navy,
    ),
  );
  return base.copyWith(
    appBarTheme: const AppBarTheme(
      backgroundColor: AppColors.canvas,
      foregroundColor: AppColors.navy,
      elevation: 0,
      centerTitle: true,
    ),
    cardTheme: CardThemeData(
      color: Colors.white,
      elevation: 1,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: borderColor),
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: AppColors.royalBlue,
        foregroundColor: Colors.white,
        minimumSize: const Size.fromHeight(48),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      ),
    ),
  );
}
