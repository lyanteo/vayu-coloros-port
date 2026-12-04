package com.vayu.island;

import android.app.Notification;
import android.app.NotificationManager;
import android.graphics.drawable.Drawable;
import android.graphics.drawable.Icon;
import android.os.Bundle;
import android.service.notification.NotificationListenerService;
import android.service.notification.StatusBarNotification;
import android.util.Log;

import java.util.HashSet;

/** Pembaca notifikasi untuk vayu Island (proses :island). */
public class IslandNotif extends NotificationListenerService {
    private final HashSet<String> seen = new HashSet<>();
    static final java.util.Set<String> NAV = new HashSet<>(java.util.Arrays.asList(
        "com.google.android.apps.maps", "com.waze", "com.huawei.maps.app", "com.here.app.maps", "com.sygic.aura",
        "net.osmand", "net.osmand.plus", "app.organicmaps", "ru.yandex.yandexnavi", "ru.yandex.yandexmaps",
        "com.generalmagic.magicearth", "com.mapfactor.navigator", "cz.seznam.mapy", "com.tomtom.gplay.navapp",
        "com.google.android.apps.mapslite", "com.mapswithme.maps.pro", "com.autonavi.minimap", "com.baidu.BaiduMap"));

    static final java.util.Set<String> LIVE_PKGS = new HashSet<>(java.util.Arrays.asList(
        "com.gojek.app", "com.gojek.driver.bike", "com.grabtaxi.passenger", "com.shopee.id", "com.shopeepay.id",
        "com.taxsee.taxsee", "sinet.startup.inDriver", "com.tokopedia.tkpd", "com.ubercab", "com.ubercab.eats",
        "com.global.foodpanda.android", "hk.easyvan.app.client", "com.traveloka.android", "com.maxim.app"));

    static boolean isNav(StatusBarNotification sbn) {
        Notification n = sbn.getNotification();
        return Notification.CATEGORY_NAVIGATION.equals(n.category) || (sbn.isOngoing() && NAV.contains(sbn.getPackageName()));
    }

    @Override public void onNotificationPosted(StatusBarNotification sbn, RankingMap rm) {
        try {
            IslandService s = IslandService.inst;
            if (s == null || sbn == null) return;
            Notification n = sbn.getNotification();
            String pkg = sbn.getPackageName();
            if (pkg.equals(getPackageName()) || pkg.equals("android")) return;
            if (live(sbn)) { s.updateLive(makeLive(sbn)); return; }
            s.liveGone(sbn.getKey()); // dulu live, sekarang sudah selesai
            if (pkg.equals("com.android.systemui")) return;
            if (sbn.isOngoing() || (n.flags & Notification.FLAG_GROUP_SUMMARY) != 0) return;
            boolean once = (n.flags & Notification.FLAG_ONLY_ALERT_ONCE) != 0;
            if (once && seen.contains(sbn.getKey())) return;
            seen.add(sbn.getKey()); if (seen.size() > 300) seen.clear();
            if (rm != null) {
                Ranking r = new Ranking();
                if (rm.getRanking(sbn.getKey(), r)) {
                    if (r.getImportance() < NotificationManager.IMPORTANCE_HIGH) return;
                    if (!r.matchesInterruptionFilter() || r.isSuspended()) return;
                }
            }
            Bundle e = n.extras;
            CharSequence title = e.getCharSequence(Notification.EXTRA_TITLE);
            CharSequence text = e.getCharSequence(Notification.EXTRA_TEXT);
            if (title == null && text == null) return;
            Drawable icon = null;
            try { Icon li = n.getLargeIcon(); if (li != null) icon = li.loadDrawable(this); } catch (Throwable t) { }
            if (icon == null) try { icon = getPackageManager().getApplicationIcon(pkg); } catch (Throwable t) { }
            s.showNotif(title == null ? "" : title.toString(), text == null ? "" : text.toString(), icon, n.contentIntent, sbn.getKey());
        } catch (Throwable t) {
            Log.w("VayuIsland", "notif", t);
        }
    }

    static boolean live(StatusBarNotification sbn) {
        Notification n = sbn.getNotification();
        if ((n.flags & Notification.FLAG_GROUP_SUMMARY) != 0) return false;
        Bundle e = n.extras;
        if (e.containsKey(Notification.EXTRA_MEDIA_SESSION)) return false; // musik diurus MediaSession
        if (isNav(sbn)) return true;
        if (!sbn.isOngoing()) return false;
        String c = n.category;
        boolean chrono = e.getBoolean(Notification.EXTRA_SHOW_CHRONOMETER);
        boolean prog = e.getInt(Notification.EXTRA_PROGRESS_MAX, 0) > 0 && !e.getBoolean(Notification.EXTRA_PROGRESS_INDETERMINATE);
        boolean promoted = (n.flags & 0x00040000) != 0 || e.getBoolean("android.requestPromotedOngoing");
        boolean cat = Notification.CATEGORY_CALL.equals(c) || Notification.CATEGORY_STOPWATCH.equals(c) || Notification.CATEGORY_PROGRESS.equals(c)
                || Notification.CATEGORY_WORKOUT.equals(c) || Notification.CATEGORY_LOCATION_SHARING.equals(c);
        if (e.getCharSequence(Notification.EXTRA_TITLE) == null && e.getCharSequence(Notification.EXTRA_TEXT) == null) return false;
        return chrono || prog || promoted || cat || LIVE_PKGS.contains(sbn.getPackageName());
    }

    Live makeLive(StatusBarNotification sbn) {
        Notification n = sbn.getNotification(); Bundle e = n.extras; Live l = new Live();
        l.key = sbn.getKey(); l.pkg = sbn.getPackageName(); l.cat = n.category; l.nav = isNav(sbn);
        CharSequence t = e.getCharSequence(Notification.EXTRA_TITLE), x = e.getCharSequence(Notification.EXTRA_TEXT);
        l.title = t == null ? "" : t.toString(); l.text = x == null ? "" : x.toString();
        l.pmax = e.getBoolean(Notification.EXTRA_PROGRESS_INDETERMINATE) ? 0 : e.getInt(Notification.EXTRA_PROGRESS_MAX, 0);
        l.prog = e.getInt(Notification.EXTRA_PROGRESS, 0);
        l.chrono = e.getBoolean(Notification.EXTRA_SHOW_CHRONOMETER); l.countdown = e.getBoolean(Notification.EXTRA_CHRONOMETER_COUNT_DOWN);
        l.when = n.when; l.intent = n.contentIntent;
        try { Icon li = n.getLargeIcon(); if (li != null) l.icon = li.loadDrawable(this); } catch (Throwable th) { }
        if (l.icon == null) try { l.icon = n.getSmallIcon().loadDrawable(createPackageContext(l.pkg, 0)).mutate(); l.icon.setTint(0xFFFFFFFF); l.iconMono = true; } catch (Throwable th) { }
        if (l.icon == null) try { l.icon = getPackageManager().getApplicationIcon(l.pkg); } catch (Throwable th) { }
        return l;
    }

    @Override public void onNotificationRemoved(StatusBarNotification sbn) {
        try { if (IslandService.inst != null && sbn != null) IslandService.inst.notifRemoved(sbn.getKey()); } catch (Throwable t) { }
    }
}
