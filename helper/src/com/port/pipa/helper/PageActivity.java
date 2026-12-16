package com.port.pipa.helper;

import android.app.Activity;
import android.app.AlertDialog;
import android.content.ActivityNotFoundException;
import android.content.Intent;
import android.database.ContentObserver;
import android.net.Uri;
import android.os.Bundle;
import android.os.Handler;
import android.os.Looper;
import android.provider.Settings;
import android.view.View;
import android.widget.LinearLayout;
import android.widget.Switch;
import android.widget.Toast;

/**
 * helper 2.5: one menu page of the Pipa Helper app (EXTRA_PAGE). Switches write the settings that the ROM reads
 * (pipa_port service.sh, the helper keepers); a ColorOS setting gets a link to its ColorOS page, not a copy.
 */
public final class PageActivity extends Activity {
    static final String EXTRA_PAGE = "page";
    static final String REPO_ISSUES = "https://github.com/Stefan-Atanasov/pipa-cos17-port/issues";
    static final String SUPPORT_GROUP = "https://t.me/cosforpipa";   // Telegram support group (user, 2026-12-10)
    /** 4.2 (user: "changelog somewhere permanent"): all versions; sync_port_repo.sh copies it with each release */
    static final String REPO_CHANGELOG = "https://github.com/Stefan-Atanasov/pipa-cos17-port/blob/main/CHANGELOG.md";

    private final Handler h = new Handler(Looper.getMainLooper());
    private Runnable onChange;
    private final ContentObserver obs = new ContentObserver(h) {
        @Override public void onChange(boolean self) { if (onChange != null) onChange.run(); }
    };
    private String[] watched = new String[0];
    private View updRow; // 3.8: "Check for updates" row (the Settings update card scrolls to it)

    @Override
    protected void onActivityResult(int req, int res, android.content.Intent data) {
        super.onActivityResult(req, res, data);
        if (req == LocalOta.REQ && res == RESULT_OK && data != null && data.getData() != null) LocalOta.picked(this, data.getData());
    }

    @Override
    protected void onCreate(Bundle b) {
        super.onCreate(b);
        Ui.transitions(this);
        String page = getIntent().getStringExtra(EXTRA_PAGE);
        if (page == null) page = "updates";   // .SystemUpdate alias (Settings update card & OTA notifications)
        switch (page) {
            case "pen": pen(); break;
            case "keyboard": keyboard(); break;
            case "effects": effects(); break;
            case "games": games(); break;
            case "updates": updates(); break;
            default: system(); break;
        }
        // 3.8 (BUGS 219): opened from the Settings update card (alias .SystemUpdate, com.oplus.ota.MAIN): check at once
        if (b == null && "com.oplus.ota.MAIN".equals(getIntent().getAction()) && updRow != null) {
            View r = updRow;
            r.post(() -> r.requestRectangleOnScreen(new android.graphics.Rect(0, 0, r.getWidth(), r.getHeight()), true));
            checkNow();
        }
    }

    private LinearLayout start(int title) {
        return Ui.page(this, getString(title), true);
    }

    private void watch(Runnable r, String... keys) {
        onChange = r;
        watched = keys;
        r.run();
    }

    @Override
    protected void onResume() {
        super.onResume();
        for (String k : watched) {
            getContentResolver().registerContentObserver(Settings.Global.getUriFor(k), false, obs);
        }
        if (onChange != null) onChange.run();
    }

    @Override
    protected void onPause() {
        getContentResolver().unregisterContentObserver(obs);
        super.onPause();
    }

    private void go(Intent i) {
        try {
            startActivity(i);
        } catch (ActivityNotFoundException e) {
            Toast.makeText(this, R.string.ui_no_page, Toast.LENGTH_SHORT).show();
        }
    }

    private Switch globalToggle(LinearLayout k, String sym, int title, int sum, String key, int def) {
        Switch[] ref = new Switch[1];
        ref[0] = Ui.toggle(k, sym, getString(title), getString(sum), Status.global(this, key, def), (sw, on) -> {
            if (!Status.putGlobal(this, key, on ? 1 : 0)) {
                Toast.makeText(this, R.string.pen_no_perm, Toast.LENGTH_LONG).show();
                sw.setChecked(!on);
            }
        });
        return ref[0];
    }

    // ------------------------------------------------------------------ Pen

    private static final int[] DBL_MODES = { 1, 2, 3, 0 };
    private static final int[] DBL_LABELS = { R.string.ipe_eraser, R.string.ipe_last_pen, R.string.ipe_pick_color,
            R.string.ipe_off };
    private static final int[] SGL_MODES = { 4, 1, 2, 3, 0 };
    private static final int[] SGL_LABELS = { R.string.ipe_wheel, R.string.ipe_eraser, R.string.ipe_last_pen,
            R.string.ipe_pick_color, R.string.ipe_off };

    private void pen() {
        LinearLayout col = start(R.string.m_pen);
        LinearLayout k = Ui.card(col);
        View state = Ui.link(k, "✎", getString(R.string.pen_name), "", v -> go(new Intent(Settings.ACTION_BLUETOOTH_SETTINGS)));
        Ui.divider(k);
        View buttons = Ui.link(k, "◉", getString(R.string.pen_title), "",
                v -> Ui.open(this, new Intent(this, PenSettingsActivity.class)));

        k = Ui.card(col);
        globalToggle(k, "◎", R.string.pen_always, R.string.pen_always_sum, "pipa_pen_always", 0);

        Ui.header(col, getString(R.string.pen_h_oppo));
        k = Ui.card(col);
        View dbl = Ui.link(k, "✐", getString(R.string.ipe_front), "",
                v -> choose(R.string.ipe_front, "ipe_pencil_double_click", 1, DBL_MODES, DBL_LABELS));
        Ui.divider(k);
        View sgl = Ui.link(k, "◌", getString(R.string.ipe_back), "",
                v -> choose(R.string.ipe_back, "ipe_pencil_single_click", 4, SGL_MODES, SGL_LABELS));
        Ui.note(k, getString(R.string.ipe_note));
        Ui.enter(col);

        watch(() -> {
            boolean on = Status.penConnected(this);
            int bat = Status.penBattery(this);
            Ui.setSummary(state, on ? (bat >= 0 ? getString(R.string.hero_pen_bat, bat) : getString(R.string.hero_pen_on))
                    : getString(R.string.pen_not_connected));
            Ui.setSummary(buttons, buttonsSummary());
            Ui.setSummary(dbl, modeLabel(Settings.Global.getInt(getContentResolver(), "ipe_pencil_double_click", 1),
                    DBL_MODES, DBL_LABELS));
            Ui.setSummary(sgl, modeLabel(Settings.Global.getInt(getContentResolver(), "ipe_pencil_single_click", 4),
                    SGL_MODES, SGL_LABELS));
        }, "ipe_pencil_connect_state", "ipe_pencil_battery_level", "ipe_pencil_double_click",
                "ipe_pencil_single_click", PenSettingsActivity.KEY);
    }

    private String buttonsSummary() {
        String v = Settings.Global.getString(getContentResolver(), PenSettingsActivity.KEY);
        String[] p = (v == null ? PenSettingsActivity.DEFAULT : v).trim().split("\\s+");
        int[] far = { R.string.pen_far_off, R.string.pen_far_page, R.string.pen_far_stylus, R.string.pen_far_custom };
        int m = 1;
        try { m = Math.max(0, Math.min(3, Integer.parseInt(p[0]))); } catch (NumberFormatException ignored) { }
        return getString(R.string.pen_buttons_sum, getString(far[m]));
    }

    private String modeLabel(int mode, int[] modes, int[] labels) {
        for (int i = 0; i < modes.length; i++) if (modes[i] == mode) return getString(labels[i]);
        return String.valueOf(mode);
    }

    private void choose(int title, String key, int def, int[] modes, int[] labels) {
        int cur = Settings.Global.getInt(getContentResolver(), key, def), sel = 0;
        String[] items = new String[modes.length];
        for (int i = 0; i < modes.length; i++) {
            items[i] = getString(labels[i]);
            if (modes[i] == cur) sel = i;
        }
        new AlertDialog.Builder(this)
                .setTitle(title)
                .setSingleChoiceItems(items, sel, (d, which) -> {
                    if (!Status.putGlobal(this, key, modes[which])) {
                        Toast.makeText(this, R.string.pen_no_perm, Toast.LENGTH_LONG).show();
                    }
                    d.dismiss();
                })
                .setNegativeButton(android.R.string.cancel, null)
                .show();
    }

    // ------------------------------------------------------------------ Keyboard case

    private void keyboard() {
        LinearLayout col = start(R.string.m_keyboard);
        LinearLayout k = Ui.card(col);
        View state = Ui.row(k, "⌨", getString(R.string.kb_name), "", null, null);

        Ui.header(col, getString(R.string.kb_h_keys));
        k = Ui.card(col);
        View sup = Ui.link(k, "⌘", getString(R.string.kb_super), "", v -> chooseSuper());
        Ui.note(k, getString(R.string.kb_super_note));

        // 4.0 (BUGS 233): OPPO's own touchpad page (Settings TrackpadActivity: touchpad on/off, tap to click, scroll
        // direction, pointer speed, gesture guide). It works with the Xiaomi cover's touchpad (kernel walt-hi18), but
        // ColorOS shows its entry only for OPPO keyboards. Needs com.oplus.permission.safe.SETTINGS (privileged, step a4).
        Ui.header(col, getString(R.string.kb_h_touchpad));
        k = Ui.card(col);
        Ui.link(k, "▢", getString(R.string.kb_touchpad), getString(R.string.kb_touchpad_sum), v -> {
            try {
                startActivity(new Intent("oplus.intent.action.settings.TRACKPAD"));
            } catch (ActivityNotFoundException | SecurityException e) {
                Toast.makeText(this, R.string.ui_no_page, Toast.LENGTH_SHORT).show();
            }
        });
        Ui.enter(col);
        watch(() -> {
            Ui.setSummary(state, getString(Status.keyboard(this) ? R.string.hero_kb_on : R.string.hero_kb_off));
            Ui.setSummary(sup, superLabel(Settings.Global.getString(getContentResolver(), "pipa_kb_super")));
        }, "pipa_kb_super");
    }

