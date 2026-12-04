package com.vayu.island;

import android.animation.TimeInterpolator;
import android.animation.ValueAnimator;
import android.content.Context;
import android.graphics.Bitmap;
import android.graphics.BitmapShader;
import android.graphics.Canvas;
import android.graphics.Color;
import android.graphics.Matrix;
import android.graphics.Paint;
import android.graphics.Path;
import android.graphics.Rect;
import android.graphics.RectF;
import android.graphics.Shader;
import android.graphics.Typeface;
import android.graphics.drawable.Drawable;
import android.os.SystemClock;
import android.text.TextPaint;
import android.text.TextUtils;
import android.util.TypedValue;
import android.view.HapticFeedbackConstants;
import android.view.MotionEvent;
import android.view.View;
import android.view.WindowManager;

import java.lang.reflect.Method;

/** Gambar pil island + isinya; animasi pegas antar-keadaan. */
public class IslandView extends View {
    static final int IDLE = 0, MUSIC_C = 1, MUSIC_X = 2, CHARGE = 3, NOTIF = 4, NAV_C = 5, NAV_X = 6;
    final IslandService s;
    float camCx, camCy, camR;
    int state = -1, prevState = IDLE;
    float[] cur = {0, 0, 0, 0}, from = {0, 0, 0, 0}, to = {0, 0, 0, 0};
    float p = 1; ValueAnimator anim; int ox;
    boolean glass, live = true;
    Drawable blur; Method mBlurR, mCorner, mColor;
    int artColor = 0xFFFFFFFF; Bitmap art; BitmapShader artSh;

    final Paint fill = new Paint(Paint.ANTI_ALIAS_FLAG), line = new Paint(Paint.ANTI_ALIAS_FLAG), ip = new Paint(Paint.ANTI_ALIAS_FLAG);
    final TextPaint tp = new TextPaint(Paint.ANTI_ALIAS_FLAG);
    final RectF rf = new RectF(); final Path path = new Path();
    final RectF rPrev = new RectF(), rPlay = new RectF(), rNext = new RectF();

    /** pegas teredam (mirip spring iOS, sedikit memantul) */
    static final TimeInterpolator SPRING = new TimeInterpolator() {
        public float getInterpolation(float t) {
            double z = 0.74, w = 15.0, T = t * 0.62, wd = w * Math.sqrt(1 - z * z);
            return (float) (1 - Math.exp(-z * w * T) * (Math.cos(wd * T) + z * w / wd * Math.sin(wd * T)));
        }
    };

    IslandView(Context c, IslandService s) {
        super(c); this.s = s;
        line.setStyle(Paint.Style.STROKE); line.setStrokeWidth(dp(1));
    }

    float dp(float v) { return TypedValue.applyDimension(TypedValue.COMPLEX_UNIT_DIP, v, getResources().getDisplayMetrics()); }
    float sp(float v) { return TypedValue.applyDimension(TypedValue.COMPLEX_UNIT_SP, v, getResources().getDisplayMetrics()); }

    void setCamera(Rect r) { camCx = r.exactCenterX(); camCy = r.exactCenterY(); camR = Math.min(r.width(), r.height()) / 2f; }
    void setLive(boolean l) { live = l; if (l) invalidate(); }
    boolean liquid;
    void setStyle(String st) {
        liquid = "liquid".equals(st); glass = liquid || "glass".equals(st);
        if (glass) makeBlur();
        try { if (blur != null) mBlurR.invoke(blur, Math.round(dp(liquid ? 6 : 18))); } catch (Throwable t) { }
        invalidate();
    }
    void setArt(Bitmap b) {
        art = b; artSh = null;
        try { if (b != null) { artSh = new BitmapShader(b, Shader.TileMode.CLAMP, Shader.TileMode.CLAMP);
            int c = Bitmap.createScaledBitmap(b, 1, 1, true).getPixel(0, 0);
            float[] hsv = new float[3]; Color.colorToHSV(c, hsv); hsv[1] = Math.min(1, hsv[1] * 1.3f + 0.15f); hsv[2] = Math.max(0.85f, hsv[2]);
            artColor = Color.HSVToColor(hsv); } else artColor = 0xFFFFFFFF; } catch (Throwable t) { artColor = 0xFFFFFFFF; }
        invalidate();
    }

    boolean regionOk; final android.graphics.Region touch = new android.graphics.Region();

