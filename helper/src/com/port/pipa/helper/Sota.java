package com.port.pipa.helper;

import android.app.PendingIntent;
import android.content.BroadcastReceiver;
import android.content.Context;
import android.content.Intent;
import android.content.IntentFilter;
import android.content.pm.PackageInfo;
import android.content.pm.PackageInstaller;
import android.content.pm.PackageManager;
import android.util.Base64;

import org.json.JSONArray;
import org.json.JSONObject;

import java.io.File;
import java.io.FileInputStream;
import java.io.FileOutputStream;
import java.io.InputStream;
import java.io.OutputStream;
import java.net.HttpURLConnection;
import java.net.URL;
import java.nio.charset.StandardCharsets;
import java.security.KeyFactory;
import java.security.MessageDigest;
import java.security.PublicKey;
import java.security.SecureRandom;
import java.security.spec.X509EncodedKeySpec;
import java.util.ArrayList;
import java.util.Arrays;
import java.util.HashSet;
import java.util.List;
import java.util.Set;
import java.util.concurrent.CountDownLatch;
import java.util.concurrent.TimeUnit;

import javax.crypto.Cipher;
import javax.crypto.spec.IvParameterSpec;
import javax.crypto.spec.SecretKeySpec;

/**
 * OPPO SOTA app updates (helper 4.2, user 2026-12-02). SOTA ("software OTA") is OPPO's channel for newer system apps
 * between firmware releases. On ColorOS the stock updater (com.oplus.ota) asks for it, but the port removes that app:
 * its one request (/update/v6) also offers OPPO firmware for the donor, which cannot install on pipa (BUGS 91/127).
 * This client asks only for apps, with the same protocol as OPlus-Tracker sota_query.py (Jerry Tse):
 *   1. POST /update/v6 with a "sota" block -> sota.sotaVersion + sota.moduleMap.apk [{moduleName, moduleVersion}]
 *   2. POST /sotaUpdate/v1 with our installed versionCode per module -> moduleMap.apk [{..., md5, manualUrl}]
 * Requests: AES-256-CTR body; the AES key (base64) goes RSA-OAEP(SHA-1) encrypted in the protectedKey header with
 * OPPO's public CN key. No device id is sent (64 zeros, as the tool). Firmware entries in the answer are ignored.
 * Installs: newer APKs only, never one of the port's patched apps (they would lose the port's dex patches; step 7l
 * also blocks them by versionCode), md5 checked, then a PackageInstaller session (INSTALL_PACKAGES, privileged): a
 * normal app update over the ROM copy, removable with "Uninstall updates". Android refuses an APK with another
 * signature.
 */
final class Sota {
    private static final String HOST = "https://component-ota-cn.allawntech.com";
    private static final String KEY_VERSION = "1615879139745";
    private static final String KEY = "MIIBIjANBgkqhkiG9w0BAQEFAAOCAQ8AMIIBCgKCAQEApXYGXQpNL7gmMzzvajHaoZIHQQvBc2cOEhJc7/tsaO4sT0un"
            + "oQnwQKfNQCuv7qC1Nu32eCLuewe9LSYhDXr9KSBWjOcCFXVXteLO9WCaAh5hwnUoP/5/Wz0jJwBA+yqs3AaGLA9wJ0+B2lB1vLE4FZNE7exUfwUc"
            + "03fJxHG9nCLKjIZlrnAAHjRCd8mpnADwfkCEIPIGhnwq7pdkbamZcoZfZud1+fPsELviB9u447C6bKnTU4AaMcR9Y2/uI6TJUTcgyCp+ilgU0Jxe"
            + "mrSIPFk3jbCbzamQ6Shkw/jDRzYoXpBRg/2QDkbq+j3ljInu0RHDfOeXf3VBfHSnQ66HCwIDAQAB";
    private static final String ZEROS = "0000000000000000000000000000000000000000000000000000000000000000";
    /** patched by port steps (7l guard list, 5r OShare, 8m SAU, 9z Theme Store) or bundled newer (7c Games) */
    static final Set<String> PATCHED = new HashSet<>(Arrays.asList(
            "com.android.launcher", "com.android.settings", "com.android.systemui", "com.coloros.oshare",
            "com.heytap.themestore", "com.oplus.battery", "com.oplus.eyeprotect", "com.oplus.ipemanager",
            "com.oplus.wallpapers", "com.oplus.sau", "com.oplus.games"));
    private static final String ACTION = "com.port.pipa.helper.SOTA_INSTALLED";

    static final class App {
        String pkg, md5, url;
        long version, installed;
        CharSequence label;
    }

