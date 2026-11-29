package miui.cloud.sync;
import android.content.Context;
public interface SyncInfoProvider {
    int getSyncedCount(Context c);
    int getUnsyncedCount(Context c);
    int getWifiOnlyUnsyncedCount(Context c);
    int getUnSyncedSecretCount(Context c);
}
