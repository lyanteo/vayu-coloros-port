package com.vayu.sehbt;

import android.os.Binder;
import android.os.IBinder;
import android.os.Looper;
import android.os.Parcel;
import android.util.Log;

import java.lang.reflect.Method;

/**
 * Layanan pengganti "vendor.samsung.hardware.bluetooth.ISehBluetooth/default" untuk port One UI vayu.
 *
 * BluetoothManagerService (APEX com.android.bt) memanggil ServiceManager.waitForService() untuk HAL
 * Samsung ini. Di vendor MIUI HAL-nya tidak ada, jadi pemanggilnya menunggu SELAMANYA dan proses
 * nyala/sambung Bluetooth macet lalu BT dimatikan. Layanan ini hanya mendaftar dengan nama itu dan
 * menjawab seperti "HAL tidak tersedia": String -> null, boolean -> false.
 *
 * Kode transaksi (dari ISehBluetooth$Stub$Proxy):
 *   1 writeFile(byte,String)  -> boolean
 *   2 readFile(byte)          -> String
 *   3 setProperty(byte,String)-> boolean
 *   4 getProperty(byte)       -> String
 *
 * Dijalankan init lewat app_process (lihat vayu_sehbt.rc).
 */
public final class Main {
    static final String TAG = "VayuSehBt";
    static final String NAME = "vendor.samsung.hardware.bluetooth.ISehBluetooth/default";
    static final String DESC = "vendor.samsung.hardware.bluetooth.ISehBluetooth";

    static final class Stub extends Binder {
        Stub() {
            attachInterface(null, DESC);
        }

        @Override
        protected boolean onTransact(int code, Parcel data, Parcel reply, int flags) {
            if (code == INTERFACE_TRANSACTION) {
                if (reply != null) reply.writeString(DESC);
                return true;
            }
            if (reply == null) return true;
            reply.writeNoException();
            switch (code) {
                case 1: // writeFile
                case 3: // setProperty
                    reply.writeInt(0); // false
                    break;
                case 2: // readFile
                case 4: // getProperty
                    reply.writeString(null);
                    break;
                case 0x00fffffe: // getInterfaceHash
                    reply.writeString("");
                    break;
                case 0x00ffffff: // getInterfaceVersion
                    reply.writeInt(1);
                    break;
                default:
                    break;
            }
            return true;
        }
    }

    public static void main(String[] args) throws Exception {
        Looper.prepareMainLooper();
        Stub stub = new Stub();
        Class<?> sm = Class.forName("android.os.ServiceManager");
        Method add = sm.getMethod("addService", String.class, IBinder.class);
        add.invoke(null, NAME, stub);
        Log.i(TAG, "terdaftar: " + NAME);
        Looper.loop();
    }
}
