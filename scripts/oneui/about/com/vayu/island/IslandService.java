package com.vayu.island;

import android.app.NotificationManager;
import android.app.PendingIntent;
import android.app.Service;
import android.content.BroadcastReceiver;
import android.content.ComponentName;
import android.content.Context;
import android.content.Intent;
import android.content.IntentFilter;
import android.content.res.Configuration;
import android.database.ContentObserver;
import android.graphics.Bitmap;
import android.graphics.PixelFormat;
import android.graphics.Rect;
import android.graphics.drawable.Drawable;
import android.media.MediaMetadata;
import android.media.session.MediaController;
import android.media.session.MediaSessionManager;
import android.media.session.PlaybackState;
import android.os.BatteryManager;
import android.os.Handler;
import android.os.IBinder;
import android.os.Looper;
import android.provider.Settings;
import android.util.Log;
import android.view.DisplayCutout;
import android.view.Gravity;
import android.view.WindowInsets;
import android.view.WindowManager;
import android.view.WindowMetrics;

import java.util.List;

/** vayu Island: pil di sekitar kamera depan (notifikasi, musik, cas). Jalan di proses :island milik Settings. */
public class IslandService extends Service {
    static final String TAG = "VayuIsland";
    static final String K_ON = "vayu_island", K_STYLE = "vayu_island_style", K_HU = "heads_up_notifications_enabled", K_HU_PREV = "vayu_island_hu_prev";
    static IslandService inst;

    final Handler h = new Handler(Looper.getMainLooper());
    WindowManager wm; IslandView v; WindowManager.LayoutParams lp; boolean added;
    MediaSessionManager msm; MediaController mc; boolean screenOn = true;

    // --- status ---
    String mTitle = "", mArtist = ""; Bitmap mArt; boolean mPlaying; long mPausedAt; long mDur, mPos, mPosAt; float mSpeed = 1;
    String nTitle, nText, nKey; Drawable nIcon; PendingIntent nIntent; long nUntil;
    long chUntil; int chLevel;
    final java.util.LinkedHashMap<String, Live> lives = new java.util.LinkedHashMap<>(); Live live; long liveSeq;
    boolean expanded;

    public static boolean enabled(Context c) { return Settings.Global.getInt(c.getContentResolver(), K_ON, 0) == 1; }
    public static void start(Context c) { c.startService(new Intent().setComponent(new ComponentName(c, IslandService.class))); }
    public static void stop(Context c) { c.stopService(new Intent().setComponent(new ComponentName(c, IslandService.class))); }

    @Override public IBinder onBind(Intent i) { return null; }

    @Override public int onStartCommand(Intent i, int f, int id) {
        if (!enabled(this)) { stopSelf(); return START_NOT_STICKY; }
        return START_STICKY;
    }

    @Override public void onCreate() {
        super.onCreate();
        inst = this;
        try {
            wm = getSystemService(WindowManager.class);
            v = new IslandView(this, this);
            setupHeadsUp(true);
            grantListener(true);
            setupMedia();
            IntentFilter f = new IntentFilter();
            f.addAction(Intent.ACTION_POWER_CONNECTED); f.addAction(Intent.ACTION_SCREEN_OFF); f.addAction(Intent.ACTION_SCREEN_ON);
            registerReceiver(rx, f, Context.RECEIVER_EXPORTED);
            getContentResolver().registerContentObserver(Settings.Global.getUriFor(K_STYLE), false, obs);
            getContentResolver().registerContentObserver(Settings.Global.getUriFor(K_ON), false, obs);
            v.setStyle(Settings.Global.getString(getContentResolver(), K_STYLE));
            update();
        } catch (Throwable t) { Log.w(TAG, "create", t); }
    }

    @Override public void onDestroy() {
        inst = null;
        try { unregisterReceiver(rx); } catch (Throwable t) { }
        try { getContentResolver().unregisterContentObserver(obs); } catch (Throwable t) { }
        try { if (msm != null) msm.removeOnActiveSessionsChangedListener(sessL); } catch (Throwable t) { }
        try { if (mc != null) mc.unregisterCallback(mcb); } catch (Throwable t) { }
        try { if (added) wm.removeViewImmediate(v); } catch (Throwable t) { }
        added = false;
        if (!enabled(this)) { setupHeadsUp(false); grantListener(false); }
        h.removeCallbacksAndMessages(null);
        super.onDestroy();
    }

