package miui.os;
public class UserHandle {
    public static final int USER_OWNER = 0;
    public static int myUserId() { return android.os.Process.myUid() / 100000; }
}