    @Override protected void onAttachedToWindow() {
        super.onAttachedToWindow(); if (glass) makeBlur();
        try {
            getContext().getSystemService(WindowManager.class).addCrossWindowBlurEnabledListener(getContext().getMainExecutor(),
                new java.util.function.Consumer<Boolean>() { public void accept(Boolean on) {
                    if (!on) blur = null; else if (glass) makeBlur(); invalidate(); } });
        } catch (Throwable t) { }
        try {
            final Class<?> L = Class.forName("android.view.ViewTreeObserver$OnComputeInternalInsetsListener");
            Object px = java.lang.reflect.Proxy.newProxyInstance(L.getClassLoader(), new Class[]{L}, new java.lang.reflect.InvocationHandler() {
                public Object invoke(Object o, Method m, Object[] args) throws Throwable {
                    String n = m.getName();
                    if (n.equals("onComputeInternalInsets")) {
                        Object info = args[0];
                        info.getClass().getMethod("setTouchableInsets", int.class).invoke(info, 3 /* TOUCHABLE_INSETS_REGION */);
                        ((android.graphics.Region) info.getClass().getField("touchableRegion").get(info)).set(touch);
                        return null;
                    }
                    if (n.equals("hashCode")) return System.identityHashCode(o);
                    if (n.equals("equals")) return o == args[0];
                    if (n.equals("toString")) return "VayuIslandInsets";
                    return null;
                }
            });
            getViewTreeObserver().getClass().getMethod("addOnComputeInternalInsetsListener", L).invoke(getViewTreeObserver(), px);
            regionOk = true;
        } catch (Throwable t) { regionOk = false; android.util.Log.w("VayuIsland", "region", t); }
    }

    void setTouch() {
        if (state == IDLE || state < 0) touch.setEmpty();
        else { float cx = camCx - ox; touch.set(Math.round(cx - cur[0] / 2), Math.round(cur[3]), Math.round(cx + cur[0] / 2), Math.round(cur[3] + cur[1])); }
    }

    void makeBlur() {
        if (blur != null || !isAttachedToWindow()) return;
        try {
            WindowManager wm = getContext().getSystemService(WindowManager.class);
            if (!wm.isCrossWindowBlurEnabled()) { android.util.Log.w("VayuIsland", "blur antar-jendela mati di sistem"); return; }
            Object vri = View.class.getMethod("getViewRootImpl").invoke(this);
            Object d = vri.getClass().getMethod("createBackgroundBlurDrawable").invoke(vri);
            blur = (Drawable) d;
            mBlurR = d.getClass().getMethod("setBlurRadius", int.class);
            mCorner = d.getClass().getMethod("setCornerRadius", float.class);
            mColor = d.getClass().getMethod("setColor", int.class);
            mBlurR.invoke(d, Math.round(dp(liquid ? 6 : 18))); mColor.invoke(d, liquid ? 0x00000000 : 0x22000000);
            android.util.Log.i("VayuIsland", "blur aktif");
        } catch (Throwable t) { blur = null; android.util.Log.w("VayuIsland", "blur gagal", t); }
    }

    // ---------- geometri: {lebar, tinggi, radius, atas} ----------
    float hc() { return Math.max(2 * camR + dp(12), dp(34)); }
    float[] geo(int st) {
        float sw = s.screenW(), hc = hc(), top = Math.max(dp(5), camCy - hc / 2);
        float wc = Math.min(sw * 0.56f, dp(220)), wx = Math.min(sw - dp(28), dp(380));
        switch (st) {
            case MUSIC_C: case CHARGE: case NAV_C: return new float[]{wc, hc, hc / 2, top};
            case NAV_X: return new float[]{wx, hc + dp(s.live != null && s.live.pmax > 0 ? 66 : 54), dp(24), top};
            case NOTIF: return new float[]{wx, hc + dp(50), dp(24), top};
            case MUSIC_X: return new float[]{wx, hc + dp(118), dp(30), top};
            default: return new float[]{2 * camR, 2 * camR, camR, camCy - camR};
        }
    }

