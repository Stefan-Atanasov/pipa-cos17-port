package miui.util;
import android.content.Context;
import android.net.Uri;
import android.os.VibrationAttributes;
/** No MIUI linear-motor effects: every call reports "not performed" so the app falls back to plain haptics. */
public class HapticFeedbackUtil {
    public HapticFeedbackUtil(Context c, boolean b) {}
    public static boolean isSupportLinearMotorVibrate() { return false; }
    public static boolean isSupportLinearMotorVibrate(int i) { return false; }
    public boolean isSupportExtHapticFeedback(int i) { return false; }
    public boolean performHapticFeedback(int a, boolean b) { return false; }
    public boolean performHapticFeedback(int a, boolean b, int c) { return false; }
    public boolean performHapticFeedback(int a, double d, String s) { return false; }
    public boolean performHapticFeedback(VibrationAttributes v, int a, boolean b) { return false; }
    public boolean performHapticFeedback(VibrationAttributes v, int a, boolean b, int c) { return false; }
    public boolean performHapticFeedback(VibrationAttributes v, int a, double d, String s) { return false; }
    public boolean performExtHapticFeedback(int a) { return false; }
    public boolean performExtHapticFeedback(int a, boolean b) { return false; }
    public boolean performExtHapticFeedback(int a, int b) { return false; }
    public boolean performExtHapticFeedback(int a, int b, boolean c) { return false; }
    public boolean performExtHapticFeedback(int a, double d, String s) { return false; }
    public boolean performExtHapticFeedback(Uri u) { return false; }
    public boolean performExtHapticFeedback(Uri u, boolean b) { return false; }
    public boolean performExtHapticFeedback(VibrationAttributes v, int a) { return false; }
    public boolean performExtHapticFeedback(VibrationAttributes v, int a, boolean b) { return false; }
    public void stop() {}
    public void release() {}
}
