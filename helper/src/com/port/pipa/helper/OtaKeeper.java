package com.port.pipa.helper;

import android.app.Notification;
import android.app.NotificationChannel;
import android.app.NotificationManager;
import android.app.PendingIntent;
import android.content.Context;
import android.content.Intent;
import android.database.ContentObserver;
import android.os.Handler;
import android.os.Looper;
import android.provider.Settings;

/**
 * 3.9: notifications for the update install, as the stock OPPO updater: a silent progress notification while
 * update_engine runs (pipa_ota 1/2), "Installed, restart" when it is done (3) and the reason when it failed (4).
 * Event driven: a ContentObserver on pipa_ota / pipa_ota_progress (written by the pipa_port service), no polling.
 * A tap opens Pipa Helper > System > Updates. 4.1: the service pauses root modules for the update (BUGS 221, step a5).
 */
final class OtaKeeper {
    private static final String CH = "ota_install";
    private static final int ID = 3302;
    private final Context c;
    private final NotificationManager nm;
    private int lastState = -1;
    private String lastProgress = "";

    OtaKeeper(Context c) {
        this.c = c;
        nm = c.getSystemService(NotificationManager.class);
    }

    void start() {
        // IMPORTANCE_LOW: progress without sound; done and failed come as their own notification on the same channel
        nm.createNotificationChannel(new NotificationChannel(CH, c.getString(R.string.ota_channel),
                NotificationManager.IMPORTANCE_LOW));
        ContentObserver o = new ContentObserver(new Handler(Looper.getMainLooper())) {
            @Override
            public void onChange(boolean selfChange) {
                safeUpdate();
            }
        };
        c.getContentResolver().registerContentObserver(Settings.Global.getUriFor(UpdateJob.KEY_OTA), false, o);
        c.getContentResolver().registerContentObserver(Settings.Global.getUriFor(UpdateJob.KEY_OTA_PROGRESS), false, o);
        c.getContentResolver().registerContentObserver(Settings.Global.getUriFor(PageActivity.KEY_MODS_ON), false, o);
        safeUpdate();
    }

    /** A notification problem must never stop the persistent process (and with it the other keepers). */
    private void safeUpdate() {
        try {
            mods();
            update();
        } catch (RuntimeException e) {
            android.util.Log.w("PipaOta", "notification update failed", e);
        }
    }