    final ContentObserver obs = new ContentObserver(h) {
        @Override public void onChange(boolean self) {
            if (!enabled(IslandService.this)) { stopSelf(); return; }
            v.setStyle(Settings.Global.getString(getContentResolver(), K_STYLE));
        }
    };

    final BroadcastReceiver rx = new BroadcastReceiver() {
        @Override public void onReceive(Context c, Intent i) {
            try {
                String a = i.getAction();
                if (Intent.ACTION_SCREEN_OFF.equals(a)) { screenOn = false; v.setLive(false); }
                else if (Intent.ACTION_SCREEN_ON.equals(a)) { screenOn = true; update(); }
                else if (Intent.ACTION_POWER_CONNECTED.equals(a)) {
                    BatteryManager bm = getSystemService(BatteryManager.class);
                    chLevel = bm.getIntProperty(BatteryManager.BATTERY_PROPERTY_CAPACITY);
                    chUntil = System.currentTimeMillis() + 3000; update(); h.postDelayed(upd, 3050);
                }
            } catch (Throwable t) { Log.w(TAG, "rx", t); }
        }
    };

    final Runnable upd = new Runnable() { public void run() { update(); } };

    void setupHeadsUp(boolean on) {
        try {
            android.content.ContentResolver cr = getContentResolver();
            if (on) {
                if (Settings.Global.getString(cr, K_HU_PREV) == null)
                    Settings.Global.putString(cr, K_HU_PREV, String.valueOf(Settings.Global.getInt(cr, K_HU, 1)));
                Settings.Global.putInt(cr, K_HU, 0);
            } else {
                String p = Settings.Global.getString(cr, K_HU_PREV);
                Settings.Global.putInt(cr, K_HU, p == null ? 1 : Integer.parseInt(p));
                Settings.Global.putString(cr, K_HU_PREV, null);
            }
        } catch (Throwable t) { Log.w(TAG, "headsup", t); }
    }

    void grantListener(boolean on) {
        ComponentName cn = new ComponentName(this, IslandNotif.class);
        NotificationManager nm = getSystemService(NotificationManager.class);
        try { NotificationManager.class.getMethod("setNotificationListenerAccessGranted", ComponentName.class, boolean.class, boolean.class).invoke(nm, cn, on, true); return; } catch (Throwable t) { }
        try { NotificationManager.class.getMethod("setNotificationListenerAccessGranted", ComponentName.class, boolean.class).invoke(nm, cn, on); } catch (Throwable t) { Log.w(TAG, "grant", t); }
    }

    // ---------------- media ----------------
    final MediaSessionManager.OnActiveSessionsChangedListener sessL = new MediaSessionManager.OnActiveSessionsChangedListener() {
        public void onActiveSessionsChanged(List<MediaController> l) { pick(l); }
    };
    void setupMedia() {
        try {
            msm = getSystemService(MediaSessionManager.class);
            msm.addOnActiveSessionsChangedListener(sessL, null, h);
            pick(msm.getActiveSessions(null));
        } catch (Throwable t) { Log.w(TAG, "media", t); }
    }
    void pick(List<MediaController> l) {
        try {
            MediaController best = null;
            if (l != null) for (MediaController c : l) {
                PlaybackState s = c.getPlaybackState();
                if (s != null && s.getState() == PlaybackState.STATE_PLAYING) { best = c; break; }
                if (best == null) best = c;
            }
            if (mc != null && best != null && mc.getSessionToken().equals(best.getSessionToken())) return;
            if (mc != null) mc.unregisterCallback(mcb);
            mc = best;
            if (mc != null) { mc.registerCallback(mcb, h); readMeta(mc.getMetadata()); readState(mc.getPlaybackState()); }
            else { mPlaying = false; mPausedAt = 0; }
            update();
        } catch (Throwable t) { Log.w(TAG, "pick", t); }
    }
    final MediaController.Callback mcb = new MediaController.Callback() {
        @Override public void onMetadataChanged(MediaMetadata m) { readMeta(m); update(); }
        @Override public void onPlaybackStateChanged(PlaybackState s) { readState(s); update(); }
        @Override public void onSessionDestroyed() { mc = null; mPlaying = false; mPausedAt = 0; update(); }
    };
    void readMeta(MediaMetadata m) {
        if (m == null) return;
        CharSequence t = m.getText(MediaMetadata.METADATA_KEY_TITLE), a = m.getText(MediaMetadata.METADATA_KEY_ARTIST);
        mTitle = t == null ? "" : t.toString(); mArtist = a == null ? "" : a.toString();
        Bitmap b = m.getBitmap(MediaMetadata.METADATA_KEY_ALBUM_ART);
        if (b == null) b = m.getBitmap(MediaMetadata.METADATA_KEY_ART);
        if (b == null) b = m.getBitmap(MediaMetadata.METADATA_KEY_DISPLAY_ICON);
        mArt = b; mDur = m.getLong(MediaMetadata.METADATA_KEY_DURATION);
        v.setArt(b);
    }
    void readState(PlaybackState s) {
        boolean was = mPlaying;
        mPlaying = s != null && s.getState() == PlaybackState.STATE_PLAYING;
        if (s != null) { mPos = s.getPosition(); mPosAt = s.getLastPositionUpdateTime(); mSpeed = s.getPlaybackSpeed(); }
        if (was && !mPlaying) { mPausedAt = System.currentTimeMillis(); h.postDelayed(upd, 8100); }
    }
    long pos() {
        if (!mPlaying) return mPos;
        return mPos + (long) ((android.os.SystemClock.elapsedRealtime() - mPosAt) * mSpeed);
    }
    boolean musicActive() { return mc != null && (mPlaying || (mPausedAt > 0 && System.currentTimeMillis() - mPausedAt < 8000)); }
    void playPause() { try { if (mPlaying) mc.getTransportControls().pause(); else mc.getTransportControls().play(); } catch (Throwable t) { } }
    void next() { try { mc.getTransportControls().skipToNext(); } catch (Throwable t) { } }
    void prev() { try { mc.getTransportControls().skipToPrevious(); } catch (Throwable t) { } }
    void openMusic() {
        try { PendingIntent pi = mc.getSessionActivity(); if (pi != null) pi.send(); } catch (Throwable t) { }
    }