    private String superLabel(String a) {
        if (a == null || a.equals("default")) return getString(R.string.kb_super_default);
        if (a.startsWith("app:")) {
            android.content.ComponentName cn = android.content.ComponentName.unflattenFromString(a.substring(4));
            try {
                return getString(R.string.pen_a_open, getPackageManager().getActivityInfo(cn, 0).loadLabel(getPackageManager()));
            } catch (Exception e) {
                return a.substring(4);
            }
        }
        for (int i = 0; i < PenSettingsActivity.ACTIONS.length; i++) {
            if (PenSettingsActivity.ACTIONS[i].equals(a)) return getString(PenSettingsActivity.LABELS[i]);
        }
        return a;
    }

    private void chooseSuper() {
        java.util.List<String> keys = new java.util.ArrayList<>();
        java.util.List<String> labels = new java.util.ArrayList<>();
        keys.add("default");
        labels.add(getString(R.string.kb_super_default));
        for (int i = 0; i < PenSettingsActivity.ACTIONS.length; i++) {
            keys.add(PenSettingsActivity.ACTIONS[i]);
            labels.add(getString(PenSettingsActivity.LABELS[i]));
        }
        String cur = Settings.Global.getString(getContentResolver(), "pipa_kb_super");
        int sel = Math.max(0, keys.indexOf(cur == null ? "default" : cur));
        new AlertDialog.Builder(this).setTitle(R.string.kb_super)
                .setSingleChoiceItems(labels.toArray(new String[0]), sel, (d, w) -> {
                    d.dismiss();
                    String key = keys.get(w);
                    if (PenSettingsActivity.APP.equals(key)) pickSuperApp();
                    else putSuper(key);
                })
                .setNegativeButton(android.R.string.cancel, null).show();
    }

    private void putSuper(String v) {
        try {
            Settings.Global.putString(getContentResolver(), "pipa_kb_super", v);
        } catch (SecurityException e) {
            Toast.makeText(this, R.string.pen_no_perm, Toast.LENGTH_LONG).show();
        }
    }

    private void pickSuperApp() {
        android.content.pm.PackageManager pm = getPackageManager();
        Intent main = new Intent(Intent.ACTION_MAIN).addCategory(Intent.CATEGORY_LAUNCHER);
        java.util.TreeMap<String, String> apps = new java.util.TreeMap<>(String.CASE_INSENSITIVE_ORDER);
        for (android.content.pm.ResolveInfo ri : pm.queryIntentActivities(main, 0)) {
            apps.put(ri.loadLabel(pm) + "\u0000" + ri.activityInfo.packageName,
                    ri.activityInfo.packageName + "/" + ri.activityInfo.name);
        }
        String[] names = new String[apps.size()], comps = new String[apps.size()];
        int i = 0;
        for (java.util.Map.Entry<String, String> e : apps.entrySet()) {
            names[i] = e.getKey().substring(0, e.getKey().indexOf('\u0000'));
            comps[i++] = e.getValue();
        }
        new AlertDialog.Builder(this).setTitle(R.string.pen_pick_app)
                .setItems(names, (d, w) -> putSuper("app:" + comps[w]))
                .setNegativeButton(android.R.string.cancel, null).show();
    }

    // ------------------------------------------------------------------ Effects

    // helper 2.8 (user): Rich (2) and Smooth (3, stock default) only; Light (4) dropped the full-scene continuity
    private static final int[] TIERS = { 2, 3 };
    private static final int[] TIER_LABELS = { R.string.fx_tier_rich, R.string.fx_tier_smooth };
    private static final float[] SCALES = { 0f, 0.5f, 0.75f, 1f, 1.5f, 2f };
    private static final int[] SCALE_LABELS = { R.string.fx_speed_off, R.string.fx_speed_05, R.string.fx_speed_075,
            R.string.fx_speed_1, R.string.fx_speed_15, R.string.fx_speed_2 };
    private static final String[] SCALE_KEYS = { Settings.Global.WINDOW_ANIMATION_SCALE,
            Settings.Global.TRANSITION_ANIMATION_SCALE, Settings.Global.ANIMATOR_DURATION_SCALE };
    private View applyCard, rebootRow, rebootDiv;
    private final java.util.List<Runnable> fxRefresh = new java.util.ArrayList<>();

    private int sysInt(String k, int def) { return Settings.System.getInt(getContentResolver(), k, def); }

    private boolean putSys(String k, int v) {
        try {
            return Settings.System.putInt(getContentResolver(), k, v);
        } catch (RuntimeException e) {
            Toast.makeText(this, R.string.pen_no_perm, Toast.LENGTH_LONG).show();
            return false;
        }
    }

    private void needRestart() {
        if (applyCard.getVisibility() != View.VISIBLE) {
            applyCard.setVisibility(View.VISIBLE);
            applyCard.setAlpha(0f);
            applyCard.animate().alpha(1f).setDuration(250).start();
        }
    }

    /** a switch for an int setting; restart = SystemUI and the launcher read it at their start */
    private void fxToggle(LinearLayout k, String sym, int title, int sum, boolean system, String key, int onValue,
            int def, boolean restart) {
        Switch[] sw = new Switch[1];
        java.util.function.IntSupplier cur = () -> system ? sysInt(key, def)
                : Settings.Global.getInt(getContentResolver(), key, def);
        sw[0] = Ui.toggle(k, sym, getString(title), getString(sum), cur.getAsInt() == onValue, (b, on) -> {
            int v = on ? onValue : 1 - onValue;
            if (cur.getAsInt() == v) return;
            boolean ok = system ? putSys(key, v) : Status.putGlobal(this, key, v);
            if (!ok) { b.setChecked(!on); return; }
            if (restart) needRestart();
        });
        fxRefresh.add(() -> sw[0].setChecked(cur.getAsInt() == onValue));
    }

    /**
     * 3.2 Extra dim (Android's Reduce bright colors): ColorOS keeps the system feature (ColorDisplayService, works on
     * pipa) but its Settings page is empty (catalyst screen OPPO does not show). Same Secure keys as AOSP Settings.
     */
    private void extraDim(LinearLayout col) {
        Ui.header(col, getString(R.string.fx_h_dim));
        LinearLayout k = Ui.card(col);
        android.content.ContentResolver cr = getContentResolver();
        Switch on = Ui.toggle(k, "◐", getString(R.string.fx_dim), getString(R.string.fx_dim_sum),
                Settings.Secure.getInt(cr, ExtraDimTile.KEY_ON, 0) == 1, (b, v) -> {
                    if (!ExtraDimTile.put(this, ExtraDimTile.KEY_ON, v ? 1 : 0)) b.setChecked(!v);
                });
        Ui.divider(k);
        LinearLayout r = Ui.row(k, "☀", getString(R.string.fx_dim_level), "", null, null);
        android.widget.SeekBar bar = new android.widget.SeekBar(this);
        bar.setMax(100);
        bar.setProgress(Settings.Secure.getInt(cr, ExtraDimTile.KEY_LEVEL, ExtraDimTile.DEFAULT_LEVEL));
        bar.setProgressTintList(android.content.res.ColorStateList.valueOf(Ui.accent(this)));
        bar.setThumbTintList(android.content.res.ColorStateList.valueOf(Ui.accent(this)));
        Ui.setSummary(r, bar.getProgress() + " %");
        bar.setOnSeekBarChangeListener(new android.widget.SeekBar.OnSeekBarChangeListener() {
            @Override public void onProgressChanged(android.widget.SeekBar sb, int p, boolean user) {
                Ui.setSummary(r, p + " %");
                if (user) ExtraDimTile.put(PageActivity.this, ExtraDimTile.KEY_LEVEL, p); // live, as AOSP
            }
            @Override public void onStartTrackingTouch(android.widget.SeekBar sb) { }
            @Override public void onStopTrackingTouch(android.widget.SeekBar sb) { }
        });
        LinearLayout.LayoutParams bl = new LinearLayout.LayoutParams(LinearLayout.LayoutParams.MATCH_PARENT,
                LinearLayout.LayoutParams.WRAP_CONTENT);
        bl.leftMargin = Ui.px(this, 16); bl.rightMargin = Ui.px(this, 16); bl.bottomMargin = Ui.px(this, 12);
        k.addView(bar, bl);
        Ui.divider(k);
        Switch keep = Ui.toggle(k, "↺", getString(R.string.fx_dim_keep), getString(R.string.fx_dim_keep_sum),
                Settings.Secure.getInt(cr, ExtraDimTile.KEY_KEEP, 0) == 1, (b, v) -> {
                    if (!ExtraDimTile.put(this, ExtraDimTile.KEY_KEEP, v ? 1 : 0)) b.setChecked(!v);
                });
        fxRefresh.add(() -> {
            on.setChecked(Settings.Secure.getInt(cr, ExtraDimTile.KEY_ON, 0) == 1);
            keep.setChecked(Settings.Secure.getInt(cr, ExtraDimTile.KEY_KEEP, 0) == 1);
            bar.setProgress(Settings.Secure.getInt(cr, ExtraDimTile.KEY_LEVEL, ExtraDimTile.DEFAULT_LEVEL));
        });
    }

