package com.port.pipa.helper;

import android.app.Activity;
import android.app.AlertDialog;
import android.content.Context;
import android.content.Intent;
import android.net.Uri;
import android.os.ParcelFileDescriptor;
import android.provider.Settings;
import android.system.Os;
import android.widget.Toast;

import java.io.File;
import java.io.FileInputStream;
import java.io.FileOutputStream;
import java.io.IOException;
import java.io.InputStream;
import java.io.OutputStream;
import java.nio.ByteBuffer;
import java.nio.ByteOrder;
import java.nio.channels.FileChannel;
import java.nio.charset.StandardCharsets;

/**
 * 4.5 (BUGS 289): System > "Install from file": a port OTA zip on the tablet (e.g. Downloads), installed like an
 * online update (service.sh ota_check: update_engine, one restart at the end). The helper picks the file (system file
 * picker), reads payload.bin's data offset and size and payload_properties.txt from the zip, and hands the service
 * "local:<path below /data/media/0>|offset|size|headers" in global pipa_ota_payload. The service copies the file to
 * /data/ota_package (update_engine reads only there) and removes the copy afterwards. A file the service cannot
 * reach by path (another provider, or a name with spaces) is copied into the helper's own folder in shared storage
 * first and removed after the copy is handed over. update_engine checks the payload signature and, for a delta,
 * the source build: a wrong file fails without changing anything.
 */
final class LocalOta {
    static final int REQ = 4501;
    private static final String TAG = "PipaHelper.LocalOta";
    private static final String OWN = "local-ota.zip";

    private LocalOta() {
    }

    static void pick(Activity a) {
        Intent i = new Intent(Intent.ACTION_OPEN_DOCUMENT).addCategory(Intent.CATEGORY_OPENABLE).setType("*/*")
                .putExtra(Intent.EXTRA_MIME_TYPES, new String[]{"application/zip", "application/x-zip-compressed",
                        "application/octet-stream"});
        try {
            a.startActivityForResult(i, REQ);
        } catch (Exception e) {
            Toast.makeText(a, R.string.lota_no_picker, Toast.LENGTH_LONG).show();
        }
    }

    /** The zip's payload: data offset and size of payload.bin, the header lines joined with ';' */
    static final class Payload {
        long off, size;
        String hdr;
    }

