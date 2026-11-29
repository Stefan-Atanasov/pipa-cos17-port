package com.port.pipa.helper;

import android.app.ActivityManager;
import android.content.Context;
import android.content.pm.ApplicationInfo;
import android.content.pm.PackageManager;
import android.provider.Settings;
import android.util.Log;
import android.util.SparseBooleanArray;

import java.lang.reflect.InvocationHandler;
import java.lang.reflect.Method;
import java.lang.reflect.Proxy;
import java.util.HashSet;
import java.util.Set;

/**
 * Game in the foreground -> global pipa_game_fg = 1, else 0. pipa_port reads it and selects Xiaomi's mi_thermald game
 * profile (/sys/class/thermal/thermal_message/sconfig, GAME_THERMAL_SCENE in config.prop). On HyperOS, PowerKeeper
 * sets that scene; on ColorOS nobody does, so games ran with the daily profile (CPU caps from 38 C skin).
 *
 * A game is an app with android:appCategory="game" (ApplicationInfo.CATEGORY_GAME, the flag Android's GameManager
 * uses). The foreground state comes from ActivityManager.addOnUidImportanceListener (system API, called by
 * reflection; needs PACKAGE_USAGE_STATS, privapp whitelist in the ROM): a callback when a uid crosses the
 * IMPORTANCE_FOREGROUND line, no polling. The setting is written only when the state changes.
 *
 * helper 3.0 (BUGS 170): the same listener drives the pen near mode. Global pipa_pen_near = 1 while an app of the
 * "Apps made for the Xiaomi pen" list (Global pipa_pen_apps = "pkg,pkg"; not set = PEN_PRESET) is in the foreground,
 * or always when Global pipa_pen_near_all = 1. pipa_port writes it to the kernel (pipa_pen_buttons near_mode): a near
 * pen press is then the page key, as on HyperOS.
 */
final class GameKeeper {
    private static final String TAG = "PipaHelper.Game";
    private static final String KEY = "pipa_game_fg";
    private static final int IMPORTANCE_FOREGROUND = 100;
    private static final boolean DEBUG = false;   // true: one log line per foreground change (logs need persist.sys.assert.panic=true)

    private final Context ctx;
    private final PackageManager pm;
    private final SparseBooleanArray isGameUid = new SparseBooleanArray();
    private final Set<Integer> fgGames = new HashSet<>();
    private final Set<Integer> fgUids = new HashSet<>();   // all foreground app uids: a list change re-checks them
    private int written = -1;

    static final String PEN_APPS = "pipa_pen_apps", PEN_ALL = "pipa_pen_near_all", PEN_NEAR = "pipa_pen_near";
    /** apps made for the Xiaomi pen: Notein, StarNote (both read the page keys only; BUGS 170), Mi Canvas (BUGS 236) */
    static final String[] PEN_PRESET = { "com.orion.notein.global", "com.onyx.galaxy.global.note", "com.miui.creation" };
    private volatile Set<String> penApps = new HashSet<>();
    private boolean penAll;
    private final SparseBooleanArray isPenUid = new SparseBooleanArray();
    private final Set<Integer> fgPen = new HashSet<>();
    private int penWritten = -1;

    /** the pen app list: the user's list, or the preset when the user never changed it */
    static Set<String> penApps(android.content.ContentResolver cr) {
        Set<String> m = new HashSet<>();
        String v = Settings.Global.getString(cr, PEN_APPS);
        if (v == null) { java.util.Collections.addAll(m, PEN_PRESET); return m; }
        for (String p : v.split(",")) if (!p.trim().isEmpty()) m.add(p.trim());
        return m;
    }

    private void readPen() {
        Set<String> m = penApps(ctx.getContentResolver());
        boolean all = Settings.Global.getInt(ctx.getContentResolver(), PEN_ALL, 0) == 1;
        synchronized (this) {
            penApps = m;
            penAll = all;
            isPenUid.clear();
            fgPen.clear();
            for (int uid : fgUids) if (isPen(uid)) fgPen.add(uid);
            writePen();
        }
    }

    private boolean isPen(int uid) {
        int i = isPenUid.indexOfKey(uid);
        if (i >= 0) return isPenUid.valueAt(i);
        boolean pen = false;
        String[] pkgs = pm.getPackagesForUid(uid);
        if (pkgs != null) for (String p : pkgs) if (penApps.contains(p)) { pen = true; break; }
        isPenUid.put(uid, pen);
        return pen;
    }

    private void writePen() {
        int v = penAll || !fgPen.isEmpty() ? 1 : 0;
        if (v == penWritten) return;
        try {
            Settings.Global.putInt(ctx.getContentResolver(), PEN_NEAR, v);
            penWritten = v;
            Log.i(TAG, "pen near mode -> " + v);
        } catch (SecurityException e) {
            Log.w(TAG, "cannot write " + PEN_NEAR + ": " + e.getMessage());
        }
    }