    void go(int st, boolean hide) {
        if (st == state) { if (live && st != IDLE) invalidate(); return; }
        prevState = state < 0 ? IDLE : state; state = st;
        if (anim != null) anim.cancel();
        if (prevState == IDLE && (anim == null || !anim.isRunning())) cur = geo(IDLE);
        from = cur.clone(); to = geo(st);
        ox = s.winX();
        if (!regionOk) s.setTouchable(st != IDLE);
        if (st != IDLE && prevState == IDLE) performHapticFeedback(HapticFeedbackConstants.CLOCK_TICK);
        p = 0;
        anim = ValueAnimator.ofFloat(0, 1);
        anim.setDuration(st == IDLE ? 420 : 560); anim.setInterpolator(SPRING);
        anim.addUpdateListener(new ValueAnimator.AnimatorUpdateListener() {
            public void onAnimationUpdate(ValueAnimator a) {
                p = a.getAnimatedFraction(); float e = (Float) a.getAnimatedValue();
                for (int i = 0; i < 4; i++) cur[i] = from[i] + (to[i] - from[i]) * e;
                setTouch(); invalidate();
            }
        });
        anim.addListener(new android.animation.AnimatorListenerAdapter() {
            boolean cancel;
            @Override public void onAnimationCancel(android.animation.Animator a) { cancel = true; }
            @Override public void onAnimationEnd(android.animation.Animator a) {
                if (cancel) return; p = 1; cur = to.clone();
                setTouch(); invalidate();
            }
        });
        anim.start();
    }

    // ---------- gambar ----------
    @Override protected void onDraw(Canvas c) {
        if (state < 0 || (state == IDLE && p >= 1)) return; // diam: tidak menggambar apa pun (permukaan tetap hidup, tanpa jeda saat muncul)
        float cx = camCx - ox, w = cur[0], h = cur[1], r = cur[2], top = cur[3];
        rf.set(cx - w / 2, top, cx + w / 2, top + h);
        float pa = 1;
        if (state == IDLE) pa = 1 - p; else if (prevState == IDLE) pa = Math.min(1, p * 5);
        if (liquid && blur != null) {
            // bayangan halus di bawah pil (mengambang)
            fill.setColor(Color.argb(Math.round(1 * pa), 0, 0, 0)); fill.setShadowLayer(dp(10), 0, dp(3), Color.argb(Math.round(46 * pa), 0, 0, 0));
            c.drawRoundRect(rf, r, r, fill); fill.clearShadowLayer();
            try { blur.setBounds(Math.round(rf.left), Math.round(rf.top), Math.round(rf.right), Math.round(rf.bottom)); mCorner.invoke(blur, r); blur.setAlpha(Math.round(255 * pa)); blur.draw(c); } catch (Throwable t) { }
            c.save(); path.reset(); path.addRoundRect(rf, r, r, Path.Direction.CW); c.clipPath(path);
            fill.setShader(null); fill.setColor(Color.argb(Math.round(36 * pa), 255, 255, 255)); c.drawRect(rf, fill);
            float gh = Math.min(rf.height() * 0.5f, dp(16));
            fill.setShader(new android.graphics.LinearGradient(0, rf.top, 0, rf.top + gh, Color.argb(Math.round(175 * pa), 255, 255, 255), 0x00FFFFFF, Shader.TileMode.CLAMP));
            c.drawRect(rf.left, rf.top, rf.right, rf.top + gh, fill);
            fill.setShader(new android.graphics.LinearGradient(rf.left, 0, rf.left + dp(12), 0, Color.argb(Math.round(70 * pa), 255, 255, 255), 0x00FFFFFF, Shader.TileMode.CLAMP));
            c.drawRect(rf.left, rf.top, rf.left + dp(12), rf.bottom, fill);
            fill.setShader(new android.graphics.LinearGradient(0, rf.bottom - dp(14), 0, rf.bottom, 0x00000000, Color.argb(Math.round(62 * pa), 0, 0, 0), Shader.TileMode.CLAMP));
            c.drawRect(rf.left, rf.bottom - dp(14), rf.right, rf.bottom, fill);
            fill.setShader(new android.graphics.RadialGradient(rf.centerX(), rf.centerY(), Math.max(rf.width(), rf.height()) * 0.6f,
                    0x00FFFFFF, Color.argb(Math.round(50 * pa), 255, 255, 255), Shader.TileMode.CLAMP));
            c.drawRect(rf, fill); fill.setShader(null);
            c.restore();
        } else if (glass && blur != null) {
            try { blur.setBounds(Math.round(rf.left), Math.round(rf.top), Math.round(rf.right), Math.round(rf.bottom)); mCorner.invoke(blur, r); blur.setAlpha(Math.round(255 * pa)); blur.draw(c); } catch (Throwable t) { }
            fill.setColor(Color.argb(Math.round(46 * pa), 255, 255, 255)); c.drawRoundRect(rf, r, r, fill);
            line.setColor(Color.argb(Math.round(110 * pa), 255, 255, 255)); c.drawRoundRect(rf, r, r, line);
        } else {
            fill.setColor(glass ? Color.argb(Math.round(225 * pa), 28, 28, 30) : Color.argb(Math.round(255 * pa), 0, 0, 0));
            c.drawRoundRect(rf, r, r, fill);
            if (glass && !liquid) { line.setColor(Color.argb(Math.round(70 * pa), 255, 255, 255)); c.drawRoundRect(rf, r, r, line); }
        }
        c.save(); c.clipRect(rf);
        float oldA = Math.max(0, 1 - p * 4), newA = Math.max(0, Math.min(1, (p - 0.28f) / 0.4f));
        if (oldA > 0 && prevState != state) content(c, prevState, oldA);
        if (newA > 0) content(c, state, newA);
        c.restore();
        boolean wave = live && s.mPlaying && (state == MUSIC_C || state == MUSIC_X);
        if (wave && (anim == null || !anim.isRunning())) postInvalidateDelayed(state == MUSIC_X ? 33 : 50);
    }