    // ---------------- notifikasi ----------------
    void showNotif(final String title, final String text, final Drawable icon, final PendingIntent pi, final String key) {
        h.post(new Runnable() { public void run() {
            nTitle = title; nText = text; nIcon = icon; nIntent = pi; nKey = key;
            nUntil = System.currentTimeMillis() + 4000; update(); h.removeCallbacks(upd); h.postDelayed(upd, 4050);
        } });
    }
    void notifRemoved(final String key) { h.post(new Runnable() { public void run() {
        if (key.equals(nKey)) { nUntil = 0; }
        if (lives.remove(key) != null) pickLive();
        update(); } }); }
    void liveGone(final String key) { h.post(new Runnable() { public void run() { if (lives.remove(key) != null) { pickLive(); update(); } } }); }
    void updateLive(final Live l) {
        h.post(new Runnable() { public void run() {
            Live old = lives.get(l.key);
            l.added = old != null ? old.added : ++liveSeq;
            if (l.icon == null && old != null) l.icon = old.icon;
            lives.put(l.key, l);
            Live prev = live; pickLive();
            if (prev == null || !prev.key.equals(live.key)) expanded = false;
            update(); } });
    }
    void pickLive() { // navigasi diutamakan, lalu yang paling baru muncul
        Live best = null;
        for (Live x : lives.values()) if (best == null || (x.nav && !best.nav) || (x.nav == best.nav && x.added > best.added)) best = x;
        live = best;
    }
    void openNav() { try { if (live != null && live.intent != null) live.intent.send(); } catch (Throwable t) { } setExpanded(false); }
    void openNotif() { try { if (nIntent != null) nIntent.send(); } catch (Throwable t) { } nUntil = 0; update(); }
    void dismissNotif() { nUntil = 0; update(); }

    // ---------------- tampilan ----------------
    int state() {
        long now = System.currentTimeMillis();
        if (now < nUntil) return IslandView.NOTIF;
        if (now < chUntil) return IslandView.CHARGE;
        if (live != null) return expanded ? IslandView.NAV_X : IslandView.NAV_C;
        if (musicActive()) return expanded ? IslandView.MUSIC_X : IslandView.MUSIC_C;
        expanded = false;
        return IslandView.IDLE;
    }
    void setExpanded(boolean e) { expanded = e; update(); h.removeCallbacks(collapse); if (e) h.postDelayed(collapse, 6000); }
    final Runnable collapse = new Runnable() { public void run() { expanded = false; update(); } };

