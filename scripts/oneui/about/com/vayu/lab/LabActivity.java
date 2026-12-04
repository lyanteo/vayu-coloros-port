package com.vayu.lab;

import android.app.Activity;
import android.app.AlertDialog;
import android.content.Context;
import android.content.Intent;
import android.content.pm.ApplicationInfo;
import android.content.pm.PackageManager;
import android.graphics.Color;
import android.graphics.Typeface;
import android.graphics.drawable.Drawable;
import android.graphics.drawable.GradientDrawable;
import android.os.Bundle;
import android.util.TypedValue;
import android.view.Gravity;
import android.view.View;
import android.view.ViewGroup;
import android.widget.BaseAdapter;
import android.widget.ImageView;
import android.widget.LinearLayout;
import android.widget.ListView;
import android.widget.ProgressBar;
import android.widget.ScrollView;
import android.widget.Switch;
import android.widget.TextView;
import android.widget.Toast;

import java.lang.reflect.Method;
import java.text.Collator;
import java.util.ArrayList;
import java.util.Collections;
import java.util.Comparator;
import java.util.List;

/** vayu Lab: saklar mod ROM (spoof per aplikasi, downgrade, ...). */
public class LabActivity extends Activity {
    static final String SP = "persist.sys.vayu.sp";
    static final String DG = "persist.sys.vayu.downgrade";
    static final String THEME = "com.samsung.android.themestore";

    static final String[] KEYS = {"", "off", "s25u", "s24u", "rog8", "mi14pro", "op12", "xperia1v", "pixel9pro"};
    static final String[] NAMES = {"Bawaan", "Mati", "Galaxy S25 Ultra", "Galaxy S24 Ultra", "ROG Phone 8",
            "Xiaomi 14 Pro", "OnePlus 12", "Xperia 1 V", "Pixel 9 Pro"};

    private boolean dark;

    @Override protected void onCreate(Bundle b) {
        setTheme(android.R.style.Theme_DeviceDefault_DayNight);
        super.onCreate(b);
        dark = (getResources().getConfiguration().uiMode & 0x30) == 0x20;
        if (getActionBar() != null) getActionBar().hide();
        getWindow().setStatusBarColor(bg()); getWindow().setNavigationBarColor(bg());
        if ("apps".equals(getIntent().getStringExtra("mode"))) showApps(); else showMain();
    }

    @Override public boolean onNavigateUp() { finish(); return true; }

    // ---------- util ----------
    int dp(float v) { return Math.round(TypedValue.applyDimension(TypedValue.COMPLEX_UNIT_DIP, v, getResources().getDisplayMetrics())); }
    int fg() { return dark ? 0xFFFAFAFA : 0xFF111111; }
    int sub() { return dark ? 0xFF9A9A9A : 0xFF6B6B6B; }
    int card() { return dark ? 0xFF171717 : 0xFFFFFFFF; }
    int bg() { return dark ? 0xFF000000 : 0xFFF2F2F2; }

    static String prop(String k, String d) {
        try { Method m = Class.forName("android.os.SystemProperties").getMethod("get", String.class, String.class);
            return (String) m.invoke(null, k, d); } catch (Throwable t) { return d; }
    }
    boolean setProp(String k, String v) {
        try { Class.forName("android.os.SystemProperties").getMethod("set", String.class, String.class).invoke(null, k, v); return true; }
        catch (Throwable t) { Toast.makeText(this, "Gagal menyimpan: " + t.getCause(), Toast.LENGTH_LONG).show(); return false; }
    }
    static String nameOf(String key) { for (int i = 0; i < KEYS.length; i++) if (KEYS[i].equals(key)) return NAMES[i]; return key; }

