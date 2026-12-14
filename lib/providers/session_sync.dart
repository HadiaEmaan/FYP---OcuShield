import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../services/ai_bridge.dart';
import '../services/firebase_bootstrap.dart';
import '../services/firebase_sync_service.dart';
import '../services/location_service.dart';
import '../services/tts_service.dart';
import 'app_providers.dart';

class SessionSync {
  /// Restores an already-signed-in Firebase user's profile and scan history.
  static Future<bool> restoreActiveSession(WidgetRef ref) async {
    final live = await FirebaseBootstrap.initialize();
    if (!live) return false;
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return false;

    final prefs = ref.read(preferencesProvider);
    final email = user.email ?? prefs.getString('current_user_email') ?? '';
    final fallbackName = user.displayName?.trim().isNotEmpty == true
        ? user.displayName!.trim()
        : (prefs.getString('current_user_name') ??
              (email.contains('@') ? email.split('@').first : 'User'));

    ref.read(currentUserIdProvider.notifier).state = user.uid;
    ref.read(currentUserEmailProvider.notifier).state = email;
    ref.read(currentUserNameProvider.notifier).state = fallbackName;

    try {
      final profile = await FirebaseSyncService.instance.fetchUserProfile(
        user.uid,
      );
      if (profile != null) {
        await _applyProfile(ref, prefs, profile);
      }
    } catch (error) {
      debugPrint('Profile restore deferred (offline?): $error');
    }

    await ref.read(scanHistoryProvider.notifier).activateUser(user.uid);
    unawaited(_refreshLiveLocationInBackground(ref));
    return true;
  }

  static Future<void> _refreshLiveLocationInBackground(WidgetRef ref) async {
    try {
      final detected = await LocationService.detectCurrentLocation(
        requestPermission: false,
        language: ref.read(languageProvider),
      );
      await saveLocation(
        ref,
        latitude: detected.latitude,
        longitude: detected.longitude,
        label: detected.label,
      );
    } catch (_) {
      // Keep stored profile location when GPS is unavailable or permission not yet granted.
    }
  }

  /// Completes post-auth profile upsert, login logging, preference hydration,
  /// and scan-history activation.
  static Future<bool> completeAuthSession(
    WidgetRef ref, {
    required User user,
    required String email,
    required String fullName,
    required bool isSignup,
    bool hasFreshLocation = false,
    int? age,
    String? gender,
  }) async {
    final prefs = ref.read(preferencesProvider);
    final display = ref.read(displaySettingsProvider);

    final profile = await FirebaseSyncService.instance.upsertUserProfileOnAuth(
      uid: user.uid,
      email: email,
      fullName: fullName,
      isSignup: isSignup,
      preferLocalLocation: hasFreshLocation,
      age: age,
      gender: gender,
      city: prefs.getString('location_label') ?? ref.read(cityProvider),
      latitude: ref.read(latitudeProvider),
      longitude: ref.read(longitudeProvider),
      language: ref.read(languageProvider),
      speechSpeed: ref.read(speechSpeedProvider),
      ttsVoice: ref.read(voiceNameProvider),
      fontScale: display.fontScale,
      relaxed: display.relaxed,
      highContrast: display.highContrast,
      brightness: display.brightness,
      framingGuide: ref.read(framingGuideProvider),
      alertsEnabled: ref.read(alertsEnabledProvider),
      autoSpeak: ref.read(autoSpeakProvider),
      breakReminderEnabled: ref.read(breakReminderEnabledProvider),
    );

    await _applyProfile(ref, prefs, profile);

    unawaited(
      FirebaseSyncService.instance
          .recordLoginLog(
            uid: user.uid,
            email: profile.email,
            fullName: profile.fullName,
            role: profile.role,
          )
          .catchError((Object error) {
            debugPrint('Login log skipped: $error');
          }),
    );

    await ref.read(scanHistoryProvider.notifier).activateUser(user.uid);
    return profile.isAdmin;
  }

