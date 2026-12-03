#!/sbin/sh
# PEMBATAL patch 6.63 (CarrierConfig)
OUTFD="/proc/self/fd/$2"
ui_print() { echo "ui_print $1" >> "$OUTFD"; echo "ui_print" >> "$OUTFD"; }
M=/tmp/p663b
abort() { ui_print "GAGAL: $1"; umount $M 2>/dev/null; exit 1; }
ui_print "Pembatal patch 6.63 (CarrierConfig)"
B=/dev/block/mapper/system; [ -e $B ] || B=/dev/block/bootdevice/by-name/system
for m in /system_root /system /mnt/system; do umount $m 2>/dev/null; done
blockdev --setrw $B 2>/dev/null; mkdir -p $M; mount -t ext4 -o rw $B $M || abort "gagal mount system"
S=$M/system; [ -d $S/apex ] || S=$M
D=$S/system_ext/priv-app/CarrierConfig; A=$D/CarrierConfig.apk
[ -f $A.vayu663 ] || abort "6.63 tidak terpasang"
cat $A.vayu663 > $A && rm -f $A.vayu663 || abort "pemulihan gagal"
[ -d $D/oat.vayu663 ] && mv $D/oat.vayu663 $D/oat
sync; umount $M
MI=/dev/block/bootdevice/by-name/misc
[ -e $MI ] && dd if=/dev/zero of=$MI bs=832 count=1 conv=notrunc 2>/dev/null
ui_print "Selesai. Reboot System."
exit 0
