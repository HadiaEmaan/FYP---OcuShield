import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

class FirebaseBootstrap {
  static bool live = false;
  static Future<bool>? _initFuture;
  static const MethodChannel _channel = MethodChannel(
    'com.ocushield.app/firebase',
  );

  /// Ensures Firebase initialization runs at most once concurrently and
  /// configures Firestore offline persistence when Google Services is present.
  static Future<bool> initialize() {
    if (live) return Future<bool>.value(true);
    return _initFuture ??= _initializeInternal();
  }

  static Future<bool> _initializeInternal() async {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) return false;
    try {
      final hasOptions =
          await _channel.invokeMethod<bool>('hasDefaultOptions') ?? false;
      if (!hasOptions) {
        debugPrint(
          'Firebase is not configured: add android/app/google-services.json '
          'for this application package.',
        );
        return false;
      }
      if (Firebase.apps.isEmpty) await Firebase.initializeApp();
      live = Firebase.apps.isNotEmpty;
      if (live) {
        try {
          FirebaseFirestore.instance.settings = const Settings(
            persistenceEnabled: true,
          );
        } catch (error) {
          debugPrint('Firestore settings skipped: $error');
        }
      }
      return live;
    } on PlatformException catch (error, stackTrace) {
      live = false;
      debugPrint('Firebase initialization failed: $error\n$stackTrace');
      return false;
    } catch (error, stackTrace) {
      live = false;
      debugPrint('Firebase initialization failed: $error\n$stackTrace');
      return false;
    } finally {
      if (!live) _initFuture = null;
    }
  }
}
