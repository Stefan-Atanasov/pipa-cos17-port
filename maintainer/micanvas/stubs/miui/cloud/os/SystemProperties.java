package miui.cloud.os;
public class SystemProperties {
    private static String raw(String k) {
        try {
            Class<?> c = Class.forName("android.os.SystemProperties");
            return (String) c.getMethod("get", String.class).invoke(null, k);
        } catch (Throwable t) { return ""; }
    }
    public static String get(String k) { String v = raw(k); return v == null ? "" : v; }
    public static String get(String k, String d) { String v = raw(k); return v == null || v.isEmpty() ? d : v; }
    public static int getInt(String k, int d) { try { return Integer.parseInt(raw(k).trim()); } catch (Throwable t) { return d; } }
    public static long getLong(String k, long d) { try { return Long.parseLong(raw(k).trim()); } catch (Throwable t) { return d; } }
    public static boolean getBoolean(String k, boolean d) {
        String v = raw(k); if (v == null || v.isEmpty()) return d;
        return v.equals("1") || v.equalsIgnoreCase("true") || v.equalsIgnoreCase("y") || v.equalsIgnoreCase("yes") || v.equalsIgnoreCase("on");
    }
}