    int a(int col, float al) { return Color.argb(Math.round(Color.alpha(col) * al), Color.red(col), Color.green(col), Color.blue(col)); }

    void content(Canvas c, int st, float al) {
        float L = rf.left, R = rf.right, top = rf.top, hc = hc();
        int fg = 0xFFFFFFFF, sub = glass ? 0xD9FFFFFF : 0xFFA8A8A8;
        tp.setShadowLayer(glass ? dp(2) : 0, 0, dp(0.5f), 0x66000000);
        switch (st) {
            case MUSIC_C: {
                float sz = hc - dp(12), y = top + (hc - sz) / 2;
                drawArt(c, L + dp(9), y, sz, dp(6), al);
                wave(c, R - dp(16), top + hc / 2, dp(15), al);
                break;
            }
            case CHARGE: {
                bolt(c, L + dp(14), top + hc / 2, dp(16), a(0xFF5DCAA5, al));
                tp.setColor(a(0xFF5DCAA5, al)); tp.setTextSize(sp(14)); tp.setTypeface(Typeface.create("sans-serif-medium", Typeface.NORMAL));
                String t = s.chLevel + "%"; c.drawText(t, R - dp(14) - tp.measureText(t), top + hc / 2 + sp(5), tp);
                break;
            }
            case NAV_C: {
                Live l = s.live; if (l == null) break;
                float sz = hc - dp(12), y = top + (hc - sz) / 2;
                icon(c, l.icon, L + dp(10), y, sz, al, !l.iconMono && !l.nav);
                if (l.pmax > 0) ring(c, L + dp(10) + sz / 2, top + hc / 2, sz / 2 + dp(2.5f), l.prog / (float) l.pmax, al);
                String t = liveShort(l); int col = liveColor(l);
                tp.setTypeface(Typeface.create("sans-serif-medium", Typeface.NORMAL)); tp.setTextSize(sp(14)); tp.setColor(a(col, al));
                t = TextUtils.ellipsize(t, tp, (R - L) * 0.42f, TextUtils.TruncateAt.END).toString();
                c.drawText(t, R - dp(14) - tp.measureText(t), top + hc / 2 + sp(5), tp);
                if (l.chrono) tick();
                break;
            }
            case NAV_X: {
                Live l = s.live; if (l == null) break;
                float cy = (rf.top + rf.bottom) / 2 + dp(2) - (l.pmax > 0 ? dp(6) : 0), isz = dp(42), ix = L + dp(16);
                icon(c, l.icon, ix, cy - isz / 2, isz, al, !l.iconMono && !l.nav);
                float tx = ix + isz + dp(14), right = R - dp(20);
                if (l.chrono) {
                    tp.setTypeface(Typeface.create("sans-serif-medium", Typeface.NORMAL)); tp.setTextSize(sp(17)); tp.setColor(a(liveColor(l), al));
                    String ct = clock(l); float cw = tp.measureText(ct); c.drawText(ct, right - cw, cy + sp(6), tp); right -= cw + dp(12); tick();
                }
                float mw = right - tx;
                tp.setTypeface(Typeface.create("sans-serif-medium", Typeface.NORMAL)); tp.setTextSize(sp(l.nav ? 19 : 15)); tp.setColor(a(fg, al));
                c.drawText(TextUtils.ellipsize(l.title, tp, mw, TextUtils.TruncateAt.END).toString(), tx, cy - dp(2), tp);
                tp.setTypeface(Typeface.DEFAULT); tp.setTextSize(sp(13)); tp.setColor(a(sub, al));
                c.drawText(TextUtils.ellipsize(l.text, tp, mw, TextUtils.TruncateAt.END).toString(), tx, cy + sp(16), tp);
                if (l.pmax > 0) {
                    float py = rf.bottom - dp(14), pl = L + dp(18), pr = R - dp(18);
                    ip.setColor(a(0x4DFFFFFF, al)); rf2.set(pl, py, pr, py + dp(4)); c.drawRoundRect(rf2, dp(2), dp(2), ip);
                    ip.setColor(a(0xFFFFFFFF, al)); rf2.set(pl, py, pl + (pr - pl) * Math.min(1f, l.prog / (float) l.pmax), py + dp(4)); c.drawRoundRect(rf2, dp(2), dp(2), ip);
                }
                break;
            }
            case NOTIF: {
                float cy = (rf.top + rf.bottom) / 2 + dp(2), isz = dp(40);
                float ix = L + dp(16);
                if (s.nIcon != null) {
                    c.save(); path.reset(); path.addCircle(ix + isz / 2, cy, isz / 2, Path.Direction.CW); c.clipPath(path);
                    s.nIcon.setBounds(Math.round(ix), Math.round(cy - isz / 2), Math.round(ix + isz), Math.round(cy + isz / 2));
                    s.nIcon.setAlpha(Math.round(255 * al)); s.nIcon.draw(c); c.restore();
                }
                float tx = ix + isz + dp(12), mw = R - dp(20) - tx;
                tp.setTypeface(Typeface.create("sans-serif-medium", Typeface.NORMAL)); tp.setTextSize(sp(14)); tp.setColor(a(fg, al));
                c.drawText(TextUtils.ellipsize(s.nTitle == null ? "" : s.nTitle, tp, mw, TextUtils.TruncateAt.END).toString(), tx, cy - dp(3), tp);
                tp.setTypeface(Typeface.DEFAULT); tp.setTextSize(sp(13)); tp.setColor(a(sub, al));
                c.drawText(TextUtils.ellipsize(s.nText == null ? "" : s.nText, tp, mw, TextUtils.TruncateAt.END).toString(), tx, cy + sp(14), tp);
                break;
            }
            case MUSIC_X: {
                float ct = top + hc - dp(2), asz = dp(52);
                drawArt(c, L + dp(18), ct, asz, dp(12), al);
                float tx = L + dp(18) + asz + dp(12), mw = R - dp(56) - tx;
                tp.setTypeface(Typeface.create("sans-serif-medium", Typeface.NORMAL)); tp.setTextSize(sp(15)); tp.setColor(a(fg, al));
                c.drawText(TextUtils.ellipsize(s.mTitle, tp, mw, TextUtils.TruncateAt.END).toString(), tx, ct + dp(22), tp);
                tp.setTypeface(Typeface.DEFAULT); tp.setTextSize(sp(13)); tp.setColor(a(sub, al));
                c.drawText(TextUtils.ellipsize(s.mArtist, tp, mw, TextUtils.TruncateAt.END).toString(), tx, ct + dp(42), tp);
                wave(c, R - dp(22), ct + asz / 2, dp(18), al);
                float py = ct + asz + dp(16), pl = L + dp(20), pr = R - dp(20);
                ip.setColor(a(0x4DFFFFFF, al)); rf2.set(pl, py, pr, py + dp(4)); c.drawRoundRect(rf2, dp(2), dp(2), ip);
                float f = s.mDur > 0 ? Math.max(0, Math.min(1, s.pos() / (float) s.mDur)) : 0;
                ip.setColor(a(0xFFFFFFFF, al)); rf2.set(pl, py, pl + (pr - pl) * f, py + dp(4)); c.drawRoundRect(rf2, dp(2), dp(2), ip);
                float by = py + dp(34), cx = (L + R) / 2, bs = dp(24);
                rPrev.set(cx - dp(76) - bs, by - bs, cx - dp(76) + bs, by + bs);
                rPlay.set(cx - bs, by - bs, cx + bs, by + bs);
                rNext.set(cx + dp(76) - bs, by - bs, cx + dp(76) + bs, by + bs);
                int ic = a(0xFFFFFFFF, al);
                skip(c, rPrev.centerX(), by, dp(11), true, ic);
                if (s.mPlaying) { ip.setColor(ic); rf2.set(cx - dp(9), by - dp(11), cx - dp(3), by + dp(11)); c.drawRoundRect(rf2, dp(1.5f), dp(1.5f), ip);
                    rf2.set(cx + dp(3), by - dp(11), cx + dp(9), by + dp(11)); c.drawRoundRect(rf2, dp(1.5f), dp(1.5f), ip); }
                else tri(c, cx - dp(7), by, dp(20), dp(24), ic);
                skip(c, rNext.centerX(), by, dp(11), false, ic);
                break;
            }
        }
    }
    final RectF rf2 = new RectF();

