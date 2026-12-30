import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:go_router/go_router.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme.dart';
import '../../core/localization.dart';
import '../../providers/app_providers.dart';
import '../../providers/session_sync.dart';
import '../../services/tts_service.dart';

class SplashLanguageScreen extends ConsumerStatefulWidget {
  const SplashLanguageScreen({super.key});

  @override
  ConsumerState<SplashLanguageScreen> createState() =>
      _SplashLanguageScreenState();
}

class _SplashLanguageScreenState extends ConsumerState<SplashLanguageScreen> {
  bool speakingWelcome = false;
  bool voicePreparing = true;
  bool restoringSession = true;
  bool hasActiveSession = false;
  String? preparedLanguage;
  TtsConfiguration? preparedVoice;

  @override
  void initState() {
    super.initState();
    unawaited(_prepareVoice(ref.read(languageProvider)));
    unawaited(_restoreSession());
  }

  Future<void> _restoreSession() async {
    try {
      final restored = await SessionSync.restoreActiveSession(ref);
      if (mounted) {
        setState(() => hasActiveSession = restored);
      }
    } catch (error, stackTrace) {
      debugPrint('Session restore skipped: $error\n$stackTrace');
    } finally {
      if (mounted) setState(() => restoringSession = false);
    }
  }

  Future<void> _prepareVoice(String language) async {
    if (mounted) setState(() => voicePreparing = true);
    try {
      final configuration = await TtsService.instance.initialize(
        language: language,
        speed: ref.read(speechSpeedProvider),
        voiceName: ref.read(voiceNameProvider),
      );
      if (mounted && ref.read(languageProvider) == language) {
        setState(() {
          preparedLanguage = language;
          preparedVoice = configuration;
        });
      }
    } catch (error, stackTrace) {
      debugPrint('Welcome voice preparation failed: $error\n$stackTrace');
    } finally {
      if (mounted && ref.read(languageProvider) == language) {
        setState(() => voicePreparing = false);
      }
    }
  }

  Future<void> speakWelcome() async {
    if (speakingWelcome || voicePreparing) return;
    setState(() => speakingWelcome = true);
    final locale = ref.read(languageProvider);
    try {
      final status = preparedLanguage == locale && preparedVoice != null
          ? preparedVoice!
          : await TtsService.instance.initialize(
              language: locale,
              speed: ref.read(speechSpeedProvider),
              voiceName: ref.read(voiceNameProvider),
            );
      if (!status.languageAvailable) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                AppStrings.tr(locale, 'language_voice_unavailable'),
              ),
            ),
          );
        }
        return;
      }
      await TtsService.instance.speak(AppStrings.tr(locale, 'welcome_speech'));
    } catch (error, stackTrace) {
      debugPrint('Welcome voice playback failed: $error\n$stackTrace');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              AppStrings.format(locale, 'voice_playback_failed', {
                'error': error.toString(),
              }),
            ),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => speakingWelcome = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final locale = ref.watch(languageProvider);
    final languages = const {
      'en': 'English',
      'ur': 'اردو',
      'pa': 'پنجابی',
      'ps': 'پښتو',
      'sd': 'سنڌي',
    };
    return Scaffold(
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(24),
          children: [
            const SizedBox(height: 18),
            LayoutBuilder(
              builder: (context, constraints) {
                final logoSize = constraints.maxWidth
                    .clamp(0.0, 420.0)
                    .toDouble();
                return Center(
                  child: SizedBox.square(
                    dimension: logoSize,
                    child: Image.asset(
                      'assets/images/ocushield_logo.png',
                      fit: BoxFit.contain,
                      semanticLabel: 'OcuShield logo',
                    ),
                  ),
                );
              },
            ),
            const SizedBox(height: 30),
            Text(
              AppStrings.tr(locale, 'choose_language'),
              style: const TextStyle(
                color: AppColors.navy,
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 10),
            DropdownButtonFormField<String>(
              initialValue: locale,
              dropdownColor: Colors.white,
              decoration: InputDecoration(
                filled: true,
                fillColor: Colors.white,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
              items: languages.entries
                  .map(
                    (entry) => DropdownMenuItem(
                      value: entry.key,
                      child: Text(
                        entry.value,
                        style: const TextStyle(
                          color: AppColors.navy,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  )
                  .toList(),
              onChanged: (value) async {
                if (value == null) return;
                await ref.read(languageProvider.notifier).setValue(value);
                await ref.read(voiceNameProvider.notifier).setValue('');
                unawaited(_prepareVoice(value));
              },
            ),
            OutlinedButton.icon(
              onPressed: speakingWelcome || voicePreparing
                  ? null
                  : speakWelcome,
              icon: speakingWelcome || voicePreparing
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.volume_up),
              label: Text(
                AppStrings.tr(
                  locale,
                  speakingWelcome || voicePreparing
                      ? 'preparing_voice'
                      : 'voice_welcome',
                ),
              ),
            ),
            const SizedBox(height: 12),
            FilledButton(
              onPressed: restoringSession
                  ? null
                  : () {
                      if (hasActiveSession) {
                        context.go(
                          ref.read(isAdminProvider) ? '/admin' : '/app',
                        );
                      } else {
                        context.go('/login');
                      }
                    },
              child: Text(
                hasActiveSession
                    ? AppStrings.format(locale, 'continue_as', {
                        'name': ref.watch(currentUserNameProvider),
                      })
                    : AppStrings.tr(locale, 'continue'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