    /** Reads the central directory (Zip64 too); payload.bin must be stored, as update_engine reads it in place. */
    static Payload parse(FileChannel ch) throws IOException {
        long len = ch.size();
        int tail = (int) Math.min(len, 65557);
        ByteBuffer t = read(ch, len - tail, tail);
        int e = -1;
        for (int p = tail - 22; p >= 0; p--) if (t.getInt(p) == 0x06054b50) { e = p; break; }
        if (e < 0) throw new IOException("not a zip");
        long n = t.getShort(e + 10) & 0xffff, cdSize = t.getInt(e + 12) & 0xffffffffL, cdOff = t.getInt(e + 16) & 0xffffffffL;
        if (cdOff == 0xffffffffL || n == 0xffff) {   // Zip64: locator right before the EOCD
            if (e < 20 || t.getInt(e - 20) != 0x07064b50) throw new IOException("zip64 locator missing");
            ByteBuffer z = read(ch, t.getLong(e - 12), 56);
            if (z.getInt(0) != 0x06064b50) throw new IOException("zip64 record missing");
            n = z.getLong(32);
            cdSize = z.getLong(40);
            cdOff = z.getLong(48);
        }
        if (cdSize > 16 << 20) throw new IOException("central directory too big");
        ByteBuffer cd = read(ch, cdOff, (int) cdSize);
        Payload r = new Payload();
        long propOff = -1, propSize = 0;
        int p = 0;
        for (long k = 0; k < n; k++) {
            if (cd.getInt(p) != 0x02014b50) throw new IOException("bad central directory");
            int method = cd.getShort(p + 10) & 0xffff;
            long csize = cd.getInt(p + 20) & 0xffffffffL, usize = cd.getInt(p + 24) & 0xffffffffL;
            int fn = cd.getShort(p + 28) & 0xffff, ex = cd.getShort(p + 30) & 0xffff, cm = cd.getShort(p + 32) & 0xffff;
            long lh = cd.getInt(p + 42) & 0xffffffffL;
            byte[] nb = new byte[fn];
            cd.position(p + 46);
            cd.get(nb);
            String name = new String(nb, StandardCharsets.UTF_8);
            for (int x = p + 46 + fn; x + 4 <= p + 46 + fn + ex; ) {   // Zip64 extra: the 0xffffffff fields in order
                int id = cd.getShort(x) & 0xffff, sz = cd.getShort(x + 2) & 0xffff, q = x + 4;
                if (id == 1) {
                    if (usize == 0xffffffffL) { usize = cd.getLong(q); q += 8; }
                    if (csize == 0xffffffffL) { csize = cd.getLong(q); q += 8; }
                    if (lh == 0xffffffffL) lh = cd.getLong(q);
                }
                x += 4 + sz;
            }
            if (name.equals("payload.bin") || name.equals("payload_properties.txt")) {
                if (method != 0) throw new IOException(name + " is compressed");
                ByteBuffer h = read(ch, lh, 30);
                if (h.getInt(0) != 0x04034b50) throw new IOException("bad local header");
                long data = lh + 30 + (h.getShort(26) & 0xffff) + (h.getShort(28) & 0xffff);
                if (name.equals("payload.bin")) { r.off = data; r.size = usize; }
                else { propOff = data; propSize = usize; }
            }
            p += 46 + fn + ex + cm;
        }
        if (r.size <= 0) throw new IOException("no payload.bin");
        if (propOff < 0 || propSize <= 0 || propSize > 4096) throw new IOException("no payload_properties.txt");
        ByteBuffer pb = read(ch, propOff, (int) propSize);
        String props = new String(pb.array(), 0, (int) propSize, StandardCharsets.UTF_8).trim();
        StringBuilder sb = new StringBuilder();
        for (String l : props.split("\n")) {
            l = l.trim();
            if (l.isEmpty()) continue;
            if (!l.matches("[A-Z_]+=[A-Za-z0-9+/=]+")) throw new IOException("bad payload_properties.txt");
            if (sb.length() > 0) sb.append(';');
            sb.append(l);
        }
        if (sb.indexOf("FILE_HASH=") < 0 || sb.indexOf("METADATA_HASH=") < 0)
            throw new IOException("bad payload_properties.txt");
        r.hdr = sb.toString();
        return r;
    }

    private static ByteBuffer read(FileChannel ch, long pos, int n) throws IOException {
        ByteBuffer b = ByteBuffer.allocate(n).order(ByteOrder.LITTLE_ENDIAN);
        while (b.hasRemaining()) if (ch.read(b, pos + b.position()) < 0) throw new IOException("short read");
        b.flip();
        return b;
    }

    /** The file's path below /data/media/0 when the service can use it as it is, else null */
    static String sharedPath(int fd) {
        String p;
        try {
            p = Os.readlink("/proc/self/fd/" + fd);
        } catch (Exception e) {
            return null;
        }
        for (String root : new String[]{"/storage/emulated/0/", "/data/media/0/", "/mnt/user/0/emulated/0/"}) {
            if (p.startsWith(root)) {
                String rel = p.substring(root.length());
                return rel.matches("[A-Za-z0-9._/@+=,-]+") && !rel.contains("..") ? rel : null;
            }
        }
        return null;
    }