    private void effects() {
        LinearLayout col = start(R.string.m_effects);

        // shown after a change that SystemUI / the launcher read at their start
        LinearLayout ak = Ui.card(col);
        applyCard = ak;
        Ui.row(ak, "↻", getString(R.string.fx_apply), getString(R.string.fx_apply_sum), null, v -> applyFx());
        rebootDiv = new View(this);
        ak.addView(rebootDiv, new LinearLayout.LayoutParams(1, 1));
        rebootRow = Ui.row(ak, "⏻", getString(R.string.fx_reboot), getString(R.string.fx_reboot_sum), null, v -> reboot());
        rebootRow.setVisibility(View.GONE);
        ak.setVisibility(View.GONE);

        Ui.header(col, getString(R.string.fx_h_anim));
        Ui.note(col, getString(R.string.fx_anim_note));
        LinearLayout k = Ui.card(col);
        View tier = Ui.link(k, "≋", getString(R.string.fx_tier), "", v -> chooseTier());
        Ui.divider(k);
        View speed = Ui.link(k, "»", getString(R.string.fx_speed), "", v -> chooseSpeed());
        // BUGS 297: no Screen resolution row here; only Settings > Display > Screen resolution runs OPPO's whole switch

        Ui.header(col, getString(R.string.fx_h_blur));
        k = Ui.card(col);
        fxToggle(k, "◍", R.string.fx_visual_blur, R.string.fx_visual_blur_sum, true, "system_material_blur_enable", 1, 1, true);
        Ui.divider(k);
        fxToggle(k, "◌", R.string.fx_glow, R.string.fx_glow_sum, true, "system_material_stroke_enable", 1, 1, true);
        Ui.divider(k);
        fxToggle(k, "✦", R.string.fx_blur, R.string.fx_blur_sum, false, "pipa_live_blur", 1, 1, true);
        Ui.divider(k);
        fxToggle(k, "▤", R.string.fx_window_blur, R.string.fx_window_blur_sum, false, "disable_window_blurs", 0, 1, false);
        Ui.divider(k);
        fxToggle(k, "≈", R.string.fx_anim_blur, R.string.fx_anim_blur_sum, true, "animationBlurrySwitch", 1, 0, true);

        extraDim(col);

        // 4.0 (BUGS 231) & 4.8 (BUGS 237): USB-C monitor mode and volume bar side live with Display & Effects.
        Ui.header(col, getString(R.string.ext_h));
        k = Ui.card(col);
        extRow = Ui.link(k, "▭", getString(R.string.ext_display), "", v -> chooseExtDisplay());
        Ui.divider(k);
        volRow = Ui.link(k, "▮", getString(R.string.vol_side), "", v -> chooseVolSide());
        Ui.divider(k);
        recRow = Ui.link(k, "●", getString(R.string.rec_rate), "", v -> chooseRecRate());

        k = Ui.card(col);
        Ui.row(k, "⟲", getString(R.string.fx_reset), getString(R.string.fx_reset_sum), null, v -> resetFx());
        Ui.enter(col);

        fxRefresh.add(() -> {
            int t = Settings.Global.getInt(getContentResolver(), "pipa_anim_level", 2);
            Ui.setSummary(tier, label(t, TIERS, TIER_LABELS));
            float sc = Settings.Global.getFloat(getContentResolver(), Settings.Global.ANIMATOR_DURATION_SCALE, 1f);
            int best = 3;
            for (int i = 0; i < SCALES.length; i++) if (Math.abs(SCALES[i] - sc) < Math.abs(SCALES[best] - sc)) best = i;
            Ui.setSummary(speed, getString(SCALE_LABELS[best]));
            extSummary();
            volSummary();
            recSummary();
        });
        watch(() -> { for (Runnable r : fxRefresh) r.run(); }, "pipa_anim_level", Settings.Global.ANIMATOR_DURATION_SCALE,
                "pipa_live_blur", "disable_window_blurs", "pipa_vol_left", "pipa_rec_120");
    }

    private String label(int v, int[] vals, int[] labels) {
        for (int i = 0; i < vals.length; i++) if (vals[i] == v) return getString(labels[i]);
        return String.valueOf(v);
    }

    private void chooseTier() {
        int cur = Settings.Global.getInt(getContentResolver(), "pipa_anim_level", 2), sel = 1;
        String[] items = new String[TIERS.length];
        for (int i = 0; i < TIERS.length; i++) { items[i] = getString(TIER_LABELS[i]); if (TIERS[i] == cur) sel = i; }
        new AlertDialog.Builder(this).setTitle(R.string.fx_tier)
                .setSingleChoiceItems(items, sel, (d, w) -> {
                    // the port service applies it and restarts the launcher (a few seconds)
                    if (TIERS[w] != cur && Status.putGlobal(this, "pipa_anim_level", TIERS[w])) {
                        Toast.makeText(this, R.string.fx_tier_applied, Toast.LENGTH_LONG).show();
                        needRestart();
                        rebootRow.setVisibility(View.VISIBLE);   // system_server, apps and SystemUI read it at start
                    }
                    d.dismiss();
                })
                .setNegativeButton(android.R.string.cancel, null).show();
    }

    private void chooseSpeed() {
        String[] items = new String[SCALES.length];
        for (int i = 0; i < SCALES.length; i++) items[i] = getString(SCALE_LABELS[i]);
        float sc = Settings.Global.getFloat(getContentResolver(), Settings.Global.ANIMATOR_DURATION_SCALE, 1f);
        int sel = 3;
        for (int i = 0; i < SCALES.length; i++) if (Math.abs(SCALES[i] - sc) < Math.abs(SCALES[sel] - sc)) sel = i;
        new AlertDialog.Builder(this).setTitle(R.string.fx_speed)
                .setSingleChoiceItems(items, sel, (d, w) -> { setScales(SCALES[w]); d.dismiss(); })
                .setNegativeButton(android.R.string.cancel, null).show();
    }

    private void setScales(float v) {
        try {
            for (String k : SCALE_KEYS) Settings.Global.putFloat(getContentResolver(), k, v);
        } catch (SecurityException e) {
            Toast.makeText(this, R.string.pen_no_perm, Toast.LENGTH_LONG).show();
        }
    }

    /** "uri#name" of the last bundle copied into Downloads (LogsKeeper), or null */
    private String[] savedBundle(String key) {
        String v = Settings.Global.getString(getContentResolver(), key);
        if (v == null || v.indexOf('#') < 0) return null;
        return new String[] { v.substring(0, v.indexOf('#')), v.substring(v.indexOf('#') + 1) };
    }

    private String[] savedLog() { return savedBundle(LogsKeeper.KEY_URI); }

    private String savedLogName() {
        String[] s = savedLog();
        return s == null ? null : s[1];
    }

    /** 4.8 (BUGS 317): Battery report row (pipa_batrep: 1=start, 2=running, 3=finish) */
    private String batSummary() {
        int st = Settings.Global.getInt(getContentResolver(), "pipa_batrep", 0);
        if (st == 1 || st == 2 || st == 3) return getString(R.string.bat_running);
        String active = Settings.Global.getString(getContentResolver(), "pipa_batrep_start");
        if (active != null && active.indexOf('|') > 0) {
            try {
                long sSec = Long.parseLong(active.substring(0, active.indexOf('|')));
                int sPct = Integer.parseInt(active.substring(active.indexOf('|') + 1));
                int nowPct = batteryPct();
                long min = Math.max(0, (System.currentTimeMillis() / 1000L - sSec) / 60L);
                String t = android.text.format.DateFormat.getTimeFormat(this).format(new java.util.Date(sSec * 1000L));
                return getString(R.string.bat_active, t, sPct, nowPct, fmtDur(min));
            } catch (NumberFormatException ignored) { }
        }
        String last = Settings.Global.getString(getContentResolver(), "pipa_batrep_last");
        if (last != null) {
            String[] p = last.split("\\|");
            if (p.length >= 5) {
                try {
                    int sPct = Integer.parseInt(p[0]), ePct = Integer.parseInt(p[1]);
                    long min = Long.parseLong(p[2]);
                    int rateT = Integer.parseInt(p[3]);
                    String rate = rateT > 0 ? (rateT / 10) + "." + (rateT % 10) + "%/h" : "–";
                    return getString(R.string.bat_sum) + "\n" + getString(R.string.bat_last, sPct, ePct, fmtDur(min), rate);
                } catch (NumberFormatException ignored) { }
            }
        }
        return getString(R.string.bat_sum);
    }

    private int batteryPct() {
        android.os.BatteryManager bm = getSystemService(android.os.BatteryManager.class);
        return bm == null ? 0 : bm.getIntProperty(android.os.BatteryManager.BATTERY_PROPERTY_CAPACITY);
    }

    private static String fmtDur(long min) {
        return min >= 60 ? (min / 60) + "h " + (min % 60) + "m" : min + "m";
    }

