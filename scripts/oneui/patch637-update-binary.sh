#!/sbin/sh
# One UI 8 vayu - patch 6.37 INKREMENTAL: perbaikan kedip/terang-redup saat ubah kecerahan.
#  + etc/init/vayu_bl.rc: bind-mount node backlight 12-bit di atas /sys/class/leds/lcd-backlight/brightness (8-bit)
#  * kalau uji lampu masih aktif, skripnya diperbarui (ikut mencatat node leds).
OUTFD="/proc/self/fd/$2"; ZIP="$3"
ui_print() { echo "ui_print $1" >> "$OUTFD"; echo "ui_print" >> "$OUTFD"; }
abort() { ui_print "GAGAL: $1"; umount /tmp/p637s 2>/dev/null; exit 1; }
ui_print "One UI 8 vayu - patch 6.37: kecerahan tanpa kedip (node lampu 12-bit)"
T=/tmp/p637; rm -rf $T; mkdir -p $T; cd $T || abort tmp
unzip -o "$ZIP" 'vayu/*' >/dev/null 2>&1 || abort "gagal membuka zip"
for m in /system_root /system /mnt/system; do umount $m 2>/dev/null; done
B=/dev/block/mapper/system; [ -e $B ] || B=/dev/block/bootdevice/by-name/system
[ -e $B ] || abort "partisi system tidak ditemukan"
blockdev --setrw $B 2>/dev/null
M=/tmp/p637s; mkdir -p $M; umount $M 2>/dev/null
mount -t ext4 -o rw $B $M || abort "gagal mount system (rw)"
S=$M/system; [ -d $S/apex ] || S=$M
grep -q 'ro.build.version.oneui' $S/build.prop 2>/dev/null || { umount $M; abort "ini bukan system One UI port"; }
cp -f $T/vayu/vayu_bl.rc $S/etc/init/vayu_bl.rc || { umount $M; abort "salin rc gagal"; }
chmod 0644 $S/etc/init/vayu_bl.rc; chown 0:0 $S/etc/init/vayu_bl.rc; chcon u:object_r:system_file:s0 $S/etc/init/vayu_bl.rc
ui_print "  + etc/init/vayu_bl.rc (lampu layar 12-bit)"
if [ -f $S/bin/vayu_bltest.sh ]; then
  cp -f $T/vayu/vayu_bltest.sh $S/bin/vayu_bltest.sh; chmod 0755 $S/bin/vayu_bltest.sh; chcon u:object_r:system_file:s0 $S/bin/vayu_bltest.sh
  ui_print "  * uji lampu masih aktif (diperbarui)"
fi
sync; cd /; umount $M; rm -rf $T
MI=/dev/block/bootdevice/by-name/misc
[ -e $MI ] && dd if=/dev/zero of=$MI bs=832 count=1 conv=notrunc 2>/dev/null
ui_print "Selesai. Reboot System."
exit 0
