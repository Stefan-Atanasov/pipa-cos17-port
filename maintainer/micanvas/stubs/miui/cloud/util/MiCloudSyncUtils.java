package miui.cloud.util;
import android.accounts.Account;
import android.content.ContentResolver;
public class MiCloudSyncUtils {
    public static boolean needActivate(String s) { return false; }
    public static boolean getAutoSyncForSim(ContentResolver r, int i, Account a, String s) { return false; }
    public static void setAutoSyncForSim(ContentResolver r, int i, Account a, String s, boolean b) {}
}
