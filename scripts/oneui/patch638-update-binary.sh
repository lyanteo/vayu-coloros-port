#!/sbin/sh
# One UI 8 vayu - patch 6.38 INKREMENTAL: kecerahan langsung ke node backlight (lewati HAL lampu MIUI).
#  + framework/services.jar: setBacklight tidak memanggil HAL lampu; nilai 12-bit -> debug.tracing.screen_brightness
#  + etc/init/vayu_bl.rc: init menulis nilai itu ke /sys/class/backlight/panel0-backlight/brightness
OUTFD="/proc/self/fd/$2"; ZIP="$3"
ui_print() { echo "ui_print $1" >> "$OUTFD"; echo "ui_print" >> "$OUTFD"; }
abort() { ui_print "GAGAL: $1"; umount /tmp/p638s 2>/dev/null; exit 1; }
ui_print "One UI 8 vayu - patch 6.38: kecerahan tanpa kedip (langsung ke panel)"
T=/tmp/p638; rm -rf $T; mkdir -p $T; cd $T || abort tmp
unzip -o "$ZIP" 'vayu/*' >/dev/null 2>&1 || abort "gagal membuka zip"
for m in /system_root /system /mnt/system; do umount $m 2>/dev/null; done
B=/dev/block/mapper/system; [ -e $B ] || B=/dev/block/bootdevice/by-name/system
[ -e $B ] || abort "partisi system tidak ditemukan"
blockdev --setrw $B 2>/dev/null
M=/tmp/p638s; mkdir -p $M; umount $M 2>/dev/null
mount -t ext4 -o rw $B $M || abort "gagal mount system (rw)"
S=$M/system; [ -d $S/apex ] || S=$M
grep -q 'ro.build.version.oneui' $S/build.prop 2>/dev/null || { umount $M; abort "ini bukan system One UI port"; }
cp -f $T/vayu/vayu_bl.rc $S/etc/init/vayu_bl.rc || { umount $M; abort "salin rc gagal"; }
chmod 0644 $S/etc/init/vayu_bl.rc; chown 0:0 $S/etc/init/vayu_bl.rc; chcon u:object_r:system_file:s0 $S/etc/init/vayu_bl.rc
ui_print "  + etc/init/vayu_bl.rc"
cp -f $T/vayu/services.jar $S/framework/services.jar || { umount $M; abort "salin services.jar gagal"; }
chmod 0644 $S/framework/services.jar; chown 0:0 $S/framework/services.jar; chcon u:object_r:system_file:s0 $S/framework/services.jar
rm -f $S/framework/oat/arm64/services.odex $S/framework/oat/arm64/services.vdex $S/framework/oat/arm64/services.art
ui_print "  + framework/services.jar (kecerahan langsung ke panel)"
[ -f $S/bin/vayu_bltest.sh ] && ui_print "  * uji lampu masih aktif"
sync; cd /; umount $M; rm -rf $T
MI=/dev/block/bootdevice/by-name/misc
[ -e $MI ] && dd if=/dev/zero of=$MI bs=832 count=1 conv=notrunc 2>/dev/null
ui_print "Selesai. Reboot System."
exit 0