    /** the server's SOTA bundle level of the last check, e.g. C30P01(BRA3CN01) ("" = none) */
    static volatile String lastVersion = "";
    /** SOTA apps of the last check that are already at the server's version (label + installed version) */
    static volatile List<App> lastCurrent = new ArrayList<>();
    /** global setting for the service (b5): "<ro.build.version.ota>|<SOTA version>"; the service sets
     *  persist.sys.oplus.sota_ver_curr (Settings > About > Version "SOTA version"), as the stock updater does after a
     *  SOTA install. priv_app cannot set properties. */
    static final String KEY_VERSION_DONE = "pipa_sota_ver";

    /** all SOTA apps that the helper may update are at the server's bundle level */
    static void markCurrent(Context c, String sotaVersion) {
        if (sotaVersion == null || sotaVersion.isEmpty()) return;
        try {
            android.provider.Settings.Global.putString(c.getContentResolver(), KEY_VERSION_DONE,
                    otaVersion() + "|" + sotaVersion);
        } catch (SecurityException e) {
            android.util.Log.w("PipaSota", "SOTA version not stored: " + e);
        }
    }

    /** ro.build.version.ota of the donor (the port keeps it), e.g. OPD2515_11.C.09_1090_202611052354 */
    static String otaVersion() { return Status.prop("ro.build.version.ota"); }

    /** the apps with a newer SOTA build than installed, without the port's patched apps; throws on network errors */
    static List<App> check(Context c) throws Exception {
        String ota = otaVersion();
        if (ota.isEmpty() || ota.indexOf('_') < 0) throw new IllegalStateException("no ro.build.version.ota");
        long now = System.currentTimeMillis();
        JSONObject sota = new JSONObject()
                .put("sotaProtocolVersion", "2").put("sotaVersion", "V69P69")
                .put("otaUpdateTime", now - 15L * 24 * 3600 * 1000).put("frameworkVer", "10")
                .put("supportLightH", "1").put("updateViaReboot", 2)
                .put("sotaProtocolVersionNew", new JSONArray().put("apk").put("opex").put("rus"));
        JSONObject q = new JSONObject()
                .put("mode", 0).put("time", now).put("isRooted", "0").put("isLocked", true).put("type", "1")
                .put("securityPatch", "1970-01-01").put("securityPatchVendor", "1970-01-01")
                .put("cota", new JSONObject().put("cotaVersion", "").put("cotaVersionName", "").put("buildType", "user"))
                .put("opex", new JSONObject().put("check", true))
                .put("sota", sota).put("otaAppVersion", 16000021).put("deviceId", ZEROS);
        JSONObject r = post("/update/v6", q, ota);
        JSONObject s = r.optJSONObject("sota");
        String sotaVersion = s == null ? "" : s.optString("sotaVersion");
        JSONArray offered = s == null || s.optJSONObject("moduleMap") == null ? null
                : s.optJSONObject("moduleMap").optJSONArray("apk");
        List<App> out = new ArrayList<>();
        lastVersion = sotaVersion;
        if (sotaVersion.isEmpty() || offered == null) return out;
        PackageManager pm = c.getPackageManager();
        JSONArray ask = new JSONArray();
        List<App> cur = new ArrayList<>();
        for (int i = 0; i < offered.length(); i++) {
            JSONObject m = offered.getJSONObject(i);
            String p = m.optString("moduleName");
            long have = installed(pm, p);
            if (have < 0 || PATCHED.contains(p)) continue;
            if (m.optLong("moduleVersion") <= have) {
                App x = new App();
                x.pkg = p;
                x.installed = x.version = have;
                try {
                    x.label = pm.getApplicationLabel(pm.getApplicationInfo(p, 0));
                } catch (PackageManager.NameNotFoundException e) {
                    x.label = p;
                }
                cur.add(x);
                continue;
            }
            ask.put(new JSONObject().put("sotaVersion", sotaVersion).put("moduleName", p).put("moduleVersion", have));
        }
        lastCurrent = cur;
        if (ask.length() == 0) {   // nothing newer than installed: this tablet is at the server's level
            markCurrent(c, sotaVersion);
            return out;
        }
        JSONObject u = new JSONObject()
                .put("sotaProtocolVersion", "2")
                .put("sotaProtocolVersionNew", new JSONArray().put("apk").put("opex").put("rus"))
                .put("sotaVersion", "V69P69").put("updateViaReboot", 2).put("supportLightH", "1")
                .put("moduleMap", new JSONObject().put("sau", ask))
                .put("mode", 0).put("deviceId", ZEROS).put("otaVersion", ota);
        JSONObject a = post("/sotaUpdate/v1", u, ota).optJSONObject("moduleMap");
        JSONArray apks = a == null ? null : a.optJSONArray("apk");
        if (apks == null) return out;
        for (int i = 0; i < apks.length(); i++) {
            JSONObject m = apks.getJSONObject(i);
            App x = new App();
            x.pkg = m.optString("moduleName");
            x.version = m.optLong("moduleVersion");
            x.md5 = m.optString("md5").toLowerCase();
            x.url = m.optString("manualUrl", m.optString("url"));
            x.installed = installed(pm, x.pkg);
            if (x.installed < 0 || PATCHED.contains(x.pkg) || x.version <= x.installed || x.md5.length() != 32
                    || !x.url.startsWith("https://")) continue;
            try {
                x.label = pm.getApplicationLabel(pm.getApplicationInfo(x.pkg, 0));
            } catch (PackageManager.NameNotFoundException e) {
                x.label = x.pkg;
            }
            out.add(x);
        }
        return out;
    }

