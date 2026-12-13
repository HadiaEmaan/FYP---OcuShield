import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

class FirebaseBootstrap {
  static bool live = false;
  static const MethodChannel _channel = MethodChannel(
    'com.ocushield.app/firebase',
  );

  static Future<void> initialize() async {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) return;
    try {
      final hasOptions =
          await _channel.invokeMethod<bool>('hasDefaultOptions') ?? false;
      if (!hasOptions) {
        debugPrint(
          'Firebase is not configured: add android/app/google-services.json '
          'for this application package.',
        );
        return;
      }
      if (Firebase.apps.isEmpty) await Firebase.initializeApp();
      live = Firebase.apps.isNotEmpty;
    } on PlatformException catch (error, stackTrace) {
      live = false;
      debugPrint('Firebase initialization failed: $error\n$stackTrace');
    } catch (error, stackTrace) {
      live = false;
      debugPrint('Firebase initialization failed: $error\n$stackTrace');
    }
  }
}
