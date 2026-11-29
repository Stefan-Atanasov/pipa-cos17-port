package miui.cloud.telephony;
public class SubscriptionManager {
    private static final SubscriptionManager I = new SubscriptionManager();
    public static SubscriptionManager getDefault() { return I; }
    public int getDefaultSlotId() { return 0; }
}
