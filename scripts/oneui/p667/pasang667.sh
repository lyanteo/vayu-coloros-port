#!/system/bin/sh
# Patch 6.67 (stabilitas): matikan SMD-daemon (smdexe, daemon modem Samsung) yang restart tiap 60 detik.
# Pasang: su --mount-master -c "sh /sdcard/Download/pasang667.sh"
# Batal:  su --mount-master -c "sh /sdcard/Download/pasang667.sh batal"
F=/system/etc/init/vayu_stabil2.rc
[ "$(id -u)" = 0 ] || { echo "harus root"; exit 1; }
rw() { mount -o rw,remount / 2>/dev/null || mount -o rw,remount /system 2>/dev/null; touch /system/etc/init/.t 2>/dev/null && rm -f /system/etc/init/.t; }
ro() { sync; mount -o ro,remount / 2>/dev/null || mount -o ro,remount /system 2>/dev/null; }
rw || { echo "GAGAL: system tidak bisa ditulis dari Termux"; exit 1; }
if [ "$1" = batal ]; then rm -f $F; ro; echo "Dibatalkan. Reboot."; exit 0; fi
[ -f $F ] && { ro; echo "6.67 sudah terpasang"; exit 1; }
cat > $F <<'RC'
# vayu 6.67: smdexe (daemon modem Samsung) menunggu modem Samsung 60 detik lalu exit 255,
# init menjalankan ulang terus. Modem vayu memakai RIL QTI -> dimatikan.
on property:init.svc.SMD-daemon=running
    stop SMD-daemon
RC
chmod 0644 $F; chown 0:0 $F; chcon u:object_r:system_file:s0 $F
ro; stop SMD-daemon
echo "OK: 6.67 terpasang (SMD-daemon dimatikan sekarang & tiap boot)."
