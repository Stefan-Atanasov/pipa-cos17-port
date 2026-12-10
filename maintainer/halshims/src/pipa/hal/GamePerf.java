package pipa.hal;
import android.os.*;
import java.lang.reflect.Method;

/**
 * BUGS 300 (2026-12-10): Game Assistant performance mode -> the step de floors while that game is in front.
 * COSA puts the mode into Android's own game mode (GameManagerService: Pro gaming / High = GAME_MODE_PERFORMANCE 2,
 * Balanced = STANDARD 1). On OPPO kernels oiface then boosts; pipa lacks those nodes, so the mode changed nothing.
 * Here: foreground game (gameopt type 100, from the shim) + its Android game mode (getGameMode, then a game mode
 * listener: no polling) -> sys.pipa.game_perf 1/0. hp.sh (step de) turns the power HAL's FIXED_PERFORMANCE floors on
 * while that property or Battery > High performance mode is 1 and the screen is on.
 * Everything runs on the gameopt handler thread; failures only log (then the floors simply stay off).
 */
final class GamePerf {
    static final int PERFORMANCE = 2;                 // android.app.GameManager.GAME_MODE_PERFORMANCE
    private static final String PROP = "sys.pipa.game_perf";
    private final Handler h;
    private Object gm;                                // android.app.IGameManagerService
    private Method getGameMode;
    private boolean listening;
    private Binder listener;                          // kept: the service holds only a weak link
    private String fgPkg;
    private int fgMode;
    private Boolean on;                               // last value written (null = unknown: write once)

    GamePerf(Handler h) { this.h = h; }

    /** a game came to the front (type 100 status 3/11/12) */
    void foreground(String pkg) {
        if (pkg == null || pkg.isEmpty()) return;
        if (!pkg.equals(fgPkg)) { fgPkg = pkg; fgMode = mode(pkg); }
        apply();
    }

    /** the game left the front (type 100 status 1) */
    void background() { fgPkg = null; apply(); }

    private void changed(String pkg, int to) {
        if (pkg != null && pkg.equals(fgPkg)) { fgMode = to; apply(); }
    }

    private void apply() {
        boolean want = fgPkg != null && fgMode == PERFORMANCE;
        if (on != null && on == want) return;
        on = want;
        try {
            Class.forName("android.os.SystemProperties").getMethod("set", String.class, String.class)
                .invoke(null, PROP, want ? "1" : "0");
            android.util.Log.i("gameopt", "game perf " + (want ? "on " + fgPkg : "off"));
        } catch (Throwable t) { android.util.Log.w("gameopt", "game perf prop: " + t); }
    }

    private int mode(String pkg) {
        try {
            if (gm == null) {
                IBinder b = (IBinder) Class.forName("android.os.ServiceManager")
                    .getMethod("getService", String.class).invoke(null, "game");
                if (b == null) return 0;
                gm = Class.forName("android.app.IGameManagerService$Stub")
                    .getMethod("asInterface", IBinder.class).invoke(null, b);
                getGameMode = gm.getClass().getMethod("getGameMode", String.class, int.class);
            }
            if (!listening) listen();
            return (Integer) getGameMode.invoke(gm, pkg, 0);
        } catch (Throwable t) {
            android.util.Log.w("gameopt", "game mode: " + t);
            gm = null;
            return 0;
        }
    }

    /** IGameModeListener.onGameModeChanged(String pkg, int from, int to, int userId), oneway, code 1 */
    private void listen() throws Exception {
        final String d = "android.app.IGameModeListener";
        Binder l = listener = new Binder() {
            @Override protected boolean onTransact(int code, Parcel in, Parcel out, int flags) {
                if (code != 1) return false;
                in.enforceInterface(d);
                String pkg = in.readString();
                in.readInt();
                int to = in.readInt();
                h.post(() -> changed(pkg, to));
                return true;
            }
        };
        Object proxy = Class.forName(d + "$Stub").getMethod("asInterface", IBinder.class).invoke(null, l);
        gm.getClass().getMethod("addGameModeListener", Class.forName(d)).invoke(gm, proxy);
        listening = true;
    }
}
