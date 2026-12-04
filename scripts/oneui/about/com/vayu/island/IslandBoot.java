package com.vayu.island;

import android.content.BroadcastReceiver;
import android.content.Context;
import android.content.Intent;

public class IslandBoot extends BroadcastReceiver {
    @Override public void onReceive(Context c, Intent i) {
        try { if (IslandService.enabled(c)) IslandService.start(c); } catch (Throwable t) { }
    }
}
