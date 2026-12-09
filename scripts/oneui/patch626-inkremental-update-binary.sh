#!/sbin/sh
# One UI 8 vayu - patch 6.26 INKREMENTAL (diagnosa data seluler). Syarat: 6.23 + 6.24 + 6.25 terpasang.
#  - vayu_livelog.sh: sync tiap 2 detik (log tidak rusak saat HP dimatikan paksa)
#  - vayu_fix.rc: persist.vendor.radio.adb_log_on=1 (log qcrild/data Qualcomm)
OUTFD="/proc/self/fd/$2"; ZIP="$3"
ui_print() { echo "ui_print $1" >> "$OUTFD"; echo "ui_print" >> "$OUTFD"; }
abort() { ui_print "GAGAL: $1"; umount /tmp/p626s 2>/dev/null; exit 1; }
DEVNAME=$(getprop ro.product.device); [ -z "$DEVNAME" ] && DEVNAME=$(getprop ro.build.product)
case "$DEVNAME" in vayu|bhima) ;; *) abort "khusus POCO X3 Pro (vayu), terdeteksi: $DEVNAME";; esac
ui_print "One UI 8 vayu - patch 6.26 (inkremental): log data seluler"
T=/tmp/p626; rm -rf $T; mkdir -p $T; cd $T || abort tmp
unzip -o "$ZIP" 'vayu/*' >/dev/null 2>&1 || abort "gagal membuka zip"
B=/dev/block/mapper/system; [ -e $B ] || B=/dev/block/bootdevice/by-name/system
for m in /system_root /system /mnt/system; do umount $m 2>/dev/null; done
blockdev --setrw $B 2>/dev/null
M=/tmp/p626s; mkdir -p $M; umount $M 2>/dev/null
mount -t ext4 -o rw $B $M || abort "gagal mount system (rw)"
S=$M/system; [ -d $S/apex ] || S=$M
[ -f $S/bin/vayu_livelog.sh ] || { umount $M; abort "patch 6.23 belum terpasang"; }
cp -f $T/vayu/vayu_livelog.sh $S/bin/vayu_livelog.sh; chmod 0755 $S/bin/vayu_livelog.sh; chown 0:2000 $S/bin/vayu_livelog.sh; chcon u:object_r:system_file:s0 $S/bin/vayu_livelog.sh
cp -f $T/vayu/vayu_fix.rc $S/etc/init/vayu_fix.rc; chmod 0644 $S/etc/init/vayu_fix.rc; chown 0:0 $S/etc/init/vayu_fix.rc; chcon u:object_r:system_file:s0 $S/etc/init/vayu_fix.rc
ui_print "  + bin/vayu_livelog.sh, etc/init/vayu_fix.rc"
sync; cd /; umount $M; rm -rf $T
# cache dirapikan: file log lama yang rusak dibuang
mountpoint -q /cache || mount /cache 2>/dev/null
rm -rf /cache/oneui_log/* 2>/dev/null; sync
MI=/dev/block/bootdevice/by-name/misc
[ -e $MI ] && dd if=/dev/zero of=$MI bs=832 count=1 conv=notrunc 2>/dev/null
ui_print "Selesai. Reboot System (data tidak dihapus)."
exit 0
