package com.vayu.island;

import android.app.PendingIntent;
import android.graphics.drawable.Drawable;

/** Satu "live activity": navigasi, timer, progres, pesanan, dll. */
final class Live {
    String key, pkg, title = "", text = "", cat;
    Drawable icon; boolean iconMono;
    PendingIntent intent;
    int pmax, prog; boolean chrono, countdown, nav; long when, added;
}