    private void update() {
        int st = Settings.Global.getInt(c.getContentResolver(), UpdateJob.KEY_OTA, 0);
        String prog = String.valueOf(Settings.Global.getString(c.getContentResolver(), UpdateJob.KEY_OTA_PROGRESS));
        if (st == lastState && (st != 1 && st != 2 || prog.equals(lastProgress))) return;
        lastState = st;
        lastProgress = prog;
        // done / failed: show each result once, not again at every start of the persistent process
        String err = String.valueOf(Settings.Global.getString(c.getContentResolver(), UpdateJob.KEY_OTA_ERROR));
        // device-protected storage: the persistent process starts before the first unlock (credential storage locked)
        android.content.SharedPreferences sp = c.createDeviceProtectedStorageContext()
                .getSharedPreferences("ota_keeper", Context.MODE_PRIVATE);
        String key = st + "|" + (st == 4 ? err : "");
        if ((st == 3 || st == 4) && key.equals(sp.getString("shown", ""))) return;
        sp.edit().putString("shown", st == 3 || st == 4 ? key : "").apply();
        UpdateJob.Info i = UpdateJob.stored(c);
        String ver = i != null ? i.version : "";
        // 4.5: Install from file: the release of the last check is not what is installed; our copy can go
        if (String.valueOf(Settings.Global.getString(c.getContentResolver(), UpdateJob.KEY_OTA_PAYLOAD)).startsWith("local:")) {
            ver = "";
            if (st == 3 || st == 4) LocalOta.cleanOwnCopy(c);
        }
        PendingIntent open = PendingIntent.getActivity(c, ID,
                new Intent().setClassName(c, c.getPackageName() + ".SystemUpdate")
                        .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK | Intent.FLAG_ACTIVITY_CLEAR_TOP),
                PendingIntent.FLAG_IMMUTABLE);
        Notification.Builder b = new Notification.Builder(c, CH).setContentIntent(open).setShowWhen(false);
        switch (st) {
            case 1:
            case 2: {
                int code = 0, pc = 0;
                try {
                    String[] p = prog.split(" ");
                    code = Integer.parseInt(p[0]);
                    pc = Integer.parseInt(p[1]);
                } catch (Exception ignored) {
                }
                b.setSmallIcon(android.R.drawable.stat_sys_download)
                        .setContentTitle(c.getString(R.string.ota_n_running, ver))
                        .setContentText(c.getString(R.string.ota_running, phase(code), pc))
                        .setProgress(100, pc, st == 1 || code < 3)
                        .setOngoing(true).setOnlyAlertOnce(true);
                break;
            }
            case 3:
                b.setSmallIcon(android.R.drawable.stat_sys_download_done)
                        .setContentTitle(c.getString(R.string.ota_n_done, ver))
                        .setContentText(c.getString(R.string.ota_done))
                        .setStyle(new Notification.BigTextStyle().bigText(c.getString(R.string.ota_done)))
                        .setOngoing(false).setAutoCancel(true);
                break;
            case 4:
                String e = err == null || err.isEmpty() || "null".equals(err) ? c.getString(R.string.ota_err_unknown) : err;
                b.setSmallIcon(android.R.drawable.stat_notify_error)
                        .setContentTitle(c.getString(R.string.ota_n_failed, ver))
                        .setContentText(e)
                        .setStyle(new Notification.BigTextStyle().bigText(c.getString(R.string.ota_failed, e)))
                        .setAutoCancel(true);
                break;
            default:   // 0: idle (after the restart, or a reset): nothing to show
                nm.cancel(ID);
                return;
        }
        nm.notify(ID, b.build());
    }

    /**
     * 4.1 (BUGS 221, service step a5): the service paused the root modules for the OTA and turned them on again after
     * the merge; they load at the next restart. One notification per pause (the service deletes the key at the next
     * start, which also resets "shown").
     */
    private void mods() {
        int n = Settings.Global.getInt(c.getContentResolver(), PageActivity.KEY_MODS_ON, 0);
        android.content.SharedPreferences sp = c.createDeviceProtectedStorageContext()
                .getSharedPreferences("ota_keeper", Context.MODE_PRIVATE);
        if (n <= 0) {
            if (sp.getBoolean("mods_shown", false)) sp.edit().putBoolean("mods_shown", false).apply();
            nm.cancel(ID + 1);
            return;
        }
        if (sp.getBoolean("mods_shown", false)) return;
        sp.edit().putBoolean("mods_shown", true).apply();
        PendingIntent open = PendingIntent.getActivity(c, ID + 1,
                new Intent().setClassName(c, c.getPackageName() + ".SystemUpdate")
                        .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK | Intent.FLAG_ACTIVITY_CLEAR_TOP),
                PendingIntent.FLAG_IMMUTABLE);
        String t = c.getString(R.string.ota_mods_on, n);
        nm.notify(ID + 1, new Notification.Builder(c, CH).setContentIntent(open).setShowWhen(false)
                .setSmallIcon(android.R.drawable.stat_notify_sync)
                .setContentTitle(c.getString(R.string.ota_n_mods_title)).setContentText(t)
                .setStyle(new Notification.BigTextStyle().bigText(t)).setAutoCancel(true).build());
    }

    private String phase(int code) {
        switch (code) {
            case 3: return c.getString(R.string.ota_ph_download);
            case 4: return c.getString(R.string.ota_ph_verify);
            case 5: return c.getString(R.string.ota_ph_finalize);
            case 11: return c.getString(R.string.ota_ph_cleanup);
            default: return c.getString(R.string.ota_ph_prepare);
        }
    }
}
