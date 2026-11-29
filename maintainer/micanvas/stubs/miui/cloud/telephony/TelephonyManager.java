package miui.cloud.telephony;
public class TelephonyManager {
    private static final TelephonyManager I = new TelephonyManager();
    public static TelephonyManager getDefault() { return I; }
    public int getPhoneCount() { return 0; }
}