    private void batRow() {
        int st = Settings.Global.getInt(getContentResolver(), "pipa_batrep", 0);
        if (st == 1 || st == 2 || st == 3) {
            jobBusy("pipa_batrep", R.string.bat_running);
            return;
        }
        String active = Settings.Global.getString(getContentResolver(), "pipa_batrep_start");
        boolean running = active != null && active.indexOf('|') > 0;
        String[] saved = savedBundle(LogsKeeper.KEY_BAT_URI);
        AlertDialog.Builder b = new AlertDialog.Builder(this).setTitle(R.string.bat_title);
        if (running) {
            b.setMessage(batSummary() + "\n\n" + getString(R.string.bat_finish_msg))
                    .setPositiveButton(R.string.bat_finish, (d, w) -> {
                        if (!Status.putGlobal(this, "pipa_batrep", 3))
                            Toast.makeText(this, R.string.pen_no_perm, Toast.LENGTH_LONG).show();
                    })
                    .setNeutralButton(R.string.bat_cancel, (d, w) -> {
                        try { Settings.Global.putString(getContentResolver(), "pipa_batrep_start", null); }
                        catch (SecurityException e) { Toast.makeText(this, R.string.pen_no_perm, Toast.LENGTH_LONG).show(); }
                    })
                    .setNegativeButton(android.R.string.cancel, null);
        } else {
            b.setMessage(R.string.bat_start_msg)
                    .setPositiveButton(R.string.bat_start, (d, w) -> {
                        if (!Status.putGlobal(this, "pipa_batrep", 1))
                            Toast.makeText(this, R.string.pen_no_perm, Toast.LENGTH_LONG).show();
                    })
                    .setNegativeButton(android.R.string.cancel, null);
            if (saved != null) b.setNeutralButton(R.string.logs_share_last,
                    (d, w) -> go(LogsKeeper.shareIntent(this, Uri.parse(saved[0]))));
        }
        b.show();
    }

    private void logsRow() {
        int st = Settings.Global.getInt(getContentResolver(), "pipa_logs", 0);
        if (st == 1 || st == 2) {   // 4.3 (BUGS 254): stuck request or run -> offer a reset
            jobBusy("pipa_logs", R.string.logs_running);
            return;
        }
        String[] saved = savedLog();
        AlertDialog.Builder b = new AlertDialog.Builder(this).setTitle(R.string.logs_collect)
                .setMessage(R.string.logs_confirm)
                .setPositiveButton(R.string.logs_do, (d, w) -> {
                    if (!Status.putGlobal(this, "pipa_logs", 1))
                        Toast.makeText(this, R.string.pen_no_perm, Toast.LENGTH_LONG).show();
                })
                .setNegativeButton(android.R.string.cancel, null);
        if (saved != null) b.setNeutralButton(R.string.logs_share_last,
                (d, w) -> go(LogsKeeper.shareIntent(this, Uri.parse(saved[0]))));
        b.show();
    }

    private void optimiseApps() {
        int st = Settings.Global.getInt(getContentResolver(), "pipa_dexopt", 0);
        if (st == 1 || st == 2) {   // 4.3 (BUGS 254): stuck request or run -> offer a reset
            jobBusy("pipa_dexopt", R.string.sys_opt_running);
            return;
        }
        new AlertDialog.Builder(this).setTitle(R.string.sys_opt).setMessage(R.string.sys_opt_confirm)
                .setPositiveButton(R.string.sys_opt_do, (d, w) -> {
                    if (!Status.putGlobal(this, "pipa_dexopt", 1))
                        Toast.makeText(this, R.string.pen_no_perm, Toast.LENGTH_LONG).show();
                })
                .setNegativeButton(android.R.string.cancel, null).show();
    }

    /**
     * 4.3 (BUGS 254): a pipa_port job (global key 1 = request, 2 = running) that does not end. The service limits each
     * job (logs 5 min, SAU 2 min, dexopt 1 h) and clears a stuck one, but a service that does not run cannot: Reset
     * sets the key to 0, so the row is free and a new request can go.
     */
    private void jobBusy(String key, int running) {
        new AlertDialog.Builder(this).setMessage(getString(running) + "\n\n" + getString(R.string.job_stuck))
                .setPositiveButton(R.string.job_wait, null)
                .setNeutralButton(R.string.job_reset, (d, w) -> {
                    if (!Status.putGlobal(this, key, 0))
                        Toast.makeText(this, R.string.pen_no_perm, Toast.LENGTH_LONG).show();
                })
                .show();
    }

    private void reboot() {
        try {
            getSystemService(android.os.PowerManager.class).reboot(null);
        } catch (SecurityException e) {
            Toast.makeText(this, R.string.pen_no_perm, Toast.LENGTH_LONG).show();
        }
    }

    private void applyFx() {
        if (Status.putGlobal(this, "pipa_fx_restart", 1)) {
            Toast.makeText(this, R.string.fx_applying, Toast.LENGTH_LONG).show();
            applyCard.setVisibility(View.GONE);
        }
    }

    /** the values the port ships with (service.sh first-boot defaults, 5t / beta7.1; d9: Rich + live blur) */
    private void resetFx() {
        new AlertDialog.Builder(this).setTitle(R.string.fx_reset).setMessage(R.string.fx_reset_confirm)
                .setPositiveButton(R.string.fx_reset_do, (d, w) -> {
                    Status.putGlobal(this, "pipa_anim_level", 2);
                    setScales(1f);
                    putSys("system_material_blur_enable", 1);
                    putSys("system_material_stroke_enable", 1);
                    putSys("animationBlurrySwitch", 0);
                    Status.putGlobal(this, "pipa_live_blur", 1);
                    Status.putGlobal(this, "disable_window_blurs", 1);
                    for (Runnable r : fxRefresh) r.run();
                    // 8s (user): no automatic restart; Apply (status bar + home screen) or Reboot (everywhere)
                    needRestart();
                    rebootRow.setVisibility(View.VISIBLE);
                    Toast.makeText(this, R.string.fx_reset_done, Toast.LENGTH_LONG).show();
                })
                .setNegativeButton(android.R.string.cancel, null).show();
    }

    // ------------------------------------------------------------------ Games

    private static final int[] SCENES = { 20, 13, 10, 0 };
    private static final int[] SCENE_LABELS = { R.string.game_scene_20, R.string.game_scene_13, R.string.game_scene_10,
            R.string.game_scene_off };
    private LinearLayout gameCard;

    private void games() {
        LinearLayout col = start(R.string.m_games);
        LinearLayout k = Ui.card(col);
        View prof = Ui.link(k, "◆", getString(R.string.game_profile), "", v -> chooseScene());
        Ui.note(k, getString(R.string.game_note));

        Ui.header(col, getString(R.string.gid_h));
        Ui.note(col, getString(R.string.gid_note));
        gameCard = Ui.card(col);
        fillGames();
        Ui.enter(col);
        watch(() -> {
            int sc = Settings.Global.getInt(getContentResolver(), "pipa_game_scene", 20);
            boolean fg = Status.global(this, "pipa_game_fg", 0);
            String now = sc == 0 ? "" : " · " + getString(fg ? R.string.game_active : R.string.game_idle);
            Ui.setSummary(prof, label(sc, SCENES, SCENE_LABELS) + now);
        }, "pipa_game_fg", "pipa_game_scene");
    }

    private void chooseScene() {
        int cur = Settings.Global.getInt(getContentResolver(), "pipa_game_scene", 20), sel = 0;
        String[] items = new String[SCENES.length];
        for (int i = 0; i < SCENES.length; i++) { items[i] = getString(SCENE_LABELS[i]); if (SCENES[i] == cur) sel = i; }
        new AlertDialog.Builder(this).setTitle(R.string.game_profile)
                .setSingleChoiceItems(items, sel, (d, w) -> { Status.putGlobal(this, "pipa_game_scene", SCENES[w]); d.dismiss(); })
                .setNegativeButton(android.R.string.cancel, null).show();
    }

    /** Global pipa_app_identity as an ordered map pkg -> key */
    private java.util.LinkedHashMap<String, String> choices() {
        java.util.LinkedHashMap<String, String> m = new java.util.LinkedHashMap<>();
        String v = Settings.Global.getString(getContentResolver(), GameIdentity.KEY);
        if (v != null) for (String e : v.split(";")) {
            int i = e.indexOf('=');
            if (i > 0) m.put(e.substring(0, i), e.substring(i + 1));
        }
        return m;
    }

    private void saveChoices(java.util.Map<String, String> m) {
        StringBuilder sb = new StringBuilder();
        for (java.util.Map.Entry<String, String> e : m.entrySet()) {
            if (sb.length() > 0) sb.append(';');
            sb.append(e.getKey()).append('=').append(e.getValue());
        }
        try {
            Settings.Global.putString(getContentResolver(), GameIdentity.KEY, sb.length() == 0 ? null : sb.toString());
        } catch (SecurityException e) {
            Toast.makeText(this, R.string.pen_no_perm, Toast.LENGTH_LONG).show();
        }
    }

    /** every launchable user app; apps with another identity (choice or port default) first */
    private void fillGames() {
        gameCard.removeAllViews();
        android.content.pm.PackageManager pm = getPackageManager();
        java.util.Map<String, String> ch = choices();
        java.util.TreeMap<String, android.content.pm.ApplicationInfo> spoofed =
                new java.util.TreeMap<>(String.CASE_INSENSITIVE_ORDER);
        java.util.TreeMap<String, android.content.pm.ApplicationInfo> real =
                new java.util.TreeMap<>(String.CASE_INSENSITIVE_ORDER);
        Intent main = new Intent(Intent.ACTION_MAIN).addCategory(Intent.CATEGORY_LAUNCHER);
        for (android.content.pm.ResolveInfo ri : pm.queryIntentActivities(main, 0)) {
            android.content.pm.ApplicationInfo ai = ri.activityInfo.applicationInfo;
            if ((ai.flags & android.content.pm.ApplicationInfo.FLAG_SYSTEM) != 0) continue;
            String pkg = ai.packageName, c = ch.get(pkg);
            boolean other = c != null ? !"real".equals(c) : GameIdentity.defaultFor(pkg) != null;
            (other ? spoofed : real).put(ai.loadLabel(pm) + "\u0000" + pkg, ai);
        }
        boolean first = true;
        for (java.util.Map<String, android.content.pm.ApplicationInfo> part : java.util.List.of(spoofed, real)) {
            for (android.content.pm.ApplicationInfo ai : part.values()) {
                if (!first) Ui.divider(gameCard);
                first = false;
                String pkg = ai.packageName;
                View r = Ui.link(gameCard, null, ai.loadLabel(pm), appSummary(ai, ch.get(pkg)), v -> appOptions(ai));
                android.widget.ImageView icon = new android.widget.ImageView(this);
                icon.setImageDrawable(ai.loadIcon(pm));
                LinearLayout.LayoutParams lp = new LinearLayout.LayoutParams(Ui.px(this, 38), Ui.px(this, 38));
                lp.rightMargin = Ui.px(this, 14);
                ((LinearLayout) r).addView(icon, 0, lp);
            }
        }
    }

