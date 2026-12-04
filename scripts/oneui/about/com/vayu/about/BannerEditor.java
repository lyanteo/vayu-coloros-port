package com.vayu.about;

import android.app.Activity;
import android.app.WallpaperManager;
import android.content.ComponentName;
import android.content.Context;
import android.content.Intent;
import android.graphics.Bitmap;
import android.graphics.BitmapFactory;
import android.graphics.Canvas;
import android.graphics.Color;
import android.graphics.Matrix;
import android.graphics.Paint;
import android.graphics.RectF;
import android.graphics.drawable.Drawable;
import android.graphics.drawable.GradientDrawable;
import android.net.Uri;
import android.os.Bundle;
import android.util.Log;
import android.util.TypedValue;
import android.view.GestureDetector;
import android.view.Gravity;
import android.view.MotionEvent;
import android.view.ScaleGestureDetector;
import android.view.View;
import android.view.ViewGroup;
import android.widget.Button;
import android.widget.FrameLayout;
import android.widget.LinearLayout;
import android.widget.TextView;
import android.widget.Toast;

import java.io.File;
import java.io.FileOutputStream;
import java.io.InputStream;

/** Editor banner "Tentang ponsel": pilih gambar, geser & cubit untuk mengatur, simpan. */
public final class BannerEditor extends Activity {
    static final String TAG = "VayuBanner";
    static final String FILE = "vayu_banner.jpg";
    static final float ASPECT = 1.9f;          // lebar : tinggi banner
    private static final int REQ_PICK = 7301;

    private CropView crop;

