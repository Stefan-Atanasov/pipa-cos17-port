package pipa.micanvas;

import android.app.ActivityOptions;
import android.graphics.Bitmap;
import android.graphics.Outline;
import android.graphics.Rect;
import android.os.Handler;
import android.os.Looper;
import android.os.Parcel;
import android.os.UserHandle;
import android.util.Log;
import android.view.View;
import android.view.ViewParent;

/**
 * Public-API versions of the hidden or MIUI-only framework calls in Mi Canvas. patch_smali.py points the app's
 * calls here. A normal app on ColorOS may not use hidden APIs (NoSuchFieldError / NoSuchMethodError = crash).
 */
public final class Compat {
    private static final String TAG = "MiCanvasCompat";

    /** Outline.mMode: 1 = round rect (Outline.getRect works), 0 = empty or path (caller fills its bounds). */
    public static int outlineMode(Outline o) {
        if (o == null || o.isEmpty()) return 0;
        return o.getRect(new Rect()) ? 1 : 0;
    }

    /**
     * MIUI blur tint layer color. Without MIUI's blur behind the panel, the half-transparent layers show the drawing
     * through it. The plain layer (no blend mode) is made opaque, so the panel is solid (day F2F2F2, night 262626).
     */
    public static int layerColor(int color, android.graphics.BlendMode mode) {
        return mode == null ? color | 0xff000000 : color;
    }

    /** PDF import: the system document picker (returns a readable content URI in getData()). */
    public static android.content.Intent pdfPick(android.content.Intent ignored) {
        return new android.content.Intent(android.content.Intent.ACTION_OPEN_DOCUMENT)
                .addCategory(android.content.Intent.CATEGORY_OPENABLE).setType("application/pdf");
    }

    /** Path for the app's ".pdf" check: the picker returns only PDFs, its content URIs carry no file name. */
    public static String pdfPath(android.net.Uri u) {
        String p = u.getPath();
        if (p == null) p = "";
        return p.toLowerCase(java.util.Locale.ROOT).endsWith(".pdf") ? p : p + ".pdf";
    }

    /** s.substring(begin, end) for a file path; for a content URI (no "." after the last "/") its display name. */
    public static String titleSub(String s, int begin, int end) {
        if (begin >= 0 && begin <= end && end <= s.length()) return s.substring(begin, end);
        if (s.startsWith("content://")) {
            String n = displayName(android.net.Uri.parse(s));
            if (n != null) {
                int d = n.lastIndexOf('.');
                return d > 0 ? n.substring(0, d) : n;
            }
        }
        return begin >= 0 && begin <= s.length() ? s.substring(begin) : s;
    }

    private static String displayName(android.net.Uri u) {
        try {
            android.app.Application app = (android.app.Application) Class.forName("android.app.ActivityThread")
                    .getMethod("currentApplication").invoke(null);
            try (android.database.Cursor c = app.getContentResolver().query(u,
                    new String[]{android.provider.OpenableColumns.DISPLAY_NAME}, null, null, null)) {
                if (c != null && c.moveToFirst()) return c.getString(0);
            }
        } catch (Throwable t) {
            Log.w(TAG, "displayName " + u, t);
        }
        return null;
    }

    /**
     * Eyedropper: the app's own window as a screen-sized bitmap (the window sits at its screen position). A normal
     * app cannot capture the whole display; the eyedropper only picks colors inside Mi Canvas.
     */
    public static android.graphics.Bitmap screenshot(android.content.Context c) {
        try {
            android.content.Context x = c;
            while (!(x instanceof android.app.Activity) && x instanceof android.content.ContextWrapper)
                x = ((android.content.ContextWrapper) x).getBaseContext();
            if (!(x instanceof android.app.Activity)) return null;
            android.view.Window w = ((android.app.Activity) x).getWindow();
            View decor = w.getDecorView();
            if (decor.getWidth() <= 0 || decor.getHeight() <= 0) return null;
            final android.graphics.Bitmap win = android.graphics.Bitmap.createBitmap(decor.getWidth(), decor.getHeight(),
                    android.graphics.Bitmap.Config.ARGB_8888);
            final int[] res = {-1};
            final java.util.concurrent.CountDownLatch done = new java.util.concurrent.CountDownLatch(1);
            android.os.HandlerThread ht = new android.os.HandlerThread("micanvas-pixelcopy");
            ht.start();
            try {
                android.view.PixelCopy.request(w, win, r -> { res[0] = r; done.countDown(); }, new Handler(ht.getLooper()));
                done.await(1500, java.util.concurrent.TimeUnit.MILLISECONDS);
            } finally {
                ht.quitSafely();
            }
            if (res[0] != android.view.PixelCopy.SUCCESS) return null;
            android.util.DisplayMetrics dm = new android.util.DisplayMetrics();
            ((android.view.WindowManager) c.getSystemService(android.content.Context.WINDOW_SERVICE)).getDefaultDisplay()
                    .getRealMetrics(dm);
            int[] loc = new int[2];
            decor.getLocationOnScreen(loc);
            if (loc[0] == 0 && loc[1] == 0 && win.getWidth() == dm.widthPixels && win.getHeight() == dm.heightPixels)
                return win;
            android.graphics.Bitmap full = android.graphics.Bitmap.createBitmap(dm.widthPixels, dm.heightPixels,
                    android.graphics.Bitmap.Config.ARGB_8888);
            new android.graphics.Canvas(full).drawBitmap(win, loc[0], loc[1], null);
            win.recycle();
            return full;
        } catch (Throwable t) {
            Log.w(TAG, "screenshot", t);
            return null;
        }
    }