    TextView tv(String s, float sp, int color, boolean bold) {
        TextView t = new TextView(this); t.setText(s); t.setTextSize(TypedValue.COMPLEX_UNIT_SP, sp); t.setTextColor(color);
        if (bold) t.setTypeface(Typeface.create("sans-serif-medium", Typeface.NORMAL)); return t;
    }
    LinearLayout cardBox() {
        LinearLayout l = new LinearLayout(this); l.setOrientation(LinearLayout.VERTICAL);
        GradientDrawable g = new GradientDrawable(); g.setColor(card()); g.setCornerRadius(dp(24)); l.setBackground(g);
        LinearLayout.LayoutParams p = new LinearLayout.LayoutParams(-1, -2); p.setMargins(dp(12), dp(6), dp(12), dp(6)); l.setLayoutParams(p);
        l.setPadding(0, dp(6), 0, dp(6)); return l;
    }
    View row(String title, String summary, final Switch sw, View.OnClickListener click) {
        LinearLayout r = new LinearLayout(this); r.setOrientation(LinearLayout.HORIZONTAL); r.setGravity(Gravity.CENTER_VERTICAL);
        r.setPadding(dp(22), dp(14), dp(18), dp(14)); r.setMinimumHeight(dp(64));
        LinearLayout tx = new LinearLayout(this); tx.setOrientation(LinearLayout.VERTICAL);
        tx.addView(tv(title, 17, fg(), false));
        if (summary != null) { TextView s = tv(summary, 13.5f, sub(), false); s.setPadding(0, dp(2), 0, 0); tx.addView(s); }
        r.addView(tx, new LinearLayout.LayoutParams(0, -2, 1));
        if (sw != null) { r.addView(sw); r.setOnClickListener(new View.OnClickListener() { public void onClick(View v) { sw.toggle(); } }); }
        else if (click != null) r.setOnClickListener(click);
        TypedValue tvv = new TypedValue(); getTheme().resolveAttribute(android.R.attr.selectableItemBackground, tvv, true);
        r.setForeground(getDrawable(tvv.resourceId));
        return r;
    }
    /** Bungkus isi dengan judul sendiri + jarak status/navigation bar (aman untuk edge-to-edge). */
    View frame(String title, View body) {
        final LinearLayout f = new LinearLayout(this); f.setOrientation(LinearLayout.VERTICAL); f.setBackgroundColor(bg());
        LinearLayout bar = new LinearLayout(this); bar.setGravity(Gravity.CENTER_VERTICAL); bar.setPadding(dp(8), dp(6), dp(16), dp(6));
        ImageView back = new ImageView(this);
        try { TypedValue t = new TypedValue(); getTheme().resolveAttribute(android.R.attr.homeAsUpIndicator, t, true); back.setImageDrawable(getDrawable(t.resourceId)); } catch (Throwable e) { }
        back.setColorFilter(fg()); back.setPadding(dp(12), dp(12), dp(12), dp(12));
        TypedValue tv0 = new TypedValue(); getTheme().resolveAttribute(android.R.attr.selectableItemBackgroundBorderless, tv0, true);
        try { back.setBackground(getDrawable(tv0.resourceId)); } catch (Throwable e) { }
        back.setOnClickListener(new View.OnClickListener() { public void onClick(View v) { finish(); } });
        bar.addView(back, new LinearLayout.LayoutParams(dp(48), dp(48)));
        TextView t = tv(title, 24, fg(), true); t.setPadding(dp(8), 0, 0, 0); bar.addView(t);
        f.addView(bar, new LinearLayout.LayoutParams(-1, dp(64)));
        f.addView(body, new LinearLayout.LayoutParams(-1, 0, 1));
        f.setOnApplyWindowInsetsListener(new View.OnApplyWindowInsetsListener() {
            public android.view.WindowInsets onApplyWindowInsets(View v, android.view.WindowInsets in) {
                android.graphics.Insets i = in.getInsets(android.view.WindowInsets.Type.systemBars() | android.view.WindowInsets.Type.displayCutout());
                v.setPadding(i.left, i.top, i.right, i.bottom); return in; } });
        return f;
    }

    TextView header(String s) { TextView t = tv(s, 14, 0xFF3E91FF, true); t.setPadding(dp(32), dp(18), dp(24), dp(4)); return t; }