    private java.util.LinkedHashSet<String> manualGames() {
        java.util.LinkedHashSet<String> m = new java.util.LinkedHashSet<>();
        String v = Settings.Global.getString(getContentResolver(), GameKeeper.MANUAL);
        if (v != null) for (String p : v.split(",")) if (!p.isEmpty()) m.add(p);
        return m;
    }

    private static boolean autoGame(android.content.pm.ApplicationInfo ai) {
        return ai.category == android.content.pm.ApplicationInfo.CATEGORY_GAME
                || (ai.flags & android.content.pm.ApplicationInfo.FLAG_IS_GAME) != 0;
    }

    private String appSummary(android.content.pm.ApplicationInfo ai, String choice) {
        String s = identitySummary(ai.packageName, choice);
        if (autoGame(ai)) return s + " · " + getString(R.string.gid_game_auto);
        if (manualGames().contains(ai.packageName)) return s + " · " + getString(R.string.gid_game_manual);
        return s;
    }

    /** per app: device identity, and "treat as a game" (performance profile) */
    private void appOptions(android.content.pm.ApplicationInfo ai) {
        String pkg = ai.packageName;
        boolean auto = autoGame(ai);
        java.util.LinkedHashSet<String> mg = manualGames();
        boolean manual = mg.contains(pkg);
        String[] items = {
            getString(R.string.gid_opt_identity, identitySummary(pkg, choices().get(pkg))),
            auto ? getString(R.string.gid_opt_game_auto)
                 : getString(manual ? R.string.gid_opt_game_remove : R.string.gid_opt_game_add)
        };
        new AlertDialog.Builder(this).setTitle(ai.loadLabel(getPackageManager()))
                .setItems(items, (d, w) -> {
                    if (w == 0) { chooseIdentity(pkg); return; }
                    if (auto) return;
                    if (manual) mg.remove(pkg); else mg.add(pkg);
                    try {
                        Settings.Global.putString(getContentResolver(), GameKeeper.MANUAL,
                                mg.isEmpty() ? null : String.join(",", mg));
                    } catch (SecurityException e) {
                        Toast.makeText(this, R.string.pen_no_perm, Toast.LENGTH_LONG).show();
                    }
                    fillGames();
                })
                .setNegativeButton(android.R.string.cancel, null).show();
    }

    private String identitySummary(String pkg, String choice) {
        String def = GameIdentity.defaultFor(pkg);
        if (choice == null) return def == null ? getString(R.string.gid_real_default)
                : getString(R.string.gid_port_default, GameIdentity.label(def));
        if ("real".equals(choice)) return getString(R.string.gid_real);
        if ("custom".equals(choice)) {
            String[] v = customValues(pkg);
            String m = v == null ? "" : !v[4].isEmpty() ? v[4] : !v[1].isEmpty() ? v[1] : v[0];
            return getString(R.string.gid_custom_sum, m.isEmpty() ? "–" : m);
        }
        return GameIdentity.label(choice);
    }

    private void chooseIdentity(String pkg) {
        String def = GameIdentity.defaultFor(pkg);
        java.util.List<String> keys = new java.util.ArrayList<>();
        java.util.List<String> labels = new java.util.ArrayList<>();
        keys.add(null);
        labels.add(def == null ? getString(R.string.gid_real_default) : getString(R.string.gid_port_default, GameIdentity.label(def)));
        if (def != null) { keys.add("real"); labels.add(getString(R.string.gid_real)); }
        for (String[] p : GameIdentity.PROFILES) { keys.add(p[0]); labels.add(p[1]); }
        keys.add("custom");   // 4.1 (BUGS 240): own values for this app
        labels.add(getString(R.string.gid_custom));
        java.util.LinkedHashMap<String, String> ch = choices();
        int sel = Math.max(0, keys.indexOf(ch.get(pkg)));
        new AlertDialog.Builder(this)
                .setTitle(R.string.gid_choose)
                .setSingleChoiceItems(labels.toArray(new String[0]), sel, (d, which) -> {
                    String key = keys.get(which);
                    if ("custom".equals(key)) {
                        d.dismiss();
                        customIdentity(pkg, ch.get(pkg));
                        return;
                    }
                    if (key == null) ch.remove(pkg); else ch.put(pkg, key);
                    saveChoices(ch);
                    // the app reads its identity at start: end its background process so the next start uses it
                    getSystemService(android.app.ActivityManager.class).killBackgroundProcesses(pkg);
                    Toast.makeText(this, R.string.gid_applied, Toast.LENGTH_SHORT).show();
                    d.dismiss();
                    fillGames();
                })
                .setNegativeButton(android.R.string.cancel, null)
                .show();
    }

    /** 4.1 (BUGS 240): the stored custom values of pkg (5 fields), or null */
    private String[] customValues(String pkg) {
        String v = Settings.Global.getString(getContentResolver(), GameIdentity.customKey(pkg));
        if (v == null) return null;
        String[] p = v.split("\\|", -1);
        return p.length == 5 ? p : null;
    }

    /**
     * 4.1 (BUGS 240): own BRAND, MANUFACTURER, DEVICE, PRODUCT, MODEL for one app (empty = real value). The framework
     * (PipaAppIdentity.custom) accepts printable ASCII up to 64 characters per field; "|" separates the fields.
     */
    private void customIdentity(String pkg, String current) {
        String[] v = customValues(pkg);
        if (v == null && current != null) v = GameIdentity.values(current);
        int[] hints = { R.string.gid_f_brand, R.string.gid_f_manufacturer, R.string.gid_f_device, R.string.gid_f_product,
                R.string.gid_f_model };
        // a label above each field: a hint disappears once the field has text (user 2026-12-02)
        int[] names = { R.string.gid_l_brand, R.string.gid_l_manufacturer, R.string.gid_l_device, R.string.gid_l_product,
                R.string.gid_l_model };
        LinearLayout box = new LinearLayout(this);
        box.setOrientation(LinearLayout.VERTICAL);
        int pad = Ui.px(this, 20);
        box.setPadding(pad, Ui.px(this, 8), pad, 0);
        android.widget.TextView note = new android.widget.TextView(this);
        note.setText(R.string.gid_custom_note);
        box.addView(note);
        android.widget.EditText[] f = new android.widget.EditText[5];
        for (int i = 0; i < 5; i++) {
            android.widget.TextView l = new android.widget.TextView(this);
            l.setText(names[i]);
            l.setTextSize(android.util.TypedValue.COMPLEX_UNIT_SP, 13);
            l.setPadding(0, Ui.px(this, 12), 0, 0);
            box.addView(l);
            f[i] = new android.widget.EditText(this);
            f[i].setSingleLine(true);
            f[i].setHint(hints[i]);
            f[i].setFilters(new android.text.InputFilter[] { new android.text.InputFilter.LengthFilter(64) });
            if (v != null) f[i].setText(v[i]);
            box.addView(f[i]);
        }
        android.widget.ScrollView sv = new android.widget.ScrollView(this);
        sv.addView(box);
        AlertDialog dlg = new AlertDialog.Builder(this).setTitle(R.string.gid_custom_title).setView(sv)
                .setPositiveButton(R.string.gid_custom_save, null)
                .setNeutralButton(R.string.gid_custom_fill, null)
                .setNegativeButton(android.R.string.cancel, null).show();
        dlg.getButton(AlertDialog.BUTTON_NEUTRAL).setOnClickListener(b -> {
            String[] labels = new String[GameIdentity.PROFILES.length];
            for (int i = 0; i < labels.length; i++) labels[i] = GameIdentity.PROFILES[i][1];
            new AlertDialog.Builder(this).setTitle(R.string.gid_custom_fill).setItems(labels, (d, w) -> {
                String[] pv = GameIdentity.values(GameIdentity.PROFILES[w][0]);
                if (pv != null) for (int i = 0; i < 5; i++) f[i].setText(pv[i]);
            }).show();
        });
        dlg.getButton(AlertDialog.BUTTON_POSITIVE).setOnClickListener(b -> {
            StringBuilder sb = new StringBuilder();
            boolean any = false;
            for (int i = 0; i < 5; i++) {
                String t = f[i].getText().toString().replace("|", "").trim();
                if (!t.matches("[\\x20-\\x7e]*")) {
                    f[i].setError(getString(R.string.gid_custom_ascii));
                    return;
                }
                any |= !t.isEmpty();
                if (i > 0) sb.append('|');
                sb.append(t);
            }
            if (!any) {
                f[4].setError(getString(R.string.gid_custom_empty));
                return;
            }
            try {
                Settings.Global.putString(getContentResolver(), GameIdentity.customKey(pkg), sb.toString());
            } catch (SecurityException e) {
                Toast.makeText(this, R.string.pen_no_perm, Toast.LENGTH_LONG).show();
                return;
            }
            java.util.LinkedHashMap<String, String> ch = choices();
            ch.put(pkg, "custom");
            saveChoices(ch);
            getSystemService(android.app.ActivityManager.class).killBackgroundProcesses(pkg);
            Toast.makeText(this, R.string.gid_applied, Toast.LENGTH_SHORT).show();
            dlg.dismiss();
            fillGames();
        });
    }

