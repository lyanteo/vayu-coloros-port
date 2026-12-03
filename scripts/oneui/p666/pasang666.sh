#!/system/bin/sh
# Patch 6.66 (stabilitas): matikan daemon heatmap Samsung (loop /efs). Lewat Termux.
# Pasang: su --mount-master -c "sh /sdcard/Download/pasang666.sh"
# Batal:  su --mount-master -c "sh /sdcard/Download/pasang666.sh batal"
F=/system/etc/init/vayu_stabil.rc
[ "$(id -u)" = 0 ] || { echo "harus root"; exit 1; }
rw() { mount -o rw,remount / 2>/dev/null || mount -o rw,remount /system 2>/dev/null; touch /system/etc/init/.t 2>/dev/null && rm -f /system/etc/init/.t; }
ro() { sync; mount -o ro,remount / 2>/dev/null || mount -o ro,remount /system 2>/dev/null; }
rw || { echo "GAGAL: system tidak bisa ditulis dari Termux"; exit 1; }
if [ "$1" = batal ]; then rm -f $F; ro; echo "Dibatalkan. Reboot."; exit 0; fi
[ -f $F ] && { ro; echo "6.66 sudah terpasang"; exit 1; }
cat > $F <<'RC'
# vayu 6.66: daemon diagnostik baterai Samsung "heatmap" butuh partisi /efs (tidak ada di vayu)
# -> gagal & mengulang ~2x/detik. Dimatikan setiap kali init menjalankannya.
on property:init.svc.heatmap=running
    stop heatmap
RC
chmod 0644 $F; chown 0:0 $F; chcon u:object_r:system_file:s0 $F
ro; stop heatmap
echo "OK: 6.66 terpasang (heatmap dimatikan sekarang & tiap boot)."