    private static long installed(PackageManager pm, String p) {
        try {
            PackageInfo pi = pm.getPackageInfo(p, 0);
            return pi.getLongVersionCode();
        } catch (PackageManager.NameNotFoundException e) {
            return -1;
        }
    }

    interface Progress { void step(int done, int total, CharSequence what); }

    /** downloads, checks and installs; returns the labels that failed (empty = all installed) */
    static List<CharSequence> install(Context c, List<App> apps, Progress pr) {
        List<CharSequence> failed = new ArrayList<>();
        File dir = new File(c.getCacheDir(), "sota");
        dir.mkdirs();
        for (int i = 0; i < apps.size(); i++) {
            App a = apps.get(i);
            pr.step(i, apps.size(), a.label);
            File f = new File(dir, a.pkg + ".apk");
            try {
                download(a.url, f);
                if (!a.md5.equals(md5(f))) throw new SecurityException("md5 mismatch");
                if (!installOne(c, a.pkg, f)) failed.add(a.label);
            } catch (Exception e) {
                android.util.Log.w("PipaSota", a.pkg + ": " + e);
                failed.add(a.label);
            } finally {
                f.delete();
            }
        }
        pr.step(apps.size(), apps.size(), "");
        if (failed.isEmpty()) markCurrent(c, lastVersion);
        return failed;
    }

    private static boolean installOne(Context c, String pkg, File apk) throws Exception {
        PackageInstaller pi = c.getPackageManager().getPackageInstaller();
        PackageInstaller.SessionParams sp = new PackageInstaller.SessionParams(PackageInstaller.SessionParams.MODE_FULL_INSTALL);
        sp.setAppPackageName(pkg);
        sp.setSize(apk.length());
        int id = pi.createSession(sp);
        final int[] status = {PackageInstaller.STATUS_FAILURE};
        final CountDownLatch done = new CountDownLatch(1);
        BroadcastReceiver rx = new BroadcastReceiver() {
            @Override public void onReceive(Context ctx, Intent i) {
                if (i.getIntExtra(PackageInstaller.EXTRA_SESSION_ID, -1) != id) return;
                status[0] = i.getIntExtra(PackageInstaller.EXTRA_STATUS, PackageInstaller.STATUS_FAILURE);
                if (status[0] != PackageInstaller.STATUS_SUCCESS)
                    android.util.Log.w("PipaSota", pkg + ": " + status[0] + " " + i.getStringExtra(PackageInstaller.EXTRA_STATUS_MESSAGE));
                done.countDown();
            }
        };
        c.registerReceiver(rx, new IntentFilter(ACTION), Context.RECEIVER_NOT_EXPORTED);
        try (PackageInstaller.Session s = pi.openSession(id)) {
            try (InputStream in = new FileInputStream(apk); OutputStream out = s.openWrite("base.apk", 0, apk.length())) {
                byte[] b = new byte[1 << 16];
                for (int n; (n = in.read(b)) > 0; ) out.write(b, 0, n);
                s.fsync(out);
            }
            Intent cb = new Intent(ACTION).setPackage(c.getPackageName());
            PendingIntent p = PendingIntent.getBroadcast(c, id, cb, PendingIntent.FLAG_MUTABLE | PendingIntent.FLAG_UPDATE_CURRENT);
            s.commit(p.getIntentSender());
            return done.await(5, TimeUnit.MINUTES) && status[0] == PackageInstaller.STATUS_SUCCESS;
        } finally {
            c.unregisterReceiver(rx);
        }
    }

    private static void download(String url, File f) throws Exception {
        HttpURLConnection h = (HttpURLConnection) new URL(url).openConnection();
        h.setConnectTimeout(20000);
        h.setReadTimeout(60000);
        h.setInstanceFollowRedirects(true);
        try (InputStream in = h.getInputStream(); OutputStream out = new FileOutputStream(f)) {
            if (h.getResponseCode() != 200) throw new java.io.IOException("HTTP " + h.getResponseCode());
            byte[] b = new byte[1 << 16];
            for (int n; (n = in.read(b)) > 0; ) out.write(b, 0, n);
        } finally {
            h.disconnect();
        }
    }

