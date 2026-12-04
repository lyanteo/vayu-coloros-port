package com.vayu.about;

import android.app.WallpaperManager;
import android.content.Context;
import android.graphics.Bitmap;
import android.graphics.BitmapShader;
import android.graphics.Canvas;
import android.graphics.Color;
import android.graphics.ColorFilter;
import android.graphics.LinearGradient;
import android.graphics.Matrix;
import android.graphics.Paint;
import android.graphics.PixelFormat;
import android.graphics.Rect;
import android.graphics.RectF;
import android.graphics.Shader;
import android.graphics.Typeface;
import android.graphics.drawable.Drawable;
import android.graphics.drawable.GradientDrawable;
import android.os.Build;
import android.util.Log;
import android.util.TypedValue;
import android.view.Gravity;
import android.view.View;
import android.view.ViewGroup;
import android.widget.LinearLayout;
import android.widget.TextView;

import java.lang.reflect.Method;

/**
 * Header "About phone" bergaya ColorOS 16 untuk One UI 8 (port vayu).
 * Dipanggil dari DeviceInfoHeaderPreferenceController.displayPreference()
 * dengan view header (layout sec_device_info_settings_header).
 * Semua dibungkus try/catch: kalau gagal, tampilan asli Samsung tetap dipakai.
 */
public final class ColorAbout {
    private static final String TAG = "VayuAbout";
    private static final String MARK = "vayu-coloros";

    private ColorAbout() {}

    public static void apply(View header) {
        try {
            applyInner(header);
        } catch (Throwable t) {
            Log.w(TAG, "apply gagal, pakai tampilan asli", t);
        }
    }

    private static void applyInner(View header) {
        if (header == null) return;
        Context c = header.getContext();
        ViewGroup top = (ViewGroup) header.findViewById(id(c, "ll_top_container"));
        if (top == null) return;
        if (MARK.equals(top.getTag())) return;
        top.setTag(MARK);

        hide(header, c, "device_name_space");

        // Kartu banner: gambar pilihan pengguna (BannerEditor) atau wallpaper blur
        Bitmap custom = BannerEditor.loadBanner(c);
        top.setBackground(new BannerDrawable(custom != null ? custom : blurredWallpaper(c), dp(c, 26)));
        top.setClickable(true);
        top.setOnClickListener(new View.OnClickListener() {
            @Override public void onClick(View v) { BannerEditor.open(v.getContext()); }
        });
        top.setPadding(dp(c, 20), dp(c, 18), dp(c, 20), dp(c, 16));
        top.setMinimumHeight(0);
        ViewGroup.LayoutParams lp = top.getLayoutParams();
        if (lp instanceof ViewGroup.MarginLayoutParams) {
            ((ViewGroup.MarginLayoutParams) lp).setMargins(0, dp(c, 8), 0, dp(c, 14));
            top.setLayoutParams(lp);
        }

        // Gambar perangkat (kalau ada) tidak cocok di banner -> sembunyikan
        hide(header, c, "device_image");

        TextView name = (TextView) header.findViewById(id(c, "device_name"));
        if (name != null) {
            name.setTextColor(Color.WHITE);
            name.setTextSize(TypedValue.COMPLEX_UNIT_SP, 17);
            shadow(c, name);
        }

        View edit = header.findViewById(id(c, "device_name_edit_button"));
        if (edit instanceof TextView) {
            TextView b = (TextView) edit;
            b.setTextColor(Color.WHITE);
            GradientDrawable pill = new GradientDrawable();
            pill.setColor(0x33FFFFFF);
            pill.setCornerRadius(dp(c, 18));
            b.setBackground(pill);
            b.setMinHeight(dp(c, 30)); b.setTextSize(TypedValue.COMPLEX_UNIT_SP, 13);
            b.setMinimumHeight(dp(c, 30));
        }

        int at = (name != null) ? top.indexOfChild(name) + 1 : top.getChildCount();

        String mt = prop("ro.vayu.maintainer");
        TextView maint = text(c, "Maintainer: " + (mt.length() > 0 ? mt : "HiraTeam"), 12);
        maint.setAlpha(0.92f);
        top.addView(maint, at++, wrap(c, 0));

        TextView logo = text(c, "One UI", 40);
        logo.setTextColor(0xFFFFE6F0);
        logo.setTypeface(Typeface.create("sans-serif", Typeface.BOLD));
        logo.setLetterSpacing(-0.02f);
        top.addView(logo, at++, wrap(c, 4));

        TextView ver = text(c, oneUiVersion() + "  |  Android " + Build.VERSION.RELEASE, 15);
        top.addView(ver, at++, wrap(c, 0));

        String patch = Build.VERSION.SECURITY_PATCH;
        TextView info = text(c, (patch != null && patch.length() > 0)
                ? "Security patch " + patch : Build.DISPLAY, 12);
        info.setAlpha(0.9f);
        top.addView(info, at++, wrap(c, 6));

        // Kartu info di bawahnya: beri jarak agar terlihat terpisah dari banner
        View mid = header.findViewById(id(c, "ll_middle_container"));
        if (mid != null) {
            mid.setPadding(mid.getPaddingLeft(), dp(c, 6), mid.getPaddingRight(), mid.getPaddingBottom());
        }
    }

