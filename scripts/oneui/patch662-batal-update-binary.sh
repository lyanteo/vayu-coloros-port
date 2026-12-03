#!/sbin/sh
# PEMBATAL patch 6.62 (VoPS): kembalikan telephony-common.jar versi 6.27
OUTFD="/proc/self/fd/$2"
ui_print() { echo "ui_print $1" >> "$OUTFD"; echo "ui_print" >> "$OUTFD"; }
M=/tmp/p662b
abort() { ui_print "GAGAL: $1"; umount $M 2>/dev/null; exit 1; }
ui_print "Pembatal patch 6.62 (VoPS)"
B=/dev/block/mapper/system; [ -e $B ] || B=/dev/block/bootdevice/by-name/system
for m in /system_root /system /mnt/system; do umount $m 2>/dev/null; done
blockdev --setrw $B 2>/dev/null; mkdir -p $M; mount -t ext4 -o rw $B $M || abort "gagal mount system"
S=$M/system; [ -d $S/apex ] || S=$M
J=$S/framework/telephony-common.jar
[ -f $J.vayu662 ] || abort "6.62 tidak terpasang"
cat $J.vayu662 > $J && rm -f $J.vayu662 || abort "pemulihan gagal"
sync; umount $M
MI=/dev/block/bootdevice/by-name/misc
[ -e $MI ] && dd if=/dev/zero of=$MI bs=832 count=1 conv=notrunc 2>/dev/null
ui_print "Selesai. Reboot System."
exit 0
