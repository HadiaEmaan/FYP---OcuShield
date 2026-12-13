package com.ocushield.app;

import android.graphics.Bitmap;
import android.graphics.BitmapFactory;
import android.graphics.Canvas;
import android.graphics.Color;
import android.graphics.Paint;
import android.graphics.Rect;
import java.util.HashMap;
import java.util.Map;

public final class OcuShieldImageQuality {
    private OcuShieldImageQuality() {}

    public static Map<String, Object> evaluate(String imagePath)
            throws Exception {
        Bitmap source = BitmapFactory.decodeFile(imagePath);
        if (source == null) throw new Exception("Unable to decode image");

        Bitmap scaled = Bitmap.createBitmap(160, 160, Bitmap.Config.ARGB_8888);
        Canvas canvas = new Canvas(scaled);
        canvas.drawBitmap(source,
            new Rect(0, 0, source.getWidth(), source.getHeight()),
            new Rect(0, 0, 160, 160), new Paint(Paint.FILTER_BITMAP_FLAG));

        double[][] gray = new double[160][160];
        double sum = 0.0;
        for (int y = 0; y < 160; y++) {
            for (int x = 0; x < 160; x++) {
                int pixel = scaled.getPixel(x, y);
                double luma = 0.299 * Color.red(pixel)
                    + 0.587 * Color.green(pixel)
                    + 0.114 * Color.blue(pixel);
                gray[y][x] = luma;
                sum += luma;
            }
        }

        double meanBrightness = sum / (160.0 * 160.0);
        double lapSum = 0.0;
        double lapSquare = 0.0;
        int count = 0;
        for (int y = 1; y < 159; y++) {
            for (int x = 1; x < 159; x++) {
                double laplacian =
                    gray[y - 1][x]
                    + gray[y][x - 1]
                    - 4.0 * gray[y][x]
                    + gray[y][x + 1]
                    + gray[y + 1][x];
                lapSum += laplacian;
                lapSquare += laplacian * laplacian;
                count++;
            }
        }
        double meanLap = lapSum / count;
        double blurScore =
            lapSquare / count - meanLap * meanLap;

        boolean acceptable =
            blurScore >= 60.0
            && meanBrightness >= 55.0
            && meanBrightness <= 220.0;
        String feedback;
        if (blurScore < 60.0) feedback = "Image too blurry";
        else if (meanBrightness < 55.0) feedback = "Lighting too dark";
        else if (meanBrightness > 220.0) feedback = "Glare detected";
        else feedback = "Image quality good";

        source.recycle();
        scaled.recycle();
        Map<String, Object> result = new HashMap<>();
        result.put("isAcceptable", acceptable);
        result.put("blurScore", blurScore);
        result.put("meanBrightness", meanBrightness);
        result.put("feedback", feedback);
        return result;
    }
}