    // ---- util ----

    private static int id(Context c, String n) {
        return c.getResources().getIdentifier(n, "id", c.getPackageName());
    }

    private static void hide(View root, Context c, String n) {
        int i = id(c, n);
        if (i == 0) return;
        View v = root.findViewById(i);
        if (v != null) v.setVisibility(View.GONE);
    }

    static int dp(Context c, float v) {
        return Math.round(TypedValue.applyDimension(TypedValue.COMPLEX_UNIT_DIP, v,
                c.getResources().getDisplayMetrics()));
    }

    private static TextView text(Context c, String s, float sp) {
        TextView t = new TextView(c);
        t.setText(s);
        t.setTextColor(Color.WHITE);
        t.setTextSize(TypedValue.COMPLEX_UNIT_SP, sp);
        t.setGravity(Gravity.CENTER);
        shadow(c, t);
        return t;
    }

    private static void shadow(Context c, TextView t) {
        t.setShadowLayer(dp(c, 6), 0, dp(c, 1), 0x55000000);
    }

    private static LinearLayout.LayoutParams wrap(Context c, int topMarginDp) {
        LinearLayout.LayoutParams p = new LinearLayout.LayoutParams(
                ViewGroup.LayoutParams.WRAP_CONTENT, ViewGroup.LayoutParams.WRAP_CONTENT);
        p.topMargin = dp(c, topMarginDp);
        p.gravity = Gravity.CENTER_HORIZONTAL;
        return p;
    }

    static String prop(String k) {
        try {
            Class<?> sp = Class.forName("android.os.SystemProperties");
            Method m = sp.getMethod("get", String.class, String.class);
            return (String) m.invoke(null, k, "");
        } catch (Throwable t) {
            return "";
        }
    }

    private static String oneUiVersion() {
        // ro.build.version.oneui = 80000 -> "8.0"
        String v = prop("ro.build.version.oneui");
        try {
            int n = Integer.parseInt(v.trim());
            int major = n / 10000, minor = (n / 100) % 100, patch = n % 100;
            return patch > 0 ? (major + "." + minor + "." + patch) : (major + "." + minor);
        } catch (Throwable t) {
            return "8.0";
        }
    }

    private static Bitmap blurredWallpaper(Context c) {
        try {
            Drawable d = WallpaperManager.getInstance(c).getDrawable();
            if (d == null) return null;
            int w = d.getIntrinsicWidth(), h = d.getIntrinsicHeight();
            if (w <= 0 || h <= 0) { w = 1080; h = 2400; }
            // turun bertahap (filter) supaya tidak kotak-kotak
            Bitmap big = Bitmap.createBitmap(w / 2 > 0 ? w / 2 : 1, h / 2 > 0 ? h / 2 : 1, Bitmap.Config.ARGB_8888);
            d.setBounds(0, 0, big.getWidth(), big.getHeight());
            d.draw(new Canvas(big));
            int sw = 240, sh = Math.max(1, Math.round(sw * (float) h / w));
            Bitmap small = Bitmap.createScaledBitmap(big, sw, sh, true);
            if (small != big) big.recycle();
            if (!small.isMutable() || small.getConfig() != Bitmap.Config.ARGB_8888)
                small = small.copy(Bitmap.Config.ARGB_8888, true);
            int[] px = new int[sw * sh];
            small.getPixels(px, 0, sw, 0, 0, sw, sh);
            for (int i = 0; i < 3; i++) { boxH(px, sw, sh, 10); boxV(px, sw, sh, 10); }
            small.setPixels(px, 0, sw, 0, 0, sw, sh);
            return small;
        } catch (Throwable t) {
            Log.w(TAG, "wallpaper tidak bisa dibaca, pakai gradien", t);
            return null;
        }
    }

