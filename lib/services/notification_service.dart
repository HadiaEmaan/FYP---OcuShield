import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../core/localization.dart';

class NotificationService {
  NotificationService._();

  static final NotificationService instance = NotificationService._();
  final FlutterLocalNotificationsPlugin _notifications =
      FlutterLocalNotificationsPlugin();
  static const MethodChannel _system = MethodChannel(
    'com.ocushield.app/system',
  );

  Future<void> initialize() async {
    try {
      const android = AndroidInitializationSettings(
        '@drawable/ic_notification',
      );
      const settings = InitializationSettings(android: android);
      await _notifications.initialize(settings);
      if (defaultTargetPlatform == TargetPlatform.android) {
        await _notifications
            .resolvePlatformSpecificImplementation<
              AndroidFlutterLocalNotificationsPlugin
            >()
            ?.requestNotificationsPermission();
      }
    } catch (error, stackTrace) {
      debugPrint('Notification initialization failed: $error\n$stackTrace');
    }
  }

  Future<void> show({
    required int id,
    required String title,
    required String body,
  }) async {
    const details = NotificationDetails(
      android: AndroidNotificationDetails(
        'ocushield_alerts',
        'OcuShield Alerts',
        channelDescription: 'Eye-health and screening reminders',
        importance: Importance.high,
        priority: Priority.high,
      ),
    );
    await _notifications.show(id, title, body, details);
  }

  Future<void> setBreakReminder({
    required bool enabled,
    required String language,
  }) async {
    if (defaultTargetPlatform != TargetPlatform.android) {
      throw UnsupportedError(
        'Repeating break reminders are currently supported on Android only.',
      );
    }
    if (enabled) {
      await _system.invokeMethod<void>('startBreakReminder', {
        'title': AppStrings.tr(language, 'break_reminder_title'),
        'body': AppStrings.tr(language, 'break_reminder_body'),
      });
    } else {
      await _system.invokeMethod<void>('stopBreakReminder');
    }
  }
}
