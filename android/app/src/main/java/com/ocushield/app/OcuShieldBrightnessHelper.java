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
        float clamped = (float) Math.max(0.0, Math.min(1.0, level));
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M &&
            Settings.System.canWrite(activity)) {
            Settings.System.putInt(
                activity.getContentResolver(),
                Settings.System.SCREEN_BRIGHTNESS,
                Math.round(clamped * 255.0f));
        } else {
            WindowManager.LayoutParams params =
                activity.getWindow().getAttributes();
            params.screenBrightness = clamped;
            activity.getWindow().setAttributes(params);
        }
    }
}
