#!/sbin/sh
# PEMBATAL patch 6.64 (hemat log)
OUTFD="/proc/self/fd/$2"
ui_print() { echo "ui_print $1" >> "$OUTFD"; echo "ui_print" >> "$OUTFD"; }
M=/tmp/p664b
abort() { ui_print "GAGAL: $1"; umount $M 2>/dev/null; exit 1; }
ui_print "Pembatal patch 6.64 (hemat log)"
B=/dev/block/mapper/system; [ -e $B ] || B=/dev/block/bootdevice/by-name/system
for m in /system_root /system /mnt/system; do umount $m 2>/dev/null; done
blockdev --setrw $B 2>/dev/null; mkdir -p $M; mount -t ext4 -o rw $B $M || abort "gagal mount system"
S=$M/system; [ -d $S/apex ] || S=$M; F=$S/build.prop
grep -q '# vayu-log-begin' $F || abort "6.64 tidak terpasang"
awk '/^# vayu-log-begin/{s=1} !s{print} /^# vayu-log-end/{s=0}' $F > /tmp/bp.n && cat /tmp/bp.n > $F; rm -f /tmp/bp.n
sync; umount $M
MI=/dev/block/bootdevice/by-name/misc
[ -e $MI ] && dd if=/dev/zero of=$MI bs=832 count=1 conv=notrunc 2>/dev/null
ui_print "Selesai. Reboot System."
exit 0
