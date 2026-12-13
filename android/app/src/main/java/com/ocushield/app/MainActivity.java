package com.ocushield.app;

import android.os.Bundle;
import android.graphics.Rect;
import androidx.annotation.NonNull;
import io.flutter.embedding.android.FlutterActivity;
import io.flutter.embedding.engine.FlutterEngine;
import io.flutter.plugin.common.MethodChannel;
import java.util.Map;
import java.util.concurrent.ExecutorService;
import java.util.concurrent.Executors;

public class MainActivity extends FlutterActivity {
    private static final String AI_CHANNEL = "com.ocushield.app/ai";
    private static final String SYSTEM_CHANNEL = "com.ocushield.app/system";
    private static final String FIREBASE_CHANNEL = "com.ocushield.app/firebase";
    private final ExecutorService executor = Executors.newSingleThreadExecutor();
    private OcuShieldBrightnessHelper brightnessHelper;

    @Override
    public void configureFlutterEngine(@NonNull FlutterEngine flutterEngine) {
        super.configureFlutterEngine(flutterEngine);
        brightnessHelper = new OcuShieldBrightnessHelper(this);

        new MethodChannel(flutterEngine.getDartExecutor().getBinaryMessenger(), AI_CHANNEL)
            .setMethodCallHandler((call, result) -> {
                if ("evaluateImageQuality".equals(call.method)) {
                    String path = call.argument("imagePath");
                    try {
                        Map<String, Object> quality =
                            OcuShieldImageQuality.evaluate(path);
                        result.success(quality);
                    } catch (Exception error) {
                        result.error("IQA_ERROR", error.getMessage(), null);
                    }
                } else if ("analyzeEyeImage".equals(call.method)) {
                    String path = call.argument("imagePath");
                    Map<String, Number> bounds = call.argument("eyeBounds");
                    if (path == null || bounds == null) {
                        result.error("AI_INPUT_ERROR",
                            "A captured image and detected eye region are required.",
                            null);
                        return;
                    }
                    Rect eyeRegion = new Rect(
                        bounds.get("left").intValue(),
                        bounds.get("top").intValue(),
                        bounds.get("right").intValue(),
                        bounds.get("bottom").intValue());
                    executor.execute(() -> {
                        try {
                            Map<String, Object> analysis =
                                OcuShieldOnnxEngine.analyze(
                                    getApplicationContext(), path, eyeRegion);
                            runOnUiThread(() -> result.success(analysis));
                        } catch (Exception error) {
                            runOnUiThread(() ->
                                result.error("AI_ERROR", error.getMessage(), null));
                        }
                    });
                } else {
                    result.notImplemented();
                }
            });

        new MethodChannel(flutterEngine.getDartExecutor().getBinaryMessenger(), SYSTEM_CHANNEL)
            .setMethodCallHandler((call, result) -> {
                switch (call.method) {
                    case "hasWriteSettingsPermission":
                        result.success(brightnessHelper.hasPermission());
                        break;
                    case "requestWriteSettingsPermission":
                        brightnessHelper.requestPermission();
                        result.success(null);
                        break;
                    case "setScreenBrightness":
                        Double level = call.argument("level");
                        brightnessHelper.setBrightness(level == null ? 0.5 : level);
                        result.success(true);
                        break;
                    case "startBreakReminder":
                        BreakReminderReceiver.start(
                            this,
                            call.argument("title"),
                            call.argument("body"));
                        result.success(true);
                        break;
                    case "stopBreakReminder":
                        BreakReminderReceiver.stop(this);
                        result.success(true);
                        break;
                    default:
                        result.notImplemented();
                }
            });

        new MethodChannel(flutterEngine.getDartExecutor().getBinaryMessenger(), FIREBASE_CHANNEL)
            .setMethodCallHandler((call, result) -> {
                if ("hasDefaultOptions".equals(call.method)) {
                    int appId = getResources().getIdentifier(
                        "google_app_id", "string", getPackageName());
                    result.success(appId != 0);
                } else {
                    result.notImplemented();
                }
            });
    }
}
