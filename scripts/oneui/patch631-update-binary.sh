#!/sbin/sh
# One UI 8 vayu - patch 6.31 INKREMENTAL. Syarat: patch 6.30 sudah terpasang.
#  - framework/services.jar: nilai lampu layar >255 (Samsung HBM, backlight s/d 1.9) dipotong ke 255.
#    Sebelumnya dikirim mentah ke HAL lampu MIUI -> dibaca sebagai warna gelap -> kedip / tetap redup.
#    (termasuk patch KnoxGuard + BrightnessAnim sebelumnya)
#  - priv-app/imsservice dinonaktifkan (apk -> .off): IMS Samsung butuh RIL Samsung, di vayu sambung-putus
#    tiap ~13 dtk dan mengganggu telepon/USSD. Telepon & SMS lewat jaringan biasa (CS).
OUTFD="/proc/self/fd/$2"; ZIP="$3"
ui_print() { echo "ui_print $1" >> "$OUTFD"; echo "ui_print" >> "$OUTFD"; }
abort() { ui_print "GAGAL: $1"; umount /tmp/p631s 2>/dev/null; exit 1; }
DEVNAME=$(getprop ro.product.device); [ -z "$DEVNAME" ] && DEVNAME=$(getprop ro.build.product)
case "$DEVNAME" in vayu|bhima) ;; *) abort "khusus POCO X3 Pro (vayu), terdeteksi: $DEVNAME";; esac
ui_print "One UI 8 vayu - patch 6.31 (inkremental): kecerahan + matikan VoLTE"
T=/tmp/p631; rm -rf $T; mkdir -p $T; cd $T || abort tmp
unzip -o "$ZIP" 'vayu/*' >/dev/null 2>&1 || abort "gagal membuka zip"
for m in /system_root /system /mnt/system; do umount $m 2>/dev/null; done
B=/dev/block/mapper/system; [ -e $B ] || B=/dev/block/bootdevice/by-name/system
[ -e $B ] || abort "partisi system tidak ditemukan"
blockdev --setrw $B 2>/dev/null
M=/tmp/p631s; mkdir -p $M; umount $M 2>/dev/null
mount -t ext4 -o rw $B $M || abort "gagal mount system (rw)"
S=$M/system; [ -d $S/apex ] || S=$M
grep -q 'ro.build.version.oneui' $S/build.prop 2>/dev/null || { umount $M; abort "ini bukan system One UI port"; }
[ -f $S/bin/vayu_livelog.sh ] || { umount $M; abort "patch 6.23 belum terpasang"; }
cp -f $T/vayu/services.jar $S/framework/services.jar || { umount $M; abort "salin services.jar gagal"; }
chmod 0644 $S/framework/services.jar; chown 0:0 $S/framework/services.jar; chcon u:object_r:system_file:s0 $S/framework/services.jar
rm -f $S/framework/oat/arm64/services.odex $S/framework/oat/arm64/services.vdex $S/framework/oat/arm64/services.art
ui_print "  + framework/services.jar (lampu layar maks 255)"
I=$S/priv-app/imsservice
if [ -f $I/imsservice.apk ]; then mv -f $I/imsservice.apk $I/imsservice.apk.off; ui_print "  - imsservice (VoLTE Samsung) dinonaktifkan"
else ui_print "  = imsservice sudah nonaktif"; fi
sync; cd /; umount $M; rm -rf $T
MI=/dev/block/bootdevice/by-name/misc
[ -e $MI ] && dd if=/dev/zero of=$MI bs=832 count=1 conv=notrunc 2>/dev/null
ui_print "Selesai. Reboot System (data tidak dihapus)."
exit 0
