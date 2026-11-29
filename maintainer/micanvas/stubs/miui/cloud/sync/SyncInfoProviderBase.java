package miui.cloud.sync;
import android.content.Context;
import android.database.Cursor;
import android.net.Uri;
public class SyncInfoProviderBase implements SyncInfoProvider {
    public SyncInfoProviderBase() {}
    public int getSyncedCount(Context c) { return 0; }
    public int getUnsyncedCount(Context c) { return 0; }
    public int getWifiOnlyUnsyncedCount(Context c) { return 0; }
    public int getUnSyncedSecretCount(Context c) { return 0; }
    public boolean isDebug() { return false; }
    public int queryCount(Context c, Uri uri, String sel, String[] args) {
        try (Cursor cur = c.getContentResolver().query(uri, null, sel, args, null)) {
            return cur == null ? 0 : cur.getCount();
        } catch (Throwable t) { return 0; }
    }
}
