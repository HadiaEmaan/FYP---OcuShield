import 'dart:async';

import 'package:cupertino_ui/cupertino_ui.dart' as cupertino_localizations;
import 'package:flutter/foundation.dart';
import 'package:flutter_localizations/flutter_localizations.dart'
    as flutter_localizations
    show GlobalWidgetsLocalizations;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'core/app_router.dart';
import 'core/theme.dart';
import 'providers/app_providers.dart';
import 'services/ai_bridge.dart';
import 'services/firebase_bootstrap.dart';
import 'services/tts_service.dart';
import 'services/notification_service.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final prefs = await SharedPreferences.getInstance();
  final savedLanguage = prefs.getString('language') ?? 'en';
  final savedSpeed = prefs.getDouble('speechSpeed') ?? 0.5;
  final savedVoice = prefs.getString('ttsVoice') ?? '';
  final savedBrightness = prefs.getDouble('adaptiveBrightness');
  runApp(
    ProviderScope(
      overrides: [preferencesProvider.overrideWithValue(prefs)],
      child: const OcuShieldApp(),
    ),
  );
  unawaited(
    _initializeStartupServices(
      language: savedLanguage,
      speed: savedSpeed,
      voice: savedVoice,
      adaptiveBrightness: savedBrightness,
    ),
  );
}

Future<void> _initializeStartupServices({
  required String language,
  required double speed,
  required String voice,
  double? adaptiveBrightness,
}) async {
  if (!kIsWeb &&
      defaultTargetPlatform == TargetPlatform.android &&
      adaptiveBrightness != null) {
    try {
      await AiBridge.setScreenBrightness(adaptiveBrightness);
    } catch (error) {
      debugPrint('Adaptive brightness restore skipped: $error');
    }
  }
  try {
    await TtsService.instance.initialize(
      language: language,
      speed: speed,
      voiceName: voice,
    );
  } catch (error, stackTrace) {
    debugPrint('Speech service initialization failed: $error\n$stackTrace');
  }
  await FirebaseBootstrap.initialize();
  await NotificationService.instance.initialize();
}

class OcuShieldApp extends ConsumerWidget {
  const OcuShieldApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(displaySettingsProvider);
    final language = ref.watch(languageProvider);
    final bool rtl = {'ur', 'pa', 'ps', 'sd'}.contains(language);
    final requestedLocale = Locale(language);
    final appLocale =
        flutter_localizations.GlobalWidgetsLocalizations.delegate.isSupported(
              requestedLocale,
            ) &&
            GlobalMaterialLocalizations.delegate.isSupported(requestedLocale) &&
            cupertino_localizations.GlobalCupertinoLocalizations.delegate
                .isSupported(requestedLocale)
        ? requestedLocale
        : const Locale('en');
    return MaterialApp.router(
      title: 'OcuShield',
      debugShowCheckedModeBanner: false,
      theme: buildMedicalTheme(settings),
      routerConfig: appRouter,
      locale: appLocale,
      supportedLocales: const [
        Locale('en'),
        Locale('ur'),
        Locale('pa'),
        Locale('ps'),
        Locale('sd'),
      ],
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        flutter_localizations.GlobalWidgetsLocalizations.delegate,
        cupertino_localizations.GlobalCupertinoLocalizations.delegate,
      ],
      builder: (context, child) {
        final media = MediaQuery.of(context);
        final content = DefaultTextStyle.merge(
          style: TextStyle(
            height: settings.relaxed ? 1.55 : null,
            letterSpacing: settings.relaxed ? 0.35 : null,
            wordSpacing: settings.relaxed ? 1.4 : null,
          ),
          child: child ?? const SizedBox.shrink(),
        );
        return Directionality(
          textDirection: rtl ? TextDirection.rtl : TextDirection.ltr,
          child: MediaQuery(
            data: media.copyWith(
              textScaler: TextScaler.linear(settings.fontScale),
            ),
            child: content,
          ),
        );
      },
    );
  }
}