    // ---------- halaman utama ----------
    void showMain() {
        setTitle("vayu Lab");
        ScrollView sv = new ScrollView(this); sv.setBackgroundColor(bg());
        LinearLayout root = new LinearLayout(this); root.setOrientation(LinearLayout.VERTICAL); root.setPadding(0, dp(8), 0, dp(24));
        sv.addView(root);

        root.addView(header("Aplikasi & game"));
        LinearLayout c1 = cardBox();
        final Switch sp = new Switch(this); sp.setChecked(!"0".equals(prop(SP, "1")));
        sp.setOnCheckedChangeListener(new android.widget.CompoundButton.OnCheckedChangeListener() {
            public void onCheckedChanged(android.widget.CompoundButton b, boolean on) { setProp(SP, on ? "1" : "0"); } });
        c1.addView(row("Spoof perangkat", "Aplikasi terpilih mengira HP ini perangkat lain (grafik game, Theme Store)", sp, null));
        c1.addView(row("Atur spoof per aplikasi", "Pilih aplikasi dan profil perangkat", null, new View.OnClickListener() {
            public void onClick(View v) { startActivity(new Intent(LabActivity.this, LabActivity.class).putExtra("mode", "apps")); } }));
        root.addView(c1);

        root.addView(header("vayu Island"));
        LinearLayout c3 = cardBox();
        final android.content.ContentResolver cr = getContentResolver();
        final Switch is = new Switch(this); is.setChecked(android.provider.Settings.Global.getInt(cr, "vayu_island", 0) == 1);
        is.setOnCheckedChangeListener(new android.widget.CompoundButton.OnCheckedChangeListener() {
            public void onCheckedChanged(android.widget.CompoundButton b, boolean on) {
                try {
                    android.provider.Settings.Global.putInt(cr, "vayu_island", on ? 1 : 0);
                    if (on) com.vayu.island.IslandService.start(LabActivity.this); else com.vayu.island.IslandService.stop(LabActivity.this);
                } catch (Throwable t) { Toast.makeText(LabActivity.this, "Gagal: " + t, Toast.LENGTH_LONG).show(); }
            } });
        c3.addView(row("vayu Island", "Pil di kamera depan: notifikasi, musik, cas, navigasi, timer, download, pesanan. Menggantikan pop-up notifikasi", is, null));
        final String[] st = {"Hitam", "Kaca", "Liquid glass"}; final String[] sv2 = {"black", "glass", "liquid"};
        String cs = android.provider.Settings.Global.getString(cr, "vayu_island_style"); int ci = 0;
        for (int i = 0; i < sv2.length; i++) if (sv2[i].equals(cs)) ci = i;
        final int sel0 = ci;
        c3.addView(row("Gaya island", st[ci], null, new View.OnClickListener() { public void onClick(View v) {
            new AlertDialog.Builder(LabActivity.this).setTitle("Gaya island").setSingleChoiceItems(st, sel0, new android.content.DialogInterface.OnClickListener() {
                public void onClick(android.content.DialogInterface d, int w) {
                    android.provider.Settings.Global.putString(cr, "vayu_island_style", sv2[w]); d.dismiss(); recreate(); } })
                .setNegativeButton(android.R.string.cancel, null).show(); } }));
        root.addView(c3);

        root.addView(header("Sistem"));
        LinearLayout c4 = cardBox();
        final Switch bl = new Switch(this); bl.setChecked(android.provider.Settings.Global.getInt(cr, "disable_window_blurs", 0) == 0);
        bl.setOnCheckedChangeListener(new android.widget.CompoundButton.OnCheckedChangeListener() {
            public void onCheckedChanged(android.widget.CompoundButton b, boolean on) {
                try { android.provider.Settings.Global.putInt(cr, "disable_window_blurs", on ? 0 : 1); } catch (Throwable t) { Toast.makeText(LabActivity.this, "Gagal: " + t, Toast.LENGTH_LONG).show(); } } });
        c4.addView(row("Efek blur", "Blur di panel notifikasi, island Kaca, dll. Matikan untuk hemat baterai/GPU", bl, null));
        root.addView(c4);
        LinearLayout c2 = cardBox();
        final Switch dg = new Switch(this); dg.setChecked("1".equals(prop(DG, "0")));
        dg.setOnCheckedChangeListener(new android.widget.CompoundButton.OnCheckedChangeListener() {
            public void onCheckedChanged(android.widget.CompoundButton b, boolean on) { setProp(DG, on ? "1" : "0"); } });
        c2.addView(row("Izinkan downgrade aplikasi", "Pasang versi lebih lama tanpa uninstall (data tetap)", dg, null));
        root.addView(c2);

        TextView note = tv("Spoof hanya mengubah nama perangkat di aplikasi terpilih, tidak mengubah keamanan/integrity. Buka ulang aplikasi setelah mengubah.", 12.5f, sub(), false);
        note.setPadding(dp(32), dp(14), dp(32), 0); root.addView(note);
        setContentView(frame("vayu Lab", sv));
    }

    // ---------- daftar aplikasi ----------
    static final class App { String pkg, label; Drawable icon; }
    List<App> apps = new ArrayList<>();
    BaseAdapter adapter;

