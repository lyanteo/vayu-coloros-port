#!/sbin/sh
# One UI 8 vayu - patch 6.41: Kamera MIUI tanpa deteksi lensa kotor (video tidak FC).
#  - MiuiCamera.apk: MiCameraCompatBaseImpl.applyAsdDirtyEnable/applyLensDirtyDetect langsung return
#    -> vendor tag dirtyEnable/lensDirtyDetect tidak pernah dikirim -> libcamera_dirty.so (crash) tidak jalan.
#    APK ditandatangani ulang (kunci vayu). Data kamera direset sekali.
#  - membatalkan percobaan 6.40 (bind-mount libcamera_dirty) kalau masih terpasang.
OUTFD="/proc/self/fd/$2"; ZIP="$3"
ui_print() { echo "ui_print $1" >> "$OUTFD"; echo "ui_print" >> "$OUTFD"; }
abort() { ui_print "GAGAL: $1"; cd /; umount /tmp/p641s 2>/dev/null; umount /tmp/p641p 2>/dev/null; exit 1; }
ui_print "One UI 8 vayu - patch 6.41: kamera tanpa deteksi lensa kotor"
for m in /system_root /system /mnt/system /product; do umount $m 2>/dev/null; done
B=/dev/block/mapper/system; [ -e $B ] || B=/dev/block/bootdevice/by-name/system
P=/dev/block/mapper/product; [ -e $P ] || P=/dev/block/bootdevice/by-name/product
blockdev --setrw $B 2>/dev/null; blockdev --setrw $P 2>/dev/null
M=/tmp/p641s; N=/tmp/p641p; mkdir -p $M $N
mount -t ext4 -o rw $B $M || abort "gagal mount system (rw)"
mount -t ext4 -o rw $P $N || abort "gagal mount product (rw)"
S=$M/system; [ -d $S/apex ] || S=$M
grep -q 'ro.build.version.oneui' $S/build.prop 2>/dev/null || abort "ini bukan system One UI port"
rm -f $S/etc/init/vayu_camfix.rc $S/etc/vayu_kosong
if [ -f $S/priv-app/MiuiCamera/MiuiCamera.apk ]; then D=$S/priv-app/MiuiCamera
elif [ -f $N/priv-app/MiuiCamera/MiuiCamera.apk ]; then D=$N/priv-app/MiuiCamera
else abort "Kamera MIUI belum terpasang (flash dulu OneUI8_vayu_kamera_MIUI_Leica.zip)"; fi
rm -f $D/MiuiCamera.apk; rm -rf $D/oat
cd / && unzip -o "$ZIP" 'vayu/MiuiCamera.apk' -d /tmp/p641x >/dev/null 2>&1 || abort "gagal membuka zip"
mv -f /tmp/p641x/vayu/MiuiCamera.apk $D/MiuiCamera.apk 2>/dev/null || cp -f /tmp/p641x/vayu/MiuiCamera.apk $D/MiuiCamera.apk || abort "salin APK gagal"
rm -rf /tmp/p641x
chmod 0644 $D/MiuiCamera.apk; chown 0:0 $D/MiuiCamera.apk; chcon u:object_r:system_file:s0 $D/MiuiCamera.apk
ui_print "  + $D/MiuiCamera.apk (tanpa deteksi lensa kotor)"
sync; umount $M; umount $N
MI=/dev/block/bootdevice/by-name/misc
[ -e $MI ] && dd if=/dev/zero of=$MI bs=832 count=1 conv=notrunc 2>/dev/null
ui_print "Selesai. Reboot System."
exit 0
