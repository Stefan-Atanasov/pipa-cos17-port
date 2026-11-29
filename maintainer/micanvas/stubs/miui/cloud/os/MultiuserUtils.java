package miui.cloud.os;
public class MultiuserUtils {
    public static int myUserId() { return android.os.Process.myUid() / 100000; }
    public static int get_USER_OWNER() { return 0; }
}