    /**
     * Edge-to-edge screen without action bar (SearchActivity): pad the content's first child by the status bar height,
     * only when it really starts under the status bar.
     */
    public static void padStatusBar(final android.app.Activity a) {
        final View content = a.findViewById(android.R.id.content);
        if (content == null) return;
        content.post(new Runnable() {
            @Override public void run() {
                try {
                    if (!(content instanceof android.view.ViewGroup) || ((android.view.ViewGroup) content).getChildCount() == 0) return;
                    View c = ((android.view.ViewGroup) content).getChildAt(0);
                    android.view.WindowInsets wi = c.getRootWindowInsets();
                    if (wi == null) return;
                    int top = wi.getInsets(android.view.WindowInsets.Type.statusBars()
                            | android.view.WindowInsets.Type.displayCutout()).top;
                    int[] loc = new int[2];
                    c.getLocationOnScreen(loc);
                    if (top <= 0 || loc[1] >= top) return;
                    c.setPadding(c.getPaddingLeft(), c.getPaddingTop() + top - loc[1], c.getPaddingRight(), c.getPaddingBottom());
                } catch (Throwable t) {
                    Log.w(TAG, "padStatusBar", t);
                }
            }
        });
    }

    /** View.damageInParent(): same body as AOSP, with the public ViewParent API. */
    public static void damageInParent(View v) {
        ViewParent p = v.getParent();
        if (p != null && v.isAttachedToWindow()) p.onDescendantInvalidated(v, v);
    }

    /** new UserHandle(int). */
    public static UserHandle userHandle(int userId) {
        Parcel p = Parcel.obtain();
        try {
            p.writeInt(userId);
            p.setDataPosition(0);
            return UserHandle.readFromParcel(p);
        } finally {
            p.recycle();
        }
    }

    private static void runAll(Handler h, Runnable... rs) {
        Handler hh = h != null ? h : new Handler(Looper.getMainLooper());
        for (Runnable r : rs) if (r != null) hh.post(r);
    }

    private static ActivityOptions scaleUp(View v, int x, int y, int w, int h) {
        try {
            return ActivityOptions.makeScaleUpAnimation(v, x, y, w, h);
        } catch (Throwable t) {
            Log.w(TAG, "makeScaleUpAnimation", t);
            return ActivityOptions.makeBasic();
        }
    }

    /** MIUI ActivityOptions transitions: the AOSP scale-up animation; the callbacks run at once (no MIUI animation). */
    public static ActivityOptions makeScaleUpAnimationFromRoundedView(View v, Bitmap b, int x, int y, int w, int h,
            float radius, Handler handler, Runnable r1, Runnable r2, Runnable r3, Runnable r4) {
        ActivityOptions o = scaleUp(v, x, y, w, h);
        runAll(handler, r1, r2, r3, r4);
        return o;
    }

    public static ActivityOptions makeScaleUpDown(View v, Bitmap b, int x, int y, int w, int h, float radius,
            Handler handler, Runnable r1, Runnable r2, Runnable r3, Runnable r4, int mode) {
        ActivityOptions o = scaleUp(v, x, y, w, h);
        runAll(handler, r1, r2, r3, r4);
        return o;
    }

    public static ActivityOptions makeMiuiClipAnimation(Rect from, Rect to, float a, float b, int c, float d, boolean e) {
        return ActivityOptions.makeBasic();
    }

    public static ActivityOptions makeMiuiRoundAnimation(float a, float b, int c, float d) {
        return ActivityOptions.makeBasic();
    }
}