  static Future<void> _applyProfile(
    WidgetRef ref,
    SharedPreferences prefs,
    UserCloudProfile profile,
  ) async {
    final previousLanguage = ref.read(languageProvider);
    final previousSpeed = ref.read(speechSpeedProvider);
    final previousVoice = ref.read(voiceNameProvider);

    await applyCloudProfileToSession(
      prefs: prefs,
      profile: profile,
      setAdmin: (v) => ref.read(isAdminProvider.notifier).state = v,
      setUserId: (v) => ref.read(currentUserIdProvider.notifier).state = v,
      setUserName: (v) => ref.read(currentUserNameProvider.notifier).state = v,
      setUserEmail: (v) =>
          ref.read(currentUserEmailProvider.notifier).state = v,
      setCity: (v) => ref.read(cityProvider.notifier).state = v,
      setLatitude: (v) => ref.read(latitudeProvider.notifier).state = v,
      setLongitude: (v) => ref.read(longitudeProvider.notifier).state = v,
      setFraming: (v) => ref.read(framingGuideProvider.notifier).state = v,
      setAlerts: (v) => ref.read(alertsEnabledProvider.notifier).state = v,
      setAutoSpeak: (v) => ref.read(autoSpeakProvider.notifier).state = v,
      setBreakReminder: (v) =>
          ref.read(breakReminderEnabledProvider.notifier).state = v,
      setLanguage: (v) =>
          ref.read(languageProvider.notifier).setValue(v, syncCloud: false),
      setSpeechSpeed: (v) =>
          ref.read(speechSpeedProvider.notifier).setValue(v, syncCloud: false),
      setVoiceName: (v) =>
          ref.read(voiceNameProvider.notifier).setValue(v, syncCloud: false),
      setDisplaySettings:
          ({
            required double fontScale,
            required bool relaxed,
            required bool highContrast,
            double? brightness,
          }) async {
            await ref
                .read(displaySettingsProvider.notifier)
                .apply(
                  fontScale: fontScale,
                  relaxed: relaxed,
                  highContrast: highContrast,
                  brightness: brightness,
                  clearBrightness: brightness == null,
                  syncCloud: false,
                );
            if (brightness != null) {
              try {
                await AiBridge.setScreenBrightness(brightness);
              } catch (_) {}
            }
          },
    );

    final nextLanguage = ref.read(languageProvider);
    final nextSpeed = ref.read(speechSpeedProvider);
    final nextVoice = ref.read(voiceNameProvider);
    if (nextLanguage != previousLanguage ||
        nextSpeed != previousSpeed ||
        nextVoice != previousVoice) {
      unawaited(
        TtsService.instance
            .initialize(
              language: nextLanguage,
              speed: nextSpeed,
              voiceName: nextVoice,
            )
            .catchError(
              (_) => const TtsConfiguration(
                languageAvailable: false,
                voiceAvailable: false,
              ),
            ),
      );
    }
  }

  static Future<void> saveBoolSetting(
    WidgetRef ref, {
    required StateProvider<bool> provider,
    required String prefsKey,
    required String cloudField,
    required bool value,
  }) async {
    ref.read(provider.notifier).state = value;
    await ref.read(preferencesProvider).setBool(prefsKey, value);
    final uid = ref.read(currentUserIdProvider);
    if (uid.isEmpty) return;
    unawaited(
      FirebaseSyncService.instance
          .syncUserFields(uid, {cloudField: value})
          .catchError((Object error) {
            debugPrint('Setting sync skipped ($cloudField): $error');
          }),
    );
  }

  static Future<void> saveLocation(
    WidgetRef ref, {
    required double latitude,
    required double longitude,
    String? label,
  }) async {
    final resolvedLabel =
        label ??
        '${latitude.toStringAsFixed(5)}, ${longitude.toStringAsFixed(5)}';
    final prefs = ref.read(preferencesProvider);
    await prefs.setDouble('location_latitude', latitude);
    await prefs.setDouble('location_longitude', longitude);
    await prefs.setString('location_label', resolvedLabel);
    ref.read(latitudeProvider.notifier).state = latitude;
    ref.read(longitudeProvider.notifier).state = longitude;
    ref.read(cityProvider.notifier).state = resolvedLabel;

    final uid = ref.read(currentUserIdProvider);
    if (uid.isEmpty) return;
    unawaited(
      FirebaseSyncService.instance
          .syncUserFields(uid, {
            'city': resolvedLabel,
            'latitude': latitude,
            'longitude': longitude,
          })
          .catchError((Object error) {
            debugPrint('Location sync skipped: $error');
          }),
    );
  }

  static Future<void> applyApprovedAdaptiveDisplay(WidgetRef ref) async {
    await AiBridge.setScreenBrightness(0.62);
    await ref
        .read(displaySettingsProvider.notifier)
        .apply(
          fontScale: 1.18,
          relaxed: true,
          highContrast: true,
          brightness: 0.62,
        );
  }

  static Future<void> resetStandardDisplay(WidgetRef ref) async {
    await AiBridge.setScreenBrightness(-1.0);
    await ref
        .read(displaySettingsProvider.notifier)
        .apply(
          fontScale: 1.0,
          relaxed: false,
          highContrast: false,
          clearBrightness: true,
        );
  }

  static Future<void> signOut(WidgetRef ref) async {
    if (FirebaseBootstrap.live) {
      await FirebaseAuth.instance.signOut();
    }
    await ref.read(scanHistoryProvider.notifier).activateUser('');
    final prefs = ref.read(preferencesProvider);
    await prefs.remove('current_user_email');
    await prefs.remove('current_user_name');
    await prefs.remove('current_user_is_admin');
    ref.read(currentUserIdProvider.notifier).state = '';
    ref.read(currentUserNameProvider.notifier).state = '';
    ref.read(currentUserEmailProvider.notifier).state = '';
    ref.read(isAdminProvider.notifier).state = false;
  }
}
