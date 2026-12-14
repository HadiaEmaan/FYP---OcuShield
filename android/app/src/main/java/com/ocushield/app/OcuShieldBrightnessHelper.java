package com.ocushield.app;

import android.app.Activity;
import android.content.Intent;
import android.net.Uri;
import android.os.Build;
import android.provider.Settings;
import android.view.WindowManager;

public class OcuShieldBrightnessHelper {
    private final Activity activity;

    public OcuShieldBrightnessHelper(Activity activity) {
        this.activity = activity;
    }

    public boolean hasPermission() {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
            return Settings.System.canWrite(activity);
        }
        return true;
    }

    public void requestPermission() {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M &&
            !Settings.System.canWrite(activity)) {
            Intent intent = new Intent(
                Settings.ACTION_MANAGE_WRITE_SETTINGS,
                Uri.parse("package:" + activity.getPackageName()));
            activity.startActivity(intent);
        }
    }

    public void setBrightness(double level) {
        final float windowLevel = level < 0.0
            ? WindowManager.LayoutParams.BRIGHTNESS_OVERRIDE_NONE
            : (float) Math.max(0.05, Math.min(1.0, level));

        activity.runOnUiThread(() -> {
            WindowManager.LayoutParams params =
                activity.getWindow().getAttributes();
            params.screenBrightness = windowLevel;
            activity.getWindow().setAttributes(params);
        });

        if (windowLevel >= 0.0f &&
            Build.VERSION.SDK_INT >= Build.VERSION_CODES.M &&
            Settings.System.canWrite(activity)) {
            try {
                Settings.System.putInt(
                    activity.getContentResolver(),
                    Settings.System.SCREEN_BRIGHTNESS_MODE,
                    Settings.System.SCREEN_BRIGHTNESS_MODE_MANUAL);
                Settings.System.putInt(
                    activity.getContentResolver(),
                    Settings.System.SCREEN_BRIGHTNESS,
                    Math.round(windowLevel * 255.0f));
            } catch (Exception ignored) {
                // Window brightness above still applies to the OcuShield window.
            }
        }
    }
}