    private static void boxH(int[] p, int w, int h, int r) {
        int[] row = new int[w]; int n = r * 2 + 1;
        for (int y = 0; y < h; y++) {
            int o = y * w, sa = 0, sr = 0, sg = 0, sb = 0;
            for (int k = -r; k <= r; k++) { int c = p[o + Math.min(w - 1, Math.max(0, k))];
                sa += c >>> 24; sr += (c >> 16) & 255; sg += (c >> 8) & 255; sb += c & 255; }
            for (int x = 0; x < w; x++) {
                row[x] = ((sa / n) << 24) | ((sr / n) << 16) | ((sg / n) << 8) | (sb / n);
                int c1 = p[o + Math.min(w - 1, x + r + 1)], c0 = p[o + Math.max(0, x - r)];
                sa += (c1 >>> 24) - (c0 >>> 24); sr += ((c1 >> 16) & 255) - ((c0 >> 16) & 255);
                sg += ((c1 >> 8) & 255) - ((c0 >> 8) & 255); sb += (c1 & 255) - (c0 & 255);
            }
            System.arraycopy(row, 0, p, o, w);
        }
    }

    private static void boxV(int[] p, int w, int h, int r) {
        int[] col = new int[h]; int n = r * 2 + 1;
        for (int x = 0; x < w; x++) {
            int sa = 0, sr = 0, sg = 0, sb = 0;
            for (int k = -r; k <= r; k++) { int c = p[Math.min(h - 1, Math.max(0, k)) * w + x];
                sa += c >>> 24; sr += (c >> 16) & 255; sg += (c >> 8) & 255; sb += c & 255; }
            for (int y = 0; y < h; y++) {
                col[y] = ((sa / n) << 24) | ((sr / n) << 16) | ((sg / n) << 8) | (sb / n);
                int c1 = p[Math.min(h - 1, y + r + 1) * w + x], c0 = p[Math.max(0, y - r) * w + x];
                sa += (c1 >>> 24) - (c0 >>> 24); sr += ((c1 >> 16) & 255) - ((c0 >> 16) & 255);
                sg += ((c1 >> 8) & 255) - ((c0 >> 8) & 255); sb += (c1 & 255) - (c0 & 255);
            }
            for (int y = 0; y < h; y++) p[y * w + x] = col[y];
        }
    }

    /** Latar banner: bitmap (center-crop) atau gradien, sudut membulat, sedikit gelap agar teks terbaca. */
    static final class BannerDrawable extends Drawable {
        private final Bitmap bmp;
        private final float r;
        private final Paint p = new Paint(Paint.ANTI_ALIAS_FLAG | Paint.FILTER_BITMAP_FLAG);
        private final Paint shade = new Paint(Paint.ANTI_ALIAS_FLAG);
        private final RectF rect = new RectF();

        BannerDrawable(Bitmap b, float radius) {
            bmp = b;
            r = radius;
            shade.setColor(0x30000000);
        }

        @Override
        protected void onBoundsChange(Rect b) {
            rect.set(b);
            if (b.width() <= 0 || b.height() <= 0) return;
            if (bmp != null) {
                BitmapShader s = new BitmapShader(bmp, Shader.TileMode.CLAMP, Shader.TileMode.CLAMP);
                float sc = Math.max(b.width() / (float) bmp.getWidth(), b.height() / (float) bmp.getHeight());
                Matrix m = new Matrix();
                m.setScale(sc, sc);
                m.postTranslate(b.left + (b.width() - bmp.getWidth() * sc) / 2f,
                        b.top + (b.height() - bmp.getHeight() * sc) / 2f);
                s.setLocalMatrix(m);
                p.setShader(s);
            } else {
                p.setShader(new LinearGradient(b.left, b.top, b.right, b.bottom,
                        new int[] {0xFF5B5BD6, 0xFFD979B4, 0xFFF3B37A}, null, Shader.TileMode.CLAMP));
            }
        }

        @Override
        public void draw(Canvas canvas) {
            canvas.drawRoundRect(rect, r, r, p);
            canvas.drawRoundRect(rect, r, r, shade);
        }

        @Override public void setAlpha(int a) { p.setAlpha(a); }
        @Override public void setColorFilter(ColorFilter cf) { p.setColorFilter(cf); }
        @Override public int getOpacity() { return PixelFormat.TRANSLUCENT; }
    }
}
