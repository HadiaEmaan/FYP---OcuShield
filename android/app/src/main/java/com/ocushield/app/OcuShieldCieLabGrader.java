package com.ocushield.app;

import android.graphics.Bitmap;
import android.graphics.Color;
import java.util.ArrayList;
import java.util.Collections;
import java.util.List;

public final class OcuShieldCieLabGrader {
    private OcuShieldCieLabGrader() {}

    public static float chromScore(Bitmap bitmap) {
        int width = bitmap.getWidth();
        int height = bitmap.getHeight();
        int left = Math.round(width * 0.20f);
        int top = Math.round(height * 0.20f);
        int right = Math.round(width * 0.80f);
        int bottom = Math.round(height * 0.80f);
        List<Float> aValues = new ArrayList<>();

        for (int y = top; y < bottom; y += 2) {
            for (int x = left; x < right; x += 2) {
                int pixel = bitmap.getPixel(x, y);
                float r = Color.red(pixel) / 255.0f;
                float g = Color.green(pixel) / 255.0f;
                float b = Color.blue(pixel) / 255.0f;

                r = linearize(r);
                g = linearize(g);
                b = linearize(b);
                float X = r * 0.4124564f + g * 0.3575761f + b * 0.1804375f;
                float Y = r * 0.2126729f + g * 0.7151522f + b * 0.0721750f;
                float Z = r * 0.0193339f + g * 0.1191920f + b * 0.9503041f;

                float fx = labF(X / 0.95047f);
                float fy = labF(Y / 1.00000f);
                float aStar = 500.0f * (fx - fy);
                aValues.add(aStar);
            }
        }
        if (aValues.isEmpty()) return 0.0f;
        Collections.sort(aValues);
        int index = Math.round(0.85f * (aValues.size() - 1));
        float a85 = aValues.get(index);
        return clamp((a85 / 35.0f) * 100.0f, 0.0f, 100.0f);
    }

    private static float linearize(float value) {
        return value <= 0.04045f
            ? value / 12.92f
            : (float) Math.pow((value + 0.055f) / 1.055f, 2.4f);
    }

    private static float labF(float value) {
        return value > 216.0f / 24389.0f
            ? (float) Math.pow(value, 1.0f / 3.0f)
            : (float) ((24389.0f / 27.0f * value + 16.0f) / 116.0f);
    }

    private static float clamp(float value, float min, float max) {
        return Math.max(min, Math.min(max, value));
    }
}