    // ------------------------------------------------------------------ Updates

    private void updates() {
        LinearLayout col = start(R.string.m_updates);

        // 3.3: ROM update check (UpdateJob: latest.json of the public repo; daily job + Check now)
        Ui.header(col, getString(R.string.upd_h));
        LinearLayout k = Ui.card(col);
        View upd = Ui.row(k, "↻", getString(R.string.upd_check), "", null, v -> sysTap());
        updRow = upd;
        Ui.divider(k);
        // 4.5 (BUGS 289): a port OTA zip on the tablet (Downloads etc.), same install as an online update
        Ui.row(k, "⇪", getString(R.string.lota_row), getString(R.string.lota_row_sum), null, v -> {
            int st = Settings.Global.getInt(getContentResolver(), UpdateJob.KEY_OTA, 0);
            if (st == 1 || st == 2) Toast.makeText(this, R.string.lota_busy, Toast.LENGTH_SHORT).show();
            else LocalOta.pick(this);
        });
        Ui.divider(k);
        sotaRow = Ui.row(k, "⇩", getString(R.string.sota_check), "", null, v -> sotaTap());
        sotaShow();
        Ui.divider(k);
        globalToggle(k, "⏲", R.string.upd_auto, R.string.upd_auto_sum, UpdateJob.KEY_ON, 1);

        Ui.header(col, getString(R.string.sys_h_apps));
        k = Ui.card(col);
        // 8n: global pipa_dexopt 1 = request, 2 = running (pipa_port service: pm bg-dexopt-job), 0 = idle
        View opt = Ui.row(k, "⚡", getString(R.string.sys_opt), "", null, v -> optimiseApps());
        Runnable optSum = () -> {
            int st = Settings.Global.getInt(getContentResolver(), "pipa_dexopt", 0);
            if (st == 1 || st == 2) {
                Ui.setSummary(opt, getString(R.string.sys_opt_running));
                return;
            }
            long last = Settings.Global.getLong(getContentResolver(), "pipa_dexopt_last", 0);
            String sum = getString(R.string.sys_opt_sum);
            if (last > 0) sum += "\n" + getString(R.string.sys_opt_last,
                    android.text.format.DateFormat.getMediumDateFormat(this).format(new java.util.Date(last * 1000))
                    + " " + android.text.format.DateFormat.getTimeFormat(this).format(new java.util.Date(last * 1000)));
            Ui.setSummary(opt, sum);
        };
        watch(() -> { optSum.run(); Ui.setSummary(upd, sysSummary()); sotaShow(); },
                "pipa_dexopt", "pipa_dexopt_last", UpdateJob.KEY_LAST,
                UpdateJob.KEY_OTA, UpdateJob.KEY_OTA_PROGRESS, KEY_MODS_OFF, KEY_MODS_ON,
                "pipa_sau", "pipa_sau_found", "pipa_sau_last", Sota.KEY_VERSION_DONE);
        Ui.enter(col);
    }

    // ------------------------------------------------------------------ System & Support

    private void system() {
        LinearLayout col = start(R.string.m_system);

        // 8q & BUGS 317: bug report logs and battery report
        Ui.header(col, getString(R.string.sys_h_report));
        LinearLayout k = Ui.card(col);
        globalToggle(k, "☰", R.string.sys_logs, R.string.sys_logs_sum, "pipa_verbose_logs", 0);
        Ui.divider(k);
        View logs = Ui.row(k, "⇩", getString(R.string.logs_collect), "", null, v -> logsRow());
        Ui.divider(k);
        View bat = Ui.row(k, "⚡", getString(R.string.bat_title), "", null, v -> batRow());
        Ui.divider(k);
        Ui.link(k, "✉", getString(R.string.sys_bug), getString(R.string.sys_bug_sum),
                v -> go(new Intent(Intent.ACTION_VIEW, Uri.parse(REPO_ISSUES))));
        Ui.divider(k);
        Ui.link(k, "✆", getString(R.string.sys_support), getString(R.string.sys_support_sum),
                v -> go(new Intent(Intent.ACTION_VIEW, Uri.parse(SUPPORT_GROUP))));
        Runnable logsSum = () -> {
            int st = Settings.Global.getInt(getContentResolver(), "pipa_logs", 0);
            if (st == 1 || st == 2) {
                Ui.setSummary(logs, getString(R.string.logs_running));
                return;
            }
            String saved = savedLogName();
            Ui.setSummary(logs, saved == null ? getString(R.string.logs_collect_sum)
                    : getString(R.string.logs_collect_sum) + "\n" + getString(R.string.logs_last, saved));
        };
        watch(() -> { logsSum.run(); Ui.setSummary(bat, batSummary()); },
                "pipa_logs", LogsKeeper.KEY_URI,
                "pipa_batrep", "pipa_batrep_start", "pipa_batrep_last", LogsKeeper.KEY_BAT_URI);

        Ui.header(col, getString(R.string.sys_h_about));
        k = Ui.card(col);
        Ui.link(k, null, getString(R.string.lang_title), langLabel(), v -> chooseLanguage());
        Ui.divider(k);
        Ui.row(k, null, getString(R.string.sys_build), installedName(), null, null);
        Ui.divider(k);
        Ui.row(k, null, getString(R.string.sys_rom), Status.rom(), null, null);
        Ui.divider(k);
        String ver;
        try {
            ver = getPackageManager().getPackageInfo(getPackageName(), 0).versionName;
        } catch (Exception e) {
            ver = "?";
        }
        Ui.row(k, null, getString(R.string.app_name), ver, null, null);
        Ui.divider(k);
        Ui.link(k, null, getString(R.string.sys_changelog), getString(R.string.sys_changelog_sum),
                v -> go(new Intent(Intent.ACTION_VIEW, Uri.parse(REPO_CHANGELOG))));
        Ui.enter(col);
    }

    /** 4.0 (BUGS 231): AOSP Settings.Secure key; 0 = extend (port default since 5b), 1 = mirror */
    /** 4.8/4.9 (BUGS 302): per-app language via Android 13+ LocaleManager (default follows system: zh-CN -> Chinese, ru -> Russian, else English). */
    private int currentLangIndex() {
        android.app.LocaleManager lm = getSystemService(android.app.LocaleManager.class);
        if (lm == null) return 0;
        android.os.LocaleList ll = lm.getApplicationLocales();
        if (ll.isEmpty()) return 0;
        String tag = ll.get(0).toLanguageTag().toLowerCase(java.util.Locale.ROOT);
        if (tag.startsWith("zh")) return 2;
        if (tag.startsWith("ru")) return 3;
        return 1;
    }

    private String langLabel() {
        int i = currentLangIndex();
        return getString(i == 3 ? R.string.lang_ru : i == 2 ? R.string.lang_zh
                : i == 1 ? R.string.lang_en : R.string.lang_system);
    }

    private void chooseLanguage() {
        int cur = currentLangIndex();
        String[] items = { getString(R.string.lang_system), getString(R.string.lang_en),
                getString(R.string.lang_zh), getString(R.string.lang_ru) };
        new AlertDialog.Builder(this).setTitle(R.string.lang_title)
                .setSingleChoiceItems(items, cur, (d, w) -> {
                    d.dismiss();
                    if (w == cur) return;
                    android.app.LocaleManager lm = getSystemService(android.app.LocaleManager.class);
                    if (lm == null) return;
                    android.os.LocaleList list = w == 3 ? android.os.LocaleList.forLanguageTags("ru")
                            : w == 2 ? android.os.LocaleList.forLanguageTags("zh-CN")
                            : w == 1 ? android.os.LocaleList.forLanguageTags("en")
                            : android.os.LocaleList.getEmptyLocaleList();
                    lm.setApplicationLocales(list);
                })
                .setNegativeButton(android.R.string.cancel, null).show();
    }

    private static final String MIRROR_KEY = "mirror_built_in_display";
    private View extRow, volRow, recRow;

    private boolean rec120() {
        return Settings.Global.getInt(getContentResolver(), "pipa_rec_120", 0) == 1;
    }

    private void recSummary() {
        if (recRow != null) Ui.setSummary(recRow, getString(rec120() ? R.string.rec_rate_120 : R.string.rec_rate_60));
    }

    private void chooseRecRate() {
        boolean cur = rec120();
        String[] items = { getString(R.string.rec_rate_60), getString(R.string.rec_rate_120) };
        new AlertDialog.Builder(this).setTitle(R.string.rec_rate)
                .setSingleChoiceItems(items, cur ? 1 : 0, (d, w) -> {
                    d.dismiss();
                    if ((w == 1) == cur) return;
                    if (!Status.putGlobal(this, "pipa_rec_120", w))
                        Toast.makeText(this, R.string.pen_no_perm, Toast.LENGTH_LONG).show();
                    else
                        recSummary();
                })
                .setNegativeButton(android.R.string.cancel, null).show();
    }

    private boolean volLeft() {
        return Settings.Global.getInt(getContentResolver(), "pipa_vol_left", 0) == 1;
    }

    private void volSummary() {
        if (volRow != null) Ui.setSummary(volRow, getString(volLeft() ? R.string.vol_left : R.string.vol_right));
    }