    void tick() { long now = System.currentTimeMillis(); postInvalidateDelayed(1000 - now % 1000 + 5); }

    static String clock(Live l) {
        long ms = l.countdown ? l.when - System.currentTimeMillis() : System.currentTimeMillis() - l.when;
        long sec = Math.max(0, ms / 1000), h = sec / 3600, m = (sec / 60) % 60, s2 = sec % 60;
        return h > 0 ? String.format(java.util.Locale.US, "%d:%02d:%02d", h, m, s2) : String.format(java.util.Locale.US, "%d:%02d", m, s2);
    }
    static String liveShort(Live l) {
        if (l.chrono) return clock(l);
        if (l.pmax > 0) return Math.round(100f * l.prog / l.pmax) + "%";
        return l.title;
    }
    static int liveColor(Live l) {
        if (android.app.Notification.CATEGORY_CALL.equals(l.cat)) return 0xFF5DCAA5;
        if (l.nav) return 0xFF5DCAA5;
        if (l.chrono) return 0xFFEF9F27;
        return 0xFFFFFFFF;
    }
    void ring(Canvas c, float cx, float cy, float rad, float f, float al) {
        line.setStrokeWidth(dp(2)); line.setColor(a(0x40FFFFFF, al)); c.drawCircle(cx, cy, rad, line);
        line.setColor(a(0xFFFFFFFF, al)); rf2.set(cx - rad, cy - rad, cx + rad, cy + rad);
        line.setStrokeCap(Paint.Cap.ROUND); c.drawArc(rf2, -90, 360 * Math.max(0, Math.min(1, f)), false, line);
        line.setStrokeCap(Paint.Cap.BUTT); line.setStrokeWidth(dp(1));
    }

