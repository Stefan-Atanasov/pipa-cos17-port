package miui.os;
/** Stand-in for MIUI's miui.os.Build (Mi Canvas on ColorOS). */
public class Build extends android.os.Build {
    public static final boolean IS_MIUI = true;
    public static final boolean IS_TABLET = true;
    public static final boolean IS_STABLE_VERSION = true;
    public static final boolean IS_DEVELOPMENT_VERSION = false;
    public static final boolean IS_ALPHA_BUILD = false;
    public static final boolean IS_INTERNATIONAL_BUILD = true;
    public static final boolean IS_GLOBAL_BUILD = true;
    public static final boolean IS_CTS_BUILD = false;
    public static String getRegion() { return "GLOBAL"; }
}
