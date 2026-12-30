import 'package:flutter/services.dart';

class AiBridge {
  static const ai = MethodChannel('com.ocushield.app/ai');
  static const system = MethodChannel('com.ocushield.app/system');

  static Future<Map<String, dynamic>> evaluateImageQuality(
    String imagePath,
  ) async {
    final result = await ai.invokeMethod<Map<Object?, Object?>>(
      'evaluateImageQuality',
      {'imagePath': imagePath},
    );
    return result?.map((key, value) => MapEntry(key.toString(), value)) ?? {};
  }

  static Future<Map<String, dynamic>> analyzeEyeImage(
    String imagePath, {
    required Rect eyeBounds,
  }) async {
    final result = await ai.invokeMethod<Map<Object?, Object?>>(
      'analyzeEyeImage',
      {
        'imagePath': imagePath,
        'eyeBounds': {
          'left': eyeBounds.left.round(),
          'top': eyeBounds.top.round(),
          'right': eyeBounds.right.round(),
          'bottom': eyeBounds.bottom.round(),
        },
      },
    );
    return result?.map((key, value) => MapEntry(key.toString(), value)) ?? {};
  }

  static Future<bool> hasWriteSettingsPermission() async =>
      await system.invokeMethod<bool>('hasWriteSettingsPermission') ?? false;

  static Future<void> requestWriteSettingsPermission() =>
      system.invokeMethod<void>('requestWriteSettingsPermission');

  static Future<void> setScreenBrightness(double level) =>
      system.invokeMethod<void>('setScreenBrightness', {
        'level': level < 0 ? -1.0 : level.clamp(0.05, 1.0).toDouble(),
      });
}