    void icon(Canvas c, Drawable d, float x, float y, float sz, float al, boolean round) {
        if (d == null) return;
        c.save();
        if (round) { path.reset(); path.addCircle(x + sz / 2, y + sz / 2, sz / 2, Path.Direction.CW); c.clipPath(path); }
        d.setBounds(Math.round(x), Math.round(y), Math.round(x + sz), Math.round(y + sz)); d.setAlpha(Math.round(255 * al)); d.draw(c);
        c.restore();
    }

    void drawArt(Canvas c, float x, float y, float sz, float rad, float al) {
        rf2.set(x, y, x + sz, y + sz);
        if (artSh != null) {
            Matrix m = new Matrix(); float sc = sz / Math.min(art.getWidth(), art.getHeight());
            m.setScale(sc, sc); m.postTranslate(x - (art.getWidth() * sc - sz) / 2, y - (art.getHeight() * sc - sz) / 2);
            artSh.setLocalMatrix(m); ip.setShader(artSh); ip.setAlpha(Math.round(255 * al)); c.drawRoundRect(rf2, rad, rad, ip); ip.setShader(null);
        } else { ip.setColor(a(0x55FFFFFF, al)); c.drawRoundRect(rf2, rad, rad, ip); }
    }

    void wave(Canvas c, float right, float cy, float hmax, float al) {
        float bw = dp(3), gap = dp(2.5f); long t = SystemClock.uptimeMillis();
        ip.setColor(a(artColor, al));
        for (int i = 0; i < 4; i++) {
            float hh = s.mPlaying ? (0.3f + 0.7f * (0.5f + 0.5f * (float) Math.sin(t / 140.0 + i * 1.3))) * hmax : hmax * 0.25f;
            float x = right - (4 - i) * (bw + gap);
            rf2.set(x, cy - hh / 2, x + bw, cy + hh / 2); c.drawRoundRect(rf2, bw / 2, bw / 2, ip);
        }
    }