    void showApps() {
        setTitle("Spoof per aplikasi");
        final LinearLayout root = new LinearLayout(this); root.setOrientation(LinearLayout.VERTICAL);
        final ProgressBar pb = new ProgressBar(this); LinearLayout.LayoutParams pp = new LinearLayout.LayoutParams(-2, -2);
        pp.gravity = Gravity.CENTER_HORIZONTAL; pp.topMargin = dp(40); root.addView(pb, pp);
        final ListView lv = new ListView(this); lv.setDivider(null); lv.setVisibility(View.GONE);
        root.addView(lv, new LinearLayout.LayoutParams(-1, -1));
        setContentView(frame("Spoof per aplikasi", root));
        adapter = new BaseAdapter() {
            public int getCount() { return apps.size(); }
            public Object getItem(int i) { return apps.get(i); }
            public long getItemId(int i) { return i; }
            public View getView(int i, View v, ViewGroup parent) {
                App a = apps.get(i);
                LinearLayout r = new LinearLayout(LabActivity.this); r.setGravity(Gravity.CENTER_VERTICAL);
                r.setPadding(dp(22), dp(10), dp(18), dp(10));
                ImageView iv = new ImageView(LabActivity.this); iv.setImageDrawable(a.icon);
                r.addView(iv, new LinearLayout.LayoutParams(dp(40), dp(40)));
                LinearLayout tx = new LinearLayout(LabActivity.this); tx.setOrientation(LinearLayout.VERTICAL); tx.setPadding(dp(16), 0, 0, 0);
                tx.addView(tv(a.label, 16, fg(), false));
                String k = prop(SP + "." + a.pkg, "");
                String s = k.length() == 0 ? (THEME.equals(a.pkg) ? "Bawaan: Galaxy S24 Ultra" : "Tidak di-spoof") : nameOf(k);
                tx.addView(tv(s, 13, k.length() > 0 && !k.equals("off") ? 0xFF3E91FF : sub(), false));
                r.addView(tx, new LinearLayout.LayoutParams(0, -2, 1));
                return r;
            }
        };
        lv.setAdapter(adapter);
        lv.setOnItemClickListener(new android.widget.AdapterView.OnItemClickListener() {
            public void onItemClick(android.widget.AdapterView<?> p, View v, int i, long id) { pick(apps.get(i)); } });
        new Thread(new Runnable() { public void run() {
            final PackageManager pm = getPackageManager();
            final List<App> out = new ArrayList<>();
            for (ApplicationInfo ai : pm.getInstalledApplications(0)) {
                if (pm.getLaunchIntentForPackage(ai.packageName) == null && !THEME.equals(ai.packageName)) continue;
                if (ai.packageName.equals(getPackageName())) continue;
                App a = new App(); a.pkg = ai.packageName; a.label = String.valueOf(ai.loadLabel(pm));
                try { a.icon = ai.loadIcon(pm); } catch (Throwable t) { }
                out.add(a);
            }
            final Collator col = Collator.getInstance();
            Collections.sort(out, new Comparator<App>() { public int compare(App x, App y) {
                boolean sx = prop(SP + "." + x.pkg, "").length() > 0, sy = prop(SP + "." + y.pkg, "").length() > 0;
                if (sx != sy) return sx ? -1 : 1; return col.compare(x.label, y.label); } });
            runOnUiThread(new Runnable() { public void run() {
                apps = out; pb.setVisibility(View.GONE); lv.setVisibility(View.VISIBLE); adapter.notifyDataSetChanged(); } });
        } }).start();
    }

    void pick(final App a) {
        String cur = prop(SP + "." + a.pkg, "");
        int sel = 0; for (int i = 0; i < KEYS.length; i++) if (KEYS[i].equals(cur)) sel = i;
        new AlertDialog.Builder(this).setTitle(a.label)
            .setSingleChoiceItems(NAMES, sel, new android.content.DialogInterface.OnClickListener() { public void onClick(android.content.DialogInterface d, int which) {
                // properti kosong tidak bisa di-set; "bawaan" = string kosong lewat spasi dihapus
                if (setProp(SP + "." + a.pkg, KEYS[which].length() == 0 ? "" : KEYS[which])) {
                    try { ((android.app.ActivityManager) getSystemService(Context.ACTIVITY_SERVICE)).killBackgroundProcesses(a.pkg); } catch (Throwable t) { }
                    adapter.notifyDataSetChanged();
                    Toast.makeText(LabActivity.this, "Buka ulang " + a.label, Toast.LENGTH_SHORT).show();
                }
                d.dismiss();
            } }).setNegativeButton(android.R.string.cancel, null).show();
    }
}
