package com.android.internal.vayu;

import android.content.Context;
import android.os.Build;
import android.os.SystemProperties;
import android.util.Log;

import java.lang.reflect.Field;

/**
 * vayu Lab: spoof model per aplikasi (hanya android.os.Build di proses aplikasi itu).
 * Tidak menyentuh keystore / attestation / integrity.
 * Pengaturan: persist.sys.vayu.sp.<paket> = kunci preset (atau "off"); master persist.sys.vayu.sp = 0 mematikan semua.
 */
public final class VayuSpoof {
    private static final String TAG = "VayuSpoof";
    private static boolean done;

    private VayuSpoof() {}

    // kunci, BRAND, MANUFACTURER, MODEL, DEVICE, PRODUCT
    private static final String[][] P = {
        {"s25u", "samsung", "samsung", "SM-S938B", "pa3q", "pa3qxxx"},
        {"s24u", "samsung", "samsung", "SM-S928B", "e3q", "e3qxxx"},
        {"rog8", "asus", "asus", "ASUS_AI2401_A", "AI2401", "WW_AI2401"},
        {"mi14pro", "Xiaomi", "Xiaomi", "23116PN5BC", "shennong", "shennong"},
        {"op12", "OnePlus", "OnePlus", "CPH2581", "OP595DL1", "CPH2581"},
        {"xperia1v", "Sony", "Sony", "XQ-DQ72", "pdx234", "pdx234"},
        {"pixel9pro", "google", "Google", "Pixel 9 Pro", "caiman", "caiman"},
    };

    public static void apply(Context c) {
        try {
            if (done || c == null) return;
            done = true;
            if ("0".equals(SystemProperties.get("persist.sys.vayu.sp", "1"))) return;
            String pkg = c.getPackageName();
            if (pkg == null || pkg.equals("android") || pkg.equals("com.android.settings")) return;
            String key = SystemProperties.get("persist.sys.vayu.sp." + pkg, "");
            if (key.length() == 0 && pkg.equals("com.samsung.android.themestore")) key = "s24u";
            if (key.length() == 0 || key.equals("off")) return;
            for (String[] p : P) {
                if (!p[0].equals(key)) continue;
                set("BRAND", p[1]); set("MANUFACTURER", p[2]); set("MODEL", p[3]);
                set("DEVICE", p[4]); set("PRODUCT", p[5]);
                Log.i(TAG, pkg + " -> " + p[3]);
                return;
            }
        } catch (Throwable t) {
            Log.w(TAG, "gagal", t);
        }
    }

    private static void set(String name, String v) {
        try {
            Field f = Build.class.getDeclaredField(name);
            f.setAccessible(true);
            f.set(null, v);
        } catch (Throwable t) {
            Log.w(TAG, "field " + name, t);
        }
    }
}