    void tri(Canvas c, float x, float cy, float w, float h, int col) {
        path.reset(); path.moveTo(x, cy - h / 2); path.lineTo(x + w, cy); path.lineTo(x, cy + h / 2); path.close();
        ip.setColor(col); c.drawPath(path, ip);
    }
    void skip(Canvas c, float cx, float cy, float s2, boolean back, int col) {
        path.reset(); ip.setColor(col);
        if (back) { path.moveTo(cx + s2 * 0.8f, cy - s2); path.lineTo(cx - s2 * 0.4f, cy); path.lineTo(cx + s2 * 0.8f, cy + s2); path.close();
            c.drawPath(path, ip); rf2.set(cx - s2 * 0.8f, cy - s2, cx - s2 * 0.45f, cy + s2); c.drawRect(rf2, ip); }
        else { path.moveTo(cx - s2 * 0.8f, cy - s2); path.lineTo(cx + s2 * 0.4f, cy); path.lineTo(cx - s2 * 0.8f, cy + s2); path.close();
            c.drawPath(path, ip); rf2.set(cx + s2 * 0.45f, cy - s2, cx + s2 * 0.8f, cy + s2); c.drawRect(rf2, ip); }
    }
    void bolt(Canvas c, float x, float cy, float hh, int col) {
        float w = hh * 0.62f; path.reset();
        path.moveTo(x + w * 0.6f, cy - hh / 2); path.lineTo(x, cy + hh * 0.08f); path.lineTo(x + w * 0.45f, cy + hh * 0.08f);
        path.lineTo(x + w * 0.35f, cy + hh / 2); path.lineTo(x + w, cy - hh * 0.1f); path.lineTo(x + w * 0.55f, cy - hh * 0.1f); path.close();
        ip.setColor(col); c.drawPath(path, ip);
    }

    // ---------- sentuhan ----------
    float dx0, dy0; boolean longed;
    final Runnable longPress = new Runnable() { public void run() {
        if (state == MUSIC_C || state == NAV_C) { longed = true; performHapticFeedback(HapticFeedbackConstants.LONG_PRESS); s.setExpanded(true); } } };

    @Override public boolean onTouchEvent(MotionEvent e) {
        float cx = camCx - ox;
        RectF hit = new RectF(cx - cur[0] / 2, cur[3], cx + cur[0] / 2, cur[3] + cur[1]);
        switch (e.getActionMasked()) {
            case MotionEvent.ACTION_DOWN:
                if (!hit.contains(e.getX(), e.getY()) || state == IDLE) return false;
                dx0 = e.getX(); dy0 = e.getY(); longed = false; postDelayed(longPress, 420); return true;
            case MotionEvent.ACTION_MOVE:
                if (Math.abs(e.getY() - dy0) > dp(10) || Math.abs(e.getX() - dx0) > dp(10)) removeCallbacks(longPress);
                return true;
            case MotionEvent.ACTION_UP:
                removeCallbacks(longPress);
                if (longed) return true;
                float dy = e.getY() - dy0;
                if (dy < -dp(24)) { if (state == NOTIF) s.dismissNotif(); else if (state == MUSIC_X || state == NAV_X) s.setExpanded(false); return true; }
                float x = e.getX(), y = e.getY();
                if (state == MUSIC_C || state == NAV_C) s.setExpanded(true);
                else if (state == NAV_X) s.openNav();
                else if (state == MUSIC_X) {
                    if (rPlay.contains(x, y)) { s.playPause(); s.setExpanded(true); }
                    else if (rPrev.contains(x, y)) { s.prev(); s.setExpanded(true); }
                    else if (rNext.contains(x, y)) { s.next(); s.setExpanded(true); }
                    else if (y < cur[3] + hc() + dp(56)) { s.setExpanded(false); s.openMusic(); }
                    else s.setExpanded(false);
                } else if (state == NOTIF) s.openNotif();
                else if (state == CHARGE) { s.chUntil = 0; s.update(); }
                performClick(); return true;
            case MotionEvent.ACTION_CANCEL: removeCallbacks(longPress); return true;
        }
        return false;
    }
    @Override public boolean performClick() { super.performClick(); return true; }
}
