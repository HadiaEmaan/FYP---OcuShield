package com.ocushield.app;

import android.app.AlarmManager;
import android.app.Notification;
import android.app.NotificationChannel;
import android.app.NotificationManager;
import android.app.PendingIntent;
import android.content.BroadcastReceiver;
import android.content.Context;
import android.content.Intent;
import android.os.Build;
import java.util.concurrent.TimeUnit;

public class BreakReminderReceiver extends BroadcastReceiver {
    private static final String ACTION = "com.ocushield.app.BREAK_REMINDER";
    private static final String CHANNEL_ID = "ocushield_break_reminders";
    private static final String PREFERENCES = "ocushield_break_reminder";
    private static final int REQUEST_CODE = 2020;
    private static final int NOTIFICATION_ID = 2020;
    private static final long INTERVAL_MILLIS = TimeUnit.MINUTES.toMillis(20);

    @Override
    public void onReceive(Context context, Intent intent) {
        if (Intent.ACTION_BOOT_COMPLETED.equals(intent.getAction())) {
            if (isActive(context)) scheduleNext(context);
            return;
        }
        if (!isActive(context)) return;
        showNotification(context);
        scheduleNext(context);
    }

    static void start(Context context, String title, String body) {
        context.getSharedPreferences(PREFERENCES, Context.MODE_PRIVATE)
            .edit()
            .putBoolean("active", true)
            .putString("title", title == null ? "20-minute eye break" : title)
            .putString("body", body == null
                ? "Look at something about 20 feet away for 20 seconds."
                : body)
            .apply();
        scheduleNext(context);
    }

    static void stop(Context context) {
        context.getSharedPreferences(PREFERENCES, Context.MODE_PRIVATE)
            .edit()
            .putBoolean("active", false)
            .apply();
        AlarmManager alarmManager =
            (AlarmManager) context.getSystemService(Context.ALARM_SERVICE);
        if (alarmManager != null) {
            alarmManager.cancel(pendingIntent(context));
        }
        NotificationManager manager =
            (NotificationManager) context.getSystemService(
                Context.NOTIFICATION_SERVICE);
        if (manager != null) manager.cancel(NOTIFICATION_ID);
    }

    private static boolean isActive(Context context) {
        return context.getSharedPreferences(PREFERENCES, Context.MODE_PRIVATE)
            .getBoolean("active", false);
    }

    private static void scheduleNext(Context context) {
        AlarmManager alarmManager =
            (AlarmManager) context.getSystemService(Context.ALARM_SERVICE);
        if (alarmManager == null) return;
        long triggerAt = System.currentTimeMillis() + INTERVAL_MILLIS;
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
            alarmManager.setAndAllowWhileIdle(
                AlarmManager.RTC_WAKEUP, triggerAt, pendingIntent(context));
        } else {
            alarmManager.set(
                AlarmManager.RTC_WAKEUP, triggerAt, pendingIntent(context));
        }
    }

    private static PendingIntent pendingIntent(Context context) {
        Intent intent = new Intent(context, BreakReminderReceiver.class);
        intent.setAction(ACTION);
        int flags = PendingIntent.FLAG_UPDATE_CURRENT;
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
            flags |= PendingIntent.FLAG_IMMUTABLE;
        }
        return PendingIntent.getBroadcast(context, REQUEST_CODE, intent, flags);
    }

    private static void showNotification(Context context) {
        NotificationManager manager =
            (NotificationManager) context.getSystemService(
                Context.NOTIFICATION_SERVICE);
        if (manager == null) return;
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            NotificationChannel channel = new NotificationChannel(
                CHANNEL_ID,
                "Eye break reminders",
                NotificationManager.IMPORTANCE_DEFAULT);
            channel.setDescription("Repeating OcuShield 20-minute eye breaks");
            manager.createNotificationChannel(channel);
        }
        android.content.SharedPreferences preferences =
            context.getSharedPreferences(PREFERENCES, Context.MODE_PRIVATE);
        Intent launchIntent = context.getPackageManager()
            .getLaunchIntentForPackage(context.getPackageName());
        PendingIntent contentIntent = launchIntent == null ? null
            : PendingIntent.getActivity(
                context,
                REQUEST_CODE,
                launchIntent,
                PendingIntent.FLAG_UPDATE_CURRENT
                    | (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M
                        ? PendingIntent.FLAG_IMMUTABLE : 0));
        Notification.Builder builder = Build.VERSION.SDK_INT >= Build.VERSION_CODES.O
            ? new Notification.Builder(context, CHANNEL_ID)
            : new Notification.Builder(context);
        builder.setSmallIcon(R.drawable.ic_notification)
            .setContentTitle(preferences.getString(
                "title", "20-minute eye break"))
            .setContentText(preferences.getString(
                "body", "Look at something about 20 feet away for 20 seconds."))
            .setAutoCancel(true);
        if (contentIntent != null) builder.setContentIntent(contentIntent);
        manager.notify(NOTIFICATION_ID, builder.build());
    }
}