    void update() {
        try {
            if (!screenOn) return;
            Rect cam = camera();
            boolean show = cam != null && getResources().getConfiguration().orientation == Configuration.ORIENTATION_PORTRAIT;
            if (cam != null) v.setCamera(cam);
            if (!added && cam != null) {
                // jendela tetap: selebar layar (kalau area sentuh dinamis jalan) atau selebar pil terbesar, tidak pernah dipindah
                float d = getResources().getDisplayMetrics().density;
                int hgt = Math.round(cam.exactCenterY() + 190 * d);
                lp = new WindowManager.LayoutParams(WindowManager.LayoutParams.MATCH_PARENT, hgt, 2024 /* TYPE_NAVIGATION_BAR_PANEL */,
                        WindowManager.LayoutParams.FLAG_NOT_FOCUSABLE | WindowManager.LayoutParams.FLAG_LAYOUT_IN_SCREEN
                        | WindowManager.LayoutParams.FLAG_LAYOUT_NO_LIMITS | WindowManager.LayoutParams.FLAG_NOT_TOUCH_MODAL
                        | WindowManager.LayoutParams.FLAG_NOT_TOUCHABLE
                        | WindowManager.LayoutParams.FLAG_HARDWARE_ACCELERATED, PixelFormat.TRANSLUCENT);
                lp.gravity = Gravity.TOP | Gravity.LEFT; lp.x = 0; lp.y = 0;
                lp.layoutInDisplayCutoutMode = WindowManager.LayoutParams.LAYOUT_IN_DISPLAY_CUTOUT_MODE_ALWAYS;
                lp.setFitInsetsTypes(0);
                lp.setTitle("VayuIsland");
                lp.windowAnimations = 0;
                wm.addView(v, lp); added = true;
                h.post(new Runnable() { public void run() {
                    // area sentuh dinamis aktif -> jendela boleh menerima sentuhan (di luar pil tetap tembus)
                    if (v.regionOk) setTouchable(true);
                    else { int w = Math.round(Math.min(screenW() - 20 * getResources().getDisplayMetrics().density, 400 * getResources().getDisplayMetrics().density) + 8 * getResources().getDisplayMetrics().density);
                        lp.width = w; lp.x = Math.round(v.camCx - w / 2f); try { wm.updateViewLayout(v, lp); } catch (Throwable t) { } }
                    update(); } });
                return;
            }
            if (!added) return;
            int st = show ? state() : IslandView.IDLE;
            v.go(st, !show);
        } catch (Throwable t) { Log.w(TAG, "update", t); }
    }

    int winX() { return added ? lp.x : 0; }
    void setTouchable(boolean t) {
        try {
            if (!added) return;
            int f = t ? (lp.flags & ~WindowManager.LayoutParams.FLAG_NOT_TOUCHABLE) : (lp.flags | WindowManager.LayoutParams.FLAG_NOT_TOUCHABLE);
            if (f == lp.flags) return;
            lp.flags = f; wm.updateViewLayout(v, lp);
        } catch (Throwable e) { Log.w(TAG, "touch", e); }
    }

    Rect camera() {
        try {
            WindowMetrics m = wm.getCurrentWindowMetrics();
            DisplayCutout dc = m.getWindowInsets().getDisplayCutout();
            if (dc != null) {
                Rect r = dc.getBoundingRectTop();
                // bentuk lubang kamera yang asli (kotak area cutout biasanya jauh lebih besar)
                try {
                    android.graphics.Path cp = dc.getCutoutPath();
                    if (cp != null) {
                        android.graphics.RectF b = new android.graphics.RectF(); cp.computeBounds(b, true);
                        if (!b.isEmpty() && b.top < m.getBounds().height() / 4f && b.width() < m.getBounds().width() / 3f)
                            return new Rect(Math.round(b.left), Math.round(b.top), Math.round(b.right), Math.round(b.bottom));
                    }
                } catch (Throwable t) { }
                if (r != null && !r.isEmpty()) {
                    int d = Math.min(r.width(), r.height());
                    return new Rect(r.centerX() - d / 2, r.bottom - d, r.centerX() + d / 2, r.bottom);
                }
            }
            int sw = m.getBounds().width(); int d = Math.round(24 * getResources().getDisplayMetrics().density);
            return new Rect(sw / 2 - d / 2, d / 3, sw / 2 + d / 2, d / 3 + d);
        } catch (Throwable t) { return null; }
    }

    int screenW() { return wm.getCurrentWindowMetrics().getBounds().width(); }

    @Override public void onConfigurationChanged(Configuration c) { super.onConfigurationChanged(c); update(); }
}