    private void chooseVolSide() {
        boolean cur = volLeft();
        String[] items = { getString(R.string.vol_right), getString(R.string.vol_left) };
        new AlertDialog.Builder(this).setTitle(R.string.vol_side)
                .setSingleChoiceItems(items, cur ? 1 : 0, (d, w) -> {
                    d.dismiss();
                    if ((w == 1) == cur) return;
                    if (!Status.putGlobal(this, "pipa_vol_left", w))
                        Toast.makeText(this, R.string.pen_no_perm, Toast.LENGTH_LONG).show();
                    else
                        Toast.makeText(this, R.string.vol_applying, Toast.LENGTH_SHORT).show();
                    volSummary();
                })
                .setNegativeButton(android.R.string.cancel, null).show();
    }

    private boolean mirror() {
        return Settings.Secure.getInt(getContentResolver(), MIRROR_KEY, 0) == 1;
    }

    private void extSummary() {
        if (extRow != null) Ui.setSummary(extRow, getString(mirror() ? R.string.ext_mirror : R.string.ext_extend));
    }

    private void chooseExtDisplay() {
        boolean cur = mirror();
        String[] items = { getString(R.string.ext_extend), getString(R.string.ext_mirror) };
        new AlertDialog.Builder(this).setTitle(R.string.ext_display)
                .setSingleChoiceItems(items, cur ? 1 : 0, (d, w) -> {
                    d.dismiss();
                    if ((w == 1) == cur) return;
                    try {
                        Settings.Secure.putInt(getContentResolver(), MIRROR_KEY, w);
                        Toast.makeText(this, R.string.ext_replug, Toast.LENGTH_LONG).show();
                    } catch (SecurityException e) {
                        Toast.makeText(this, R.string.pen_no_perm, Toast.LENGTH_LONG).show();
                    }
                    extSummary();
                })
                .setNegativeButton(android.R.string.cancel, null).show();
    }

    /** 4.8 (BUGS 318): "v12.3 (pt232)" from ro.pipa.port.release or latest.json, else "test build pt231" */
    private String installedName() {
        String s = Status.displayBuild(this);
        return s.isEmpty() ? "–" : s;
    }

    /** 4.2: one "System update" row: install state while there is one (progress, restart, ready, failed), else the check */
    private String sysSummary() {
        String s = installSummary();
        return s.equals(getString(R.string.ota_none)) ? updateSummary() : s;
    }

    /** 4.2: an install running, waiting for a restart or ready -> the install flow; else a check (3.3/4.1 flow) */
    private void sysTap() {
        int st = Settings.Global.getInt(getContentResolver(), UpdateJob.KEY_OTA, 0);
        UpdateJob.Info i = UpdateJob.stored(this);
        if (st == 1 || st == 2 || st == 3 || Settings.Global.getInt(getContentResolver(), KEY_MODS_ON, 0) > 0
                || (i != null && UpdateJob.newer(i) && i.hasOta())) installRow();
        else checkNow();
    }

    /** 3.3: installed build, latest release of the last good check, time of that check */
    private String updateSummary() {
        UpdateJob.Info i = UpdateJob.stored(this);
        String s = getString(R.string.upd_installed, installedName());
        if (i != null) s += " · " + getString(UpdateJob.newer(i) ? R.string.upd_latest_new : R.string.upd_latest,
                i.version, i.date);
        long last = Settings.Global.getLong(getContentResolver(), UpdateJob.KEY_LAST, 0);
        if (last > 0) {
            java.util.Date d = new java.util.Date(last * 1000);
            s += "\n" + getString(R.string.upd_last, android.text.format.DateFormat.getMediumDateFormat(this).format(d)
                    + " " + android.text.format.DateFormat.getTimeFormat(this).format(d));
        }
        return s;
    }

    /** 3.3: Check now (network on a thread); a newer release opens a dialog with the downloads and the notes. */
    private void checkNow() {
        Toast.makeText(this, R.string.upd_checking, Toast.LENGTH_SHORT).show();
        android.content.Context app = getApplicationContext();
        new Thread(() -> {
            UpdateJob.Info i = UpdateJob.check(app);
            runOnUiThread(() -> {
                if (isFinishing() || isDestroyed()) return;
                if (i == null) {
                    // 3.7: 404 = GitHub answered, but no update information is published (not an offline tablet)
                    Toast.makeText(this, UpdateJob.lastHttp == 404 ? R.string.upd_none_online : R.string.upd_failed,
                            Toast.LENGTH_LONG).show();
                } else if (!UpdateJob.newer(i)) {
                    Toast.makeText(this, R.string.upd_uptodate, Toast.LENGTH_SHORT).show();
                } else if (i.hasOta()) {
                    installRow();   // 4.1: straight to "Install now" (was a dialog with the browser downloads)
                } else {
                    String why = getString(!UpdateJob.encrypted() ? R.string.upd_pc_noenc : R.string.upd_pc_nopayload);
                    new AlertDialog.Builder(this)
                            .setTitle(getString(R.string.upd_pc_title, i.version))
                            .setMessage(getString(R.string.upd_pc_msg, i.date, installedName(), why))
                            .setPositiveButton(R.string.upd_downloads, (d, w) -> go(UpdateJob.view(i.downloads)))
                            .setNeutralButton(R.string.upd_notes, (d, w) -> go(UpdateJob.view(i.notes)))
                            .setNegativeButton(R.string.ota_later, null)
                            .show();
                }
            });
        }, "pipa-update-ui").start();
    }

    /** 3.4: update_engine status code -> text (UpdateStatus in update_engine) */
    private String otaPhase(int st) {
        switch (st) {
            case 3: return getString(R.string.ota_ph_download);
            case 4: return getString(R.string.ota_ph_verify);
            case 5: return getString(R.string.ota_ph_finalize);
            case 11: return getString(R.string.ota_ph_cleanup);
            default: return getString(R.string.ota_ph_prepare);
        }
    }

    // ---- 4.2 SOTA: state lives in the activity while it runs; the last result in the helper's prefs ----
    private View sotaRow;
    private static volatile boolean sotaBusy;
    private static volatile String sotaLive;          // progress text while checking/installing
    private static java.util.List<Sota.App> sotaApps; // the last check's result (this process)

    private android.content.SharedPreferences sotaPrefs() { return getSharedPreferences("sota", MODE_PRIVATE); }

    /** 4.2: one row for both: SOTA (this activity) + SAU (pipa_port service, result in pipa_sau_found) */
    private void sotaShow() {
        if (sotaRow == null) return;
        int sau = Settings.Global.getInt(getContentResolver(), "pipa_sau", 0);
        String s;
        if (sotaBusy && sotaLive != null) s = sotaLive;
        else {
            if (sotaApps != null && !sotaApps.isEmpty()) s = getString(R.string.sota_found, sotaApps.size());
            else s = sotaPrefs().getString("summary", getString(R.string.sota_sum));
            String lv = sotaLevel();   // 4.2 (user: "does the helper show the SOTA version?")
            if (!lv.isEmpty()) s = getString(R.string.sota_level, lv) + "\n" + s;
            String names = sau == 1 || sau == 2 ? "" : sauNames();
            if (sau == 1 || sau == 2) s += "\n" + getString(R.string.sau_running);
            else if (!names.isEmpty()) s += "\n" + getString(R.string.sau_found, names);
        }
        Ui.setSummary(sotaRow, s);
    }

    /** the SOTA level as Settings > About > Version shows it (b5 property), or the helper's own record before that */
    private String sotaLevel() {
        String v = Status.prop("persist.sys.oplus.sota_ver_curr");
        if (v.isEmpty()) {
            String g = Settings.Global.getString(getContentResolver(), Sota.KEY_VERSION_DONE);
            String pre = Sota.otaVersion() + "|";
            if (g != null && g.startsWith(pre)) v = g.substring(pre.length());
        }
        return v;
    }

    private String sotaWhen() {
        java.util.Date d = new java.util.Date();
        return android.text.format.DateFormat.getMediumDateFormat(this).format(d) + " "
                + android.text.format.DateFormat.getTimeFormat(this).format(d);
    }

    private void sotaTap() {
        if (!sotaBusy && sotaApps != null && !sotaApps.isEmpty()) { sotaAsk(sotaApps); return; }
        int sau = Settings.Global.getInt(getContentResolver(), "pipa_sau", 0);
        if (!sotaBusy && (sau == 1 || sau == 2)) {   // 4.3 (BUGS 254): only the service part runs -> offer a reset
            jobBusy("pipa_sau", R.string.sau_running);
            return;
        }
        if (sotaBusy) {
            Toast.makeText(this, sotaLive == null ? getString(R.string.sau_running) : sotaLive, Toast.LENGTH_SHORT).show();
            return;
        }
        android.net.ConnectivityManager cm = getSystemService(android.net.ConnectivityManager.class);
        android.net.NetworkCapabilities nc = cm == null ? null : cm.getNetworkCapabilities(cm.getActiveNetwork());
        if (nc == null || !nc.hasCapability(android.net.NetworkCapabilities.NET_CAPABILITY_VALIDATED)) {
            Toast.makeText(this, R.string.sau_offline, Toast.LENGTH_LONG).show();
            return;
        }
        // SAU at the same time (the service asks OPPO's update service now; it installs its finds in the background)
        if (!Status.putGlobal(this, "pipa_sau", 1)) Toast.makeText(this, R.string.pen_no_perm, Toast.LENGTH_LONG).show();
        sotaBusy = true;
        sotaLive = getString(R.string.sau_running);
        sotaShow();
        final android.content.Context app = getApplicationContext();
        new Thread(() -> {
            java.util.List<Sota.App> r = null;
            String err = null;
            try { r = Sota.check(app); } catch (Exception e) { err = e.getClass().getSimpleName() + ": " + e.getMessage(); }
            final java.util.List<Sota.App> res = r;
            final String e2 = err;
            runOnUiThread(() -> {
                sotaBusy = false;
                sotaLive = null;
                sotaApps = res;
                if (e2 != null) sotaPrefs().edit().putString("summary", getString(R.string.sota_error, e2)).apply();
                else if (res.isEmpty()) sotaPrefs().edit().putString("summary", getString(R.string.sota_none, sotaWhen())).apply();
                sotaShow();
                if (isFinishing() || isDestroyed()) return;
                if (e2 != null) Toast.makeText(this, getString(R.string.sota_error, e2), Toast.LENGTH_LONG).show();
                else if (!res.isEmpty()) sotaAsk(res);
                else sotaUpToDate();   // 4.2 (user: "tapping opens no popup"): show the result either way
            });
        }).start();
    }