    // ---- dipakai ColorAbout ----
    public static void open(Context c) {
        try {
            Intent i = new Intent();
            i.setComponent(new ComponentName(c.getPackageName(), BannerEditor.class.getName()));
            if (!(c instanceof Activity)) i.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK);
            c.startActivity(i);
        } catch (Throwable t) {
            Log.w(TAG, "editor tidak bisa dibuka", t);
        }
    }

    public static Bitmap loadBanner(Context c) {
        try {
            File f = new File(c.getFilesDir(), FILE);
            if (!f.isFile()) return null;
            return BitmapFactory.decodeFile(f.getAbsolutePath());
        } catch (Throwable t) {
            return null;
        }
    }

    // ---- activity ----
    @Override
    protected void onCreate(Bundle b) {
        setTheme(android.R.style.Theme_DeviceDefault_NoActionBar);
        super.onCreate(b);
        try {
            build();
        } catch (Throwable t) {
            Log.w(TAG, "gagal membangun editor", t);
            finish();
        }
    }

    private int dp(float v) {
        return Math.round(TypedValue.applyDimension(TypedValue.COMPLEX_UNIT_DIP, v, getResources().getDisplayMetrics()));
    }

    private void build() {
        LinearLayout root = new LinearLayout(this);
        root.setOrientation(LinearLayout.VERTICAL);
        root.setPadding(dp(16), dp(56), dp(16), dp(24));
        root.setBackgroundColor(0xFF0E1014);

        TextView title = new TextView(this);
        title.setText("Atur banner");
        title.setTextColor(0xFFF2F3F6);
        title.setTextSize(TypedValue.COMPLEX_UNIT_SP, 24);
        root.addView(title);

        TextView hint = new TextView(this);
        hint.setText("Geser untuk memindah, cubit dua jari untuk memperbesar atau mengecilkan.");
        hint.setTextColor(0xFF9BA1AD);
        hint.setTextSize(TypedValue.COMPLEX_UNIT_SP, 14);
        LinearLayout.LayoutParams hp = new LinearLayout.LayoutParams(-1, -2);
        hp.topMargin = dp(6); hp.bottomMargin = dp(16);
        root.addView(hint, hp);

        crop = new CropView(this, dp(26));
        int w = getResources().getDisplayMetrics().widthPixels - dp(32);
        root.addView(crop, new LinearLayout.LayoutParams(-1, Math.round(w / ASPECT)));
        Bitmap start = loadBanner(this);
        crop.setBitmap(start != null ? start : wallpaper());

        LinearLayout row1 = row();
        row1.addView(button("Pilih gambar", true, new View.OnClickListener() {
            @Override public void onClick(View v) { pick(); }
        }), weight());
        row1.addView(button("Pakai wallpaper", false, new View.OnClickListener() {
            @Override public void onClick(View v) {
                new File(getFilesDir(), FILE).delete();
                crop.setBitmap(wallpaper());
                toast("Banner kembali ke wallpaper");
            }
        }), weight());
        root.addView(row1, rowLp(dp(20)));

        LinearLayout row2 = row();
        row2.addView(button("Batal", false, new View.OnClickListener() {
            @Override public void onClick(View v) { finish(); }
        }), weight());
        row2.addView(button("Simpan", true, new View.OnClickListener() {
            @Override public void onClick(View v) { save(); }
        }), weight());
        root.addView(row2, rowLp(dp(10)));

        setContentView(root);
    }

    private LinearLayout row() {
        LinearLayout r = new LinearLayout(this);
        r.setOrientation(LinearLayout.HORIZONTAL);
        return r;
    }

    private LinearLayout.LayoutParams rowLp(int top) {
        LinearLayout.LayoutParams p = new LinearLayout.LayoutParams(-1, -2);
        p.topMargin = top;
        return p;
    }

    private LinearLayout.LayoutParams weight() {
        LinearLayout.LayoutParams p = new LinearLayout.LayoutParams(0, dp(52), 1f);
        p.leftMargin = dp(4); p.rightMargin = dp(4);
        return p;
    }

    private Button button(String s, boolean primary, View.OnClickListener l) {
        Button b = new Button(this);
        b.setText(s);
        b.setAllCaps(false);
        b.setTextSize(TypedValue.COMPLEX_UNIT_SP, 15);
        b.setTextColor(primary ? Color.WHITE : 0xFFF2F3F6);
        GradientDrawable g = new GradientDrawable();
        g.setColor(primary ? 0xFF3E64FF : 0xFF1A1D24);
        g.setCornerRadius(dp(26));
        b.setBackground(g);
        b.setOnClickListener(l);
        return b;
    }

    private void toast(String s) {
        Toast.makeText(this, s, Toast.LENGTH_SHORT).show();
    }

    private void pick() {
        try {
            Intent i = new Intent(Intent.ACTION_OPEN_DOCUMENT);
            i.addCategory(Intent.CATEGORY_OPENABLE);
            i.setType("image/*");
            startActivityForResult(i, REQ_PICK);
        } catch (Throwable t) {
            try {
                Intent i = new Intent(Intent.ACTION_GET_CONTENT);
                i.setType("image/*");
                startActivityForResult(Intent.createChooser(i, "Pilih gambar"), REQ_PICK);
            } catch (Throwable t2) {
                toast("Tidak ada aplikasi pemilih gambar");
            }
        }
    }

    @Override
    protected void onActivityResult(int req, int res, Intent data) {
        super.onActivityResult(req, res, data);
        if (req != REQ_PICK || res != RESULT_OK || data == null || data.getData() == null) return;
        Bitmap bm = decode(data.getData());
        if (bm == null) { toast("Gambar tidak bisa dibuka"); return; }
        crop.setBitmap(bm);
    }

    /** Baca gambar dengan batas ukuran agar tidak kehabisan memori. */
    private Bitmap decode(Uri u) {
        try {
            BitmapFactory.Options o = new BitmapFactory.Options();
            o.inJustDecodeBounds = true;
            InputStream in = getContentResolver().openInputStream(u);
            BitmapFactory.decodeStream(in, null, o);
            in.close();
            int s = 1;
            while (o.outWidth / s > 2400 || o.outHeight / s > 2400) s *= 2;
            BitmapFactory.Options o2 = new BitmapFactory.Options();
            o2.inSampleSize = s;
            in = getContentResolver().openInputStream(u);
            Bitmap b = BitmapFactory.decodeStream(in, null, o2);
            in.close();
            return b;
        } catch (Throwable t) {
            Log.w(TAG, "decode gagal", t);
            return null;
        }
    }

    private Bitmap wallpaper() {
        try {
            Drawable d = WallpaperManager.getInstance(this).getDrawable();
            if (d == null) return null;
            int w = d.getIntrinsicWidth(), h = d.getIntrinsicHeight();
            if (w <= 0 || h <= 0) { w = 1080; h = 2400; }
            float k = Math.min(1f, 1440f / Math.max(w, h));
            Bitmap b = Bitmap.createBitmap(Math.round(w * k), Math.round(h * k), Bitmap.Config.ARGB_8888);
            d.setBounds(0, 0, b.getWidth(), b.getHeight());
            d.draw(new Canvas(b));
            return b;
        } catch (Throwable t) {
            return null;
        }
    }

    private void save() {
        Bitmap out = crop.render(1200, Math.round(1200 / ASPECT));
        if (out == null) { toast("Belum ada gambar"); return; }
        File f = new File(getFilesDir(), FILE);
        File tmp = new File(getFilesDir(), FILE + ".tmp");
        try {
            FileOutputStream os = new FileOutputStream(tmp);
            out.compress(Bitmap.CompressFormat.JPEG, 92, os);
            os.close();
            if (!tmp.renameTo(f)) throw new IllegalStateException("rename gagal");
            toast("Banner disimpan");
            finish();
        } catch (Throwable t) {
            tmp.delete();
            Log.w(TAG, "simpan gagal", t);
            toast("Gagal menyimpan banner");
        }
    }

    /** Bingkai banner: gambar bisa digeser dan dicubit; selalu menutupi seluruh bingkai. */
    static final class CropView extends View {
        private Bitmap bmp;
        private final Matrix m = new Matrix();
        private final Paint p = new Paint(Paint.ANTI_ALIAS_FLAG | Paint.FILTER_BITMAP_FLAG);
        private final Paint frame = new Paint(Paint.ANTI_ALIAS_FLAG);
        private final float radius;
        private final ScaleGestureDetector sg;
        private final GestureDetector gd;
        private final RectF tmp = new RectF();
        private final android.graphics.Path clip = new android.graphics.Path();

        CropView(Context c, float r) {
            super(c);
            radius = r;
            frame.setStyle(Paint.Style.STROKE);
            frame.setStrokeWidth(r / 10f);
            frame.setColor(0x66FFFFFF);
            sg = new ScaleGestureDetector(c, new ScaleGestureDetector.SimpleOnScaleGestureListener() {
                @Override public boolean onScale(ScaleGestureDetector d) {
                    m.postScale(d.getScaleFactor(), d.getScaleFactor(), d.getFocusX(), d.getFocusY());
                    fix(); invalidate(); return true;
                }
            });
            gd = new GestureDetector(c, new GestureDetector.SimpleOnGestureListener() {
                @Override public boolean onDown(MotionEvent e) { return true; }
                @Override public boolean onScroll(MotionEvent a, MotionEvent b, float dx, float dy) {
                    m.postTranslate(-dx, -dy); fix(); invalidate(); return true;
                }
            });
        }

        void setBitmap(Bitmap b) {
            bmp = b;
            post(new Runnable() { @Override public void run() { reset(); } });
        }

        private void reset() {
            m.reset();
            if (bmp == null || getWidth() == 0) { invalidate(); return; }
            float s = Math.max(getWidth() / (float) bmp.getWidth(), getHeight() / (float) bmp.getHeight());
            m.setScale(s, s);
            m.postTranslate((getWidth() - bmp.getWidth() * s) / 2f, (getHeight() - bmp.getHeight() * s) / 2f);
            invalidate();
        }

        /** Jaga agar gambar tetap menutupi bingkai (tidak ada celah kosong). */
        private void fix() {
            if (bmp == null) return;
            tmp.set(0, 0, bmp.getWidth(), bmp.getHeight());
            m.mapRect(tmp);
            float min = Math.max(getWidth() / tmp.width(), getHeight() / tmp.height());
            if (min > 1f) { m.postScale(min, min, getWidth() / 2f, getHeight() / 2f); tmp.set(0, 0, bmp.getWidth(), bmp.getHeight()); m.mapRect(tmp); }
            float dx = 0, dy = 0;
            if (tmp.left > 0) dx = -tmp.left; else if (tmp.right < getWidth()) dx = getWidth() - tmp.right;
            if (tmp.top > 0) dy = -tmp.top; else if (tmp.bottom < getHeight()) dy = getHeight() - tmp.bottom;
            m.postTranslate(dx, dy);
        }

        @Override protected void onSizeChanged(int w, int h, int ow, int oh) { reset(); }

        @Override public boolean onTouchEvent(MotionEvent e) {
            getParent().requestDisallowInterceptTouchEvent(true);
            boolean a = sg.onTouchEvent(e);
            boolean b = gd.onTouchEvent(e);
            return a || b || super.onTouchEvent(e);
        }

        @Override protected void onDraw(Canvas c) {
            clip.reset();
            clip.addRoundRect(0, 0, getWidth(), getHeight(), radius, radius, android.graphics.Path.Direction.CW);
            c.save();
            c.clipPath(clip);
            if (bmp != null) c.drawBitmap(bmp, m, p); else c.drawColor(0xFF2A2F39);
            c.restore();
            c.drawRoundRect(1, 1, getWidth() - 1, getHeight() - 1, radius, radius, frame);
        }

        /** Hasil potongan sesuai yang terlihat di bingkai. */
        Bitmap render(int ow, int oh) {
            if (bmp == null || getWidth() == 0) return null;
            Bitmap out = Bitmap.createBitmap(ow, oh, Bitmap.Config.ARGB_8888);
            Canvas c = new Canvas(out);
            Matrix mm = new Matrix(m);
            mm.postScale(ow / (float) getWidth(), oh / (float) getHeight());
            c.drawBitmap(bmp, mm, p);
            return out;
        }
    }
}