    private static String md5(File f) throws Exception {
        MessageDigest d = MessageDigest.getInstance("MD5");
        try (InputStream in = new FileInputStream(f)) {
            byte[] b = new byte[1 << 16];
            for (int n; (n = in.read(b)) > 0; ) d.update(b, 0, n);
        }
        StringBuilder s = new StringBuilder();
        for (byte x : d.digest()) s.append(String.format("%02x", x));
        return s.toString();
    }

    /** one encrypted request: {"params": "{\"cipher\":..,\"iv\":..}"} -> decrypted JSON of the "body" field */
    private static JSONObject post(String path, JSONObject body, String ota) throws Exception {
        SecureRandom rnd = new SecureRandom();
        byte[] key = new byte[32], iv = new byte[16];
        rnd.nextBytes(key);
        rnd.nextBytes(iv);
        PublicKey pub = KeyFactory.getInstance("RSA").generatePublic(new X509EncodedKeySpec(Base64.decode(KEY, Base64.DEFAULT)));
        Cipher rsa = Cipher.getInstance("RSA/ECB/OAEPWithSHA-1AndMGF1Padding");
        rsa.init(Cipher.ENCRYPT_MODE, pub);
        String pk = Base64.encodeToString(rsa.doFinal(Base64.encodeToString(key, Base64.NO_WRAP).getBytes(StandardCharsets.US_ASCII)), Base64.NO_WRAP);
        String stamp = String.valueOf(System.currentTimeMillis() * 1000000L + 86400L * 1000000000L);
        JSONObject protectedKey = new JSONObject().put("SCENE_1",
                new JSONObject().put("protectedKey", pk).put("version", stamp).put("negotiationVersion", KEY_VERSION));
        String colorOs = Status.prop("ro.build.version.oplusrom");     // "V17.0.0" -> "ColorOS17.0.0"
        colorOs = "ColorOS" + (colorOs.startsWith("V") ? colorOs.substring(1) : colorOs);
        Cipher aes = Cipher.getInstance("AES/CTR/NoPadding");
        aes.init(Cipher.ENCRYPT_MODE, new SecretKeySpec(key, "AES"), new IvParameterSpec(iv));
        byte[] enc = aes.doFinal(body.toString().getBytes(StandardCharsets.UTF_8));
        String params = new JSONObject().put("cipher", Base64.encodeToString(enc, Base64.NO_WRAP))
                .put("iv", Base64.encodeToString(iv, Base64.NO_WRAP)).toString();
        byte[] out = new JSONObject().put("params", params).toString().getBytes(StandardCharsets.UTF_8);

        HttpURLConnection h = (HttpURLConnection) new URL(HOST + path).openConnection();
        h.setConnectTimeout(20000);
        h.setReadTimeout(30000);
        h.setDoOutput(true);
        h.setRequestMethod("POST");
        String[][] hd = {
                {"language", "zh-CN"}, {"colorOSVersion", colorOs}, {"androidVersion", "unknown"}, {"infVersion", "1"},
                {"otaVersion", ota}, {"model", ota.substring(0, ota.indexOf('_'))}, {"mode", "taste"},
                {"nvCarrier", "10010111"}, {"brand", "OPPO"}, {"brandSota", "OPPO"}, {"osType", "domestic_OPPO"},
                {"version", "2"}, {"deviceId", ZEROS}, {"protectedKey", protectedKey.toString()},
                {"Content-Type", "application/json; charset=utf-8"}, {"romVersion", "unknown"}};
        for (String[] x : hd) h.setRequestProperty(x[0], x[1]);
        try {
            try (OutputStream o = h.getOutputStream()) { o.write(out); }
            if (h.getResponseCode() != 200) throw new java.io.IOException("HTTP " + h.getResponseCode());
            String resp;
            try (InputStream in = h.getInputStream()) { resp = new String(in.readAllBytes(), StandardCharsets.UTF_8); }
            JSONObject j = new JSONObject(resp);
            if (!j.has("body")) throw new java.io.IOException("no body (responseCode " + j.optInt("responseCode") + ")");
            JSONObject b = new JSONObject(j.getString("body"));
            Cipher dec = Cipher.getInstance("AES/CTR/NoPadding");
            dec.init(Cipher.DECRYPT_MODE, new SecretKeySpec(key, "AES"),
                    new IvParameterSpec(Base64.decode(b.getString("iv"), Base64.DEFAULT)));
            return new JSONObject(new String(dec.doFinal(Base64.decode(b.getString("cipher"), Base64.DEFAULT)), StandardCharsets.UTF_8));
        } finally {
            h.disconnect();
        }
    }
}