    /** Activity result: check the zip on a thread, then confirm and hand it to the service */
    static void picked(Activity a, Uri uri) {
        Context app = a.getApplicationContext();
        Toast.makeText(a, R.string.lota_checking, Toast.LENGTH_SHORT).show();
        new Thread(() -> {
            String name = uri.getLastPathSegment();
            String rel = null, err = null;
            Payload pl = null;
            long fileSize = 0;
            try (ParcelFileDescriptor pfd = app.getContentResolver().openFileDescriptor(uri, "r");
                 FileInputStream in = new FileInputStream(pfd.getFileDescriptor())) {
                FileChannel ch = in.getChannel();
                fileSize = ch.size();
                pl = parse(ch);
                rel = sharedPath(pfd.getFd());
            } catch (Exception e) {
                err = e.getMessage();
            }
            String n0 = name == null ? "" : name.substring(name.lastIndexOf('/') + 1);
            try (android.database.Cursor cu = app.getContentResolver().query(uri,
                    new String[]{android.provider.OpenableColumns.DISPLAY_NAME}, null, null, null)) {
                if (cu != null && cu.moveToFirst() && cu.getString(0) != null) n0 = cu.getString(0);
            } catch (Exception ignored) {
            }
            final String fname = n0;
            final Payload fp = pl;
            final String frel = rel, ferr = err;
            final long fsize = fileSize;
            a.runOnUiThread(() -> {
                if (a.isFinishing() || a.isDestroyed()) return;
                if (fp == null) {
                    new AlertDialog.Builder(a).setTitle(R.string.lota_title)
                            .setMessage(a.getString(R.string.lota_bad, String.valueOf(ferr))).setPositiveButton(android.R.string.ok, null).show();
                    return;
                }
                String size = fsize >= 1_000_000_000L ? String.format(java.util.Locale.getDefault(), "%.1f GB", fsize / 1e9)
                        : Math.max(1, fsize / 1_000_000) + " MB";
                new AlertDialog.Builder(a).setTitle(R.string.lota_title)
                        .setMessage(a.getString(R.string.lota_confirm, fname, size, Status.build()))
                        .setPositiveButton(R.string.ota_install_now, (d, w) -> start(a, uri, fp, frel))
                        .setNegativeButton(android.R.string.cancel, null).show();
            });
        }, "pipa-local-ota").start();
    }

    private static void start(Activity a, Uri uri, Payload pl, String rel) {
        Context app = a.getApplicationContext();
        int st = Settings.Global.getInt(app.getContentResolver(), UpdateJob.KEY_OTA, 0);
        if (st == 1 || st == 2) return;
        new Thread(() -> {
            String path = rel;
            if (path == null) {   // not reachable by path: copy into our own shared folder first
                a.runOnUiThread(() -> Toast.makeText(app, R.string.lota_copying, Toast.LENGTH_LONG).show());
                File dir = app.getExternalFilesDir(null);
                File f = dir == null ? null : new File(dir, OWN);
                try (InputStream in = app.getContentResolver().openInputStream(uri);
                     OutputStream out = new FileOutputStream(f)) {
                    byte[] b = new byte[1 << 20];
                    for (int k; (k = in.read(b)) > 0; ) out.write(b, 0, k);
                    path = "Android/data/" + app.getPackageName() + "/files/" + OWN;
                } catch (Exception e) {
                    if (f != null) f.delete();
                    android.util.Log.w(TAG, "copy failed", e);
                    a.runOnUiThread(() -> Toast.makeText(app, R.string.lota_copy_failed, Toast.LENGTH_LONG).show());
                    return;
                }
            }
            String v = "local:" + path + "|" + pl.off + "|" + pl.size + "|" + pl.hdr;
            boolean ok = Settings.Global.putString(app.getContentResolver(), UpdateJob.KEY_OTA_PAYLOAD, v)
                    && Status.putGlobal(app, UpdateJob.KEY_OTA, 1);
            android.util.Log.i(TAG, "install from file: " + path + " (" + pl.size + " bytes payload), " + ok);
            if (!ok) a.runOnUiThread(() -> Toast.makeText(app, R.string.pen_no_perm, Toast.LENGTH_LONG).show());
        }, "pipa-local-ota-start").start();
    }

    /** After the install (done or failed): our own copy is no longer needed */
    static void cleanOwnCopy(Context c) {
        File dir = c.getExternalFilesDir(null);
        if (dir != null) new File(dir, OWN).delete();
    }
}
