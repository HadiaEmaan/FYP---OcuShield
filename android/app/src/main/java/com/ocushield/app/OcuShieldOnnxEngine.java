package com.ocushield.app;

import android.content.Context;
import android.graphics.Bitmap;
import android.graphics.BitmapFactory;
import android.graphics.Canvas;
import android.graphics.Paint;
import android.graphics.Rect;
import android.graphics.Matrix;
import android.media.ExifInterface;
import ai.onnxruntime.OnnxTensor;
import ai.onnxruntime.OrtEnvironment;
import ai.onnxruntime.OrtSession;
import java.io.InputStream;
import java.nio.FloatBuffer;
import java.util.HashMap;
import java.util.Map;

public final class OcuShieldOnnxEngine {
    private OcuShieldOnnxEngine() {}

    public static Map<String, Object> analyze(
            Context context, String imagePath, Rect eyeRegion) throws Exception {
        Bitmap decoded = BitmapFactory.decodeFile(imagePath);
        if (decoded == null) throw new Exception("Unable to decode eye image");

        Bitmap source = orientBitmap(decoded, imagePath);
        if (source != decoded) decoded.recycle();
        Rect crop = new Rect(eyeRegion);
        if (!crop.intersect(0, 0, source.getWidth(), source.getHeight())
                || crop.width() < 8 || crop.height() < 8) {
            source.recycle();
            throw new Exception("Detected eye region is outside the captured image");
        }
        Bitmap eye = Bitmap.createBitmap(
            source, crop.left, crop.top, crop.width(), crop.height());
        source.recycle();

        Bitmap resized = Bitmap.createBitmap(224, 224, Bitmap.Config.ARGB_8888);
        Canvas canvas = new Canvas(resized);
        canvas.drawBitmap(eye,
            new Rect(0, 0, eye.getWidth(), eye.getHeight()),
            new Rect(0, 0, 224, 224),
            new Paint(Paint.FILTER_BITMAP_FLAG));

        float rednessProb;
        boolean demoFallback = false;

        try {
            InputStream modelStream = context.getAssets().open(
                "flutter_assets/assets/models/ocushield_redness_mobile.onnx");
            byte[] model = new byte[modelStream.available()];
            modelStream.read(model);
            modelStream.close();

            FloatBuffer buffer = FloatBuffer.allocate(1 * 3 * 224 * 224);
            float[] mean = {0.485f, 0.456f, 0.406f};
            float[] std = {0.229f, 0.224f, 0.225f};
            for (int channel = 0; channel < 3; channel++) {
                for (int y = 0; y < 224; y++) {
                    for (int x = 0; x < 224; x++) {
                        int pixel = resized.getPixel(x, y);
                        float value;
                        if (channel == 0) value = android.graphics.Color.red(pixel) / 255.0f;
                        else if (channel == 1) value = android.graphics.Color.green(pixel) / 255.0f;
                        else value = android.graphics.Color.blue(pixel) / 255.0f;
                        buffer.put((value - mean[channel]) / std[channel]);
                    }
                }
            }
            buffer.rewind();
            long[] shape = {1, 3, 224, 224};

            OrtEnvironment environment = OrtEnvironment.getEnvironment();
            try (OrtSession.SessionOptions options =
                        new OrtSession.SessionOptions();
                    OrtSession session = environment.createSession(model, options);
                    OnnxTensor input =
                        OnnxTensor.createTensor(environment, buffer, shape);
                    OrtSession.Result outputs = session.run(
                        java.util.Collections.singletonMap("input_image", input))) {
                float[][] logits = (float[][]) outputs.get(0).getValue();
                float max = Math.max(logits[0][0], logits[0][1]);
                float normal = (float) Math.exp(logits[0][0] - max);
                float redness = (float) Math.exp(logits[0][1] - max);
                rednessProb = redness / (normal + redness);
                demoFallback = false;
            }
        } catch (Exception modelUnavailable) {
            eye.recycle();
            resized.recycle();
            throw new Exception(
                "AI model unavailable. Install or restore "
                + "ocushield_redness_mobile.onnx; no dummy prediction was generated.",
                modelUnavailable);
        }

        String uiLabel = rednessProb < 0.50f ? "Normal" : "Redness detected";
        boolean recommend = rednessProb >= 0.50f;

        eye.recycle();
        resized.recycle();
        Map<String, Object> result = new HashMap<>();
        result.put("uiLabel", uiLabel);
        result.put("rednessProbability", rednessProb);
        result.put("recommendOptometrist", recommend);
        result.put("demoFallback", demoFallback);
        return result;
    }

    private static Bitmap orientBitmap(Bitmap bitmap, String path)
            throws Exception {
        ExifInterface exif = new ExifInterface(path);
        int orientation = exif.getAttributeInt(
            ExifInterface.TAG_ORIENTATION, ExifInterface.ORIENTATION_NORMAL);
        Matrix matrix = new Matrix();
        switch (orientation) {
            case ExifInterface.ORIENTATION_ROTATE_90:
                matrix.postRotate(90);
                break;
            case ExifInterface.ORIENTATION_ROTATE_180:
                matrix.postRotate(180);
                break;
            case ExifInterface.ORIENTATION_ROTATE_270:
                matrix.postRotate(270);
                break;
            case ExifInterface.ORIENTATION_FLIP_HORIZONTAL:
                matrix.postScale(-1, 1);
                break;
            case ExifInterface.ORIENTATION_FLIP_VERTICAL:
                matrix.postScale(1, -1);
                break;
            default:
                return bitmap;
        }
        return Bitmap.createBitmap(
            bitmap, 0, 0, bitmap.getWidth(), bitmap.getHeight(), matrix, true);
    }
}
