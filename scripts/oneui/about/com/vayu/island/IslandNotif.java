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
            if (pkg.equals(getPackageName()) || pkg.equals("android") || pkg.equals("com.android.systemui")) return;
            if (isNav(sbn) && (n.flags & Notification.FLAG_GROUP_SUMMARY) == 0) {
                Bundle e0 = n.extras;
                CharSequence t0 = e0.getCharSequence(Notification.EXTRA_TITLE), x0 = e0.getCharSequence(Notification.EXTRA_TEXT);
                Drawable ic = null;
                try { Icon li = n.getLargeIcon(); if (li != null) ic = li.loadDrawable(this); } catch (Throwable t) { }
                if (ic == null) try { ic = n.getSmallIcon().loadDrawable(createPackageContext(pkg, 0)); } catch (Throwable t) { }
                s.updateNav(t0 == null ? "" : t0.toString(), x0 == null ? "" : x0.toString(), ic, n.contentIntent, sbn.getKey());
                return;
            }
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

    @Override public void onNotificationRemoved(StatusBarNotification sbn) {
        try { if (IslandService.inst != null && sbn != null) IslandService.inst.notifRemoved(sbn.getKey()); } catch (Throwable t) { }
    }
}