    GameKeeper(Context ctx) {
        this.ctx = ctx;
        this.pm = ctx.getPackageManager();
    }

    /** helper 2.5: apps the user marks as games (Pipa Helper > Games), Global pipa_game_apps = "pkg,pkg" */
    static final String MANUAL = "pipa_game_apps";
    private volatile Set<String> manual = new HashSet<>();

    private void readManual() {
        Set<String> m = new HashSet<>();
        String v = Settings.Global.getString(ctx.getContentResolver(), MANUAL);
        if (v != null) for (String p : v.split(",")) if (!p.isEmpty()) m.add(p.trim());
        synchronized (this) {
            manual = m;
            isGameUid.clear();   // decide again with the new list
            // an app that is already open counts at once (before: only from its next start)
            fgGames.clear();
            for (int uid : fgUids) if (isGame(uid)) fgGames.add(uid);
            if (written != -1) write(fgGames.isEmpty() ? 0 : 1);
        }
    }

    void start() {
        write(0);   // no game at start (boot, or a helper restart)
        readManual();
        readPen();   // no app is known to be in the foreground yet: only "always" can turn it on here
        android.os.Handler main = new android.os.Handler(android.os.Looper.getMainLooper());
        ctx.getContentResolver().registerContentObserver(Settings.Global.getUriFor(MANUAL), false,
                new android.database.ContentObserver(main) {
                    @Override public void onChange(boolean self) { readManual(); }
                });
        android.database.ContentObserver penObs = new android.database.ContentObserver(main) {
            @Override public void onChange(boolean self) { readPen(); }
        };
        ctx.getContentResolver().registerContentObserver(Settings.Global.getUriFor(PEN_APPS), false, penObs);
        ctx.getContentResolver().registerContentObserver(Settings.Global.getUriFor(PEN_ALL), false, penObs);
        try {
            ActivityManager am = ctx.getSystemService(ActivityManager.class);
            Class<?> lc = Class.forName("android.app.ActivityManager$OnUidImportanceListener");
            InvocationHandler h = (proxy, m, args) -> {
                if ("onUidImportance".equals(m.getName()) && args != null && args.length >= 2) {
                    onUidImportance((Integer) args[0], (Integer) args[1]);
                    return null;
                }
                switch (m.getName()) {
                    case "hashCode": return System.identityHashCode(proxy);
                    case "equals": return proxy == args[0];
                    case "toString": return "GameKeeper.listener";
                    default: return null;
                }
            };
            Object listener = Proxy.newProxyInstance(lc.getClassLoader(), new Class<?>[]{lc}, h);
            Method add = ActivityManager.class.getMethod("addOnUidImportanceListener", lc, int.class);
            add.invoke(am, listener, IMPORTANCE_FOREGROUND);
            Log.i(TAG, "listening for foreground games");
        } catch (Throwable t) {
            Log.w(TAG, "cannot listen for foreground apps: " + t);
        }
    }

    private synchronized void onUidImportance(int uid, int importance) {
        if (DEBUG && uid >= 10000) Log.d(TAG, "uid " + uid + " importance " + importance + " game " + isGame(uid));
        boolean fg = importance <= IMPORTANCE_FOREGROUND;
        if (uid >= 10000) { if (fg) fgUids.add(uid); else fgUids.remove(uid); }
        if (isPen(uid) && (fg ? fgPen.add(uid) : fgPen.remove(uid))) writePen();
        if (!isGame(uid)) return;
        boolean changed = fg ? fgGames.add(uid) : fgGames.remove(uid);
        if (changed) write(fgGames.isEmpty() ? 0 : 1);
    }

    private boolean isGame(int uid) {
        int i = isGameUid.indexOfKey(uid);
        if (i >= 0) return isGameUid.valueAt(i);
        boolean game = false;
        String[] pkgs = pm.getPackagesForUid(uid);
        if (pkgs != null) {
            for (String p : pkgs) {
                if (manual.contains(p)) { game = true; break; }
                try {
                    ApplicationInfo ai = pm.getApplicationInfo(p, 0);
                    // appCategory="game", or the old android:isGame="true" (FLAG_IS_GAME), as Android's GameManager
                    if (ai.category == ApplicationInfo.CATEGORY_GAME || (ai.flags & ApplicationInfo.FLAG_IS_GAME) != 0) {
                        game = true;
                        break;
                    }
                } catch (PackageManager.NameNotFoundException ignored) {
                }
            }
        }
        isGameUid.put(uid, game);
        return game;
    }

    private void write(int v) {
        if (v == written) return;
        try {
            Settings.Global.putInt(ctx.getContentResolver(), KEY, v);
            written = v;
            Log.i(TAG, "game in foreground -> " + v);
        } catch (SecurityException e) {
            Log.w(TAG, "cannot write " + KEY + ": " + e.getMessage());
        }
    }
}