    /** no SOTA update: the SOTA version and the OPPO apps that are at the server's version */
    private void sotaUpToDate() {
        StringBuilder list = new StringBuilder();
        for (Sota.App a : Sota.lastCurrent) list.append("• ").append(a.label).append("  ").append(a.installed).append('\n');
        String lv = sotaLevel();
        String msg = getString(R.string.sota_uptodate_msg, lv.isEmpty() ? "–" : lv, Sota.otaVersion());
        if (list.length() > 0) msg += "\n\n" + list.toString().trim();
        new AlertDialog.Builder(this).setTitle(R.string.sota_uptodate_title).setMessage(msg)
                .setPositiveButton(android.R.string.ok, null).show();
    }

    private void sotaAsk(java.util.List<Sota.App> apps) {
        StringBuilder list = new StringBuilder();
        for (Sota.App a : apps) list.append("• ").append(a.label).append("  ").append(a.installed).append(" → ").append(a.version).append('\n');
        new AlertDialog.Builder(this)
                .setTitle(getString(R.string.sota_title, apps.size()))
                .setMessage(getString(R.string.sota_msg, Sota.otaVersion(), list.toString().trim()))
                .setPositiveButton(R.string.sota_install, (d, w) -> sotaInstall(apps))
                .setNegativeButton(R.string.sota_later, null)
                .show();
    }

    private void sotaInstall(java.util.List<Sota.App> apps) {
        if (sotaBusy) return;
        sotaBusy = true;
        final android.content.Context app = getApplicationContext();
        new Thread(() -> {
            java.util.List<CharSequence> failed = Sota.install(app, apps, (done, total, what) -> {
                sotaLive = done < total ? getString(R.string.sota_installing, done + 1, total, what) : null;
                runOnUiThread(this::sotaShow);
            });
            runOnUiThread(() -> {
                sotaBusy = false;
                sotaLive = null;
                sotaApps = null;
                int ok = apps.size() - failed.size();
                StringBuilder f = new StringBuilder();
                for (CharSequence c : failed) f.append(f.length() == 0 ? "" : ", ").append(c);
                String s = failed.isEmpty() ? getString(R.string.sota_done, ok, apps.size(), sotaWhen())
                        : getString(R.string.sota_failed, ok, apps.size(), f);
                sotaPrefs().edit().putString("summary", s).apply();
                sotaShow();
                Toast.makeText(app, s, Toast.LENGTH_LONG).show();
            });
        }).start();
    }

    /** 3.9/4.2: labels of the SAU finds that still apply ("" = none); SAU installs them in the background */
    private String sauNames() {
        if (Settings.Global.getLong(getContentResolver(), "pipa_sau_last", 0) <= 0) return "";
        String found = Settings.Global.getString(getContentResolver(), "pipa_sau_found");
        if (found == null || found.trim().isEmpty()) return "";
        StringBuilder names = new StringBuilder();
        android.content.pm.PackageManager pm = getPackageManager();
        for (String item : found.trim().split(" ")) {
            // "pkg" or "pkg:offeredVersionCode" (pipa_port 9x reads SAU's has_update.xml + new_ver.xml)
            int c = item.indexOf(':');
            String p = c < 0 ? item : item.substring(0, c);
            long offered = -1;
            if (c > 0) {
                try { offered = Long.parseLong(item.substring(c + 1)); } catch (NumberFormatException ignored) { }
            }
            CharSequence n;
            try {
                android.content.pm.PackageInfo pi = pm.getPackageInfo(p, 0);
                // SAU lists apps for the model that are not installed (NameNotFound), keeps the flag for disabled
                // apps, and for a while after the App Market installed the same version: show none of these
                if (pi.applicationInfo == null || !pi.applicationInfo.enabled) continue;
                if (offered > 0 && pi.getLongVersionCode() >= offered) continue;
                n = pm.getApplicationLabel(pi.applicationInfo);
            } catch (android.content.pm.PackageManager.NameNotFoundException e) {
                continue;
            }
            if (names.length() > 0) names.append(", ");
            names.append(n);
        }
        return names.toString();
    }

    private String installSummary() {
        int st = Settings.Global.getInt(getContentResolver(), UpdateJob.KEY_OTA, 0);
        if (st == 1 || st == 2) {
            String[] p = String.valueOf(Settings.Global.getString(getContentResolver(), UpdateJob.KEY_OTA_PROGRESS))
                    .split(" ");
            int code = 0, pc = 0;
            try {
                code = Integer.parseInt(p[0]);
                pc = Integer.parseInt(p[1]);
            } catch (Exception ignored) {
            }
            return getString(R.string.ota_running, otaPhase(code), pc);
        }
        int off = Settings.Global.getInt(getContentResolver(), KEY_MODS_OFF, 0);
        int on = Settings.Global.getInt(getContentResolver(), KEY_MODS_ON, 0);
        if (st == 3) return getString(R.string.ota_done) + (off > 0 ? "\n" + getString(R.string.ota_mods_off, off) : "");
        if (on > 0) return getString(R.string.ota_mods_on, on);
        if (off > 0) return getString(R.string.ota_mods_off, off);
        if (st == 4) return getString(R.string.ota_failed,
                String.valueOf(Settings.Global.getString(getContentResolver(), UpdateJob.KEY_OTA_ERROR)));
        UpdateJob.Info i = UpdateJob.stored(this);
        if (i != null && UpdateJob.newer(i) && i.hasOta()) return getString(R.string.ota_ready, i.version);
        if (i != null && UpdateJob.newer(i) && !UpdateJob.encrypted() && !UpdateJob.candidates(i).isEmpty())
            return getString(R.string.ota_noenc);
        return getString(R.string.ota_none);
    }

    /** 3.6: a mirror probe runs (a second tap starts no second probe) */
    private static volatile boolean otaProbing;

    /** 3.4: install the newer release (confirm first), or restart after a finished install */
    private void installRow() {
        int st = Settings.Global.getInt(getContentResolver(), UpdateJob.KEY_OTA, 0);
        if (st == 1 || st == 2 || otaProbing) return;
        int off = Settings.Global.getInt(getContentResolver(), KEY_MODS_OFF, 0);
        int on = Settings.Global.getInt(getContentResolver(), KEY_MODS_ON, 0);
        if (st == 3 || (st == 0 && on > 0)) {
            String msg = st == 3 ? getString(R.string.ota_restart_msg)
                    + (off > 0 ? "\n\n" + getString(R.string.ota_mods_off, off) : "") : getString(R.string.ota_mods_on, on);
            new AlertDialog.Builder(this).setTitle(R.string.ota_restart).setMessage(msg)
                    .setPositiveButton(R.string.ota_restart, (d, w) ->
                            getSystemService(android.os.PowerManager.class).reboot(null))
                    .setNegativeButton(android.R.string.cancel, null).show();
            return;
        }
        UpdateJob.Info i = UpdateJob.stored(this);
        if (i == null || !UpdateJob.newer(i) || !i.hasOta()) {
            Toast.makeText(this, R.string.ota_none, Toast.LENGTH_SHORT).show();
            return;
        }
        // 3.6: the delta for this build first (small), then the full payload; the size shown is the first one
        java.util.List<UpdateJob.Payload> c = UpdateJob.candidates(i);
        long sz = c.get(0).size;
        String size = sz >= 1_000_000_000L ? String.format(java.util.Locale.getDefault(), "%.1f GB", sz / 1e9)
                : Math.max(1, sz / 1_000_000) + " MB";
        new AlertDialog.Builder(this).setTitle(getString(R.string.ota_confirm_title, i.version))
                .setMessage(getString(R.string.ota_confirm_msg, size))
                .setPositiveButton(R.string.ota_install_now, (d, w) -> {
                    if (otaProbing) return;
                    otaProbing = true;
                    Toast.makeText(this, R.string.ota_probing, Toast.LENGTH_SHORT).show();
                    android.content.Context app = getApplicationContext();
                    new Thread(() -> {
                        // mirror probe (network): fastest mirror first, the service falls back to the next one
                        boolean ok;
                        try {
                            String v = UpdateJob.payloadSetting(c);
                            ok = Settings.Global.putString(app.getContentResolver(), UpdateJob.KEY_OTA_PAYLOAD, v)
                                    && Status.putGlobal(app, UpdateJob.KEY_OTA, 1);
                        } finally {
                            otaProbing = false;
                        }
                        if (!ok) runOnUiThread(() -> Toast.makeText(app, R.string.pen_no_perm, Toast.LENGTH_LONG).show());
                    }, "pipa-ota-probe").start();
                })
                .setNeutralButton(R.string.upd_notes, (d, w) -> go(UpdateJob.view(i.notes)))
                .setNegativeButton(R.string.ota_later, null).show();
    }

    /** 4.1 (BUGS 221, service step a5): root modules paused for an OTA (count), and "restart to load them" (count) */
    static final String KEY_MODS_OFF = "pipa_ota_mods_off";
    static final String KEY_MODS_ON = "pipa_ota_mods_on";
}
