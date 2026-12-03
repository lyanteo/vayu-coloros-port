#!/sbin/sh
# Pembatal 6.55: hapus layanan pengganti ISehBluetooth.
OUTFD="/proc/self/fd/$2"
ui_print() { echo "ui_print $1" >> "$OUTFD"; echo "ui_print" >> "$OUTFD"; }
N=/tmp/p655b
abort() { ui_print "GAGAL: $1"; umount $N 2>/dev/null; exit 1; }
ui_print "Pembatal 6.55"
for m in /system /mnt/system /system_root; do umount $m 2>/dev/null; done
B=/dev/block/mapper/system; [ -e $B ] || B=/dev/block/bootdevice/by-name/system
blockdev --setrw $B 2>/dev/null; mkdir -p $N; umount $N 2>/dev/null
mount -t ext4 -o rw $B $N || abort "gagal mount system"
S=$N/system; [ -d $S/apex ] || S=$N
rm -f $S/framework/vayu-sehbt.jar $S/etc/init/vayu_sehbt.rc
ui_print "  layanan dihapus"
sync; umount $N
MI=/dev/block/bootdevice/by-name/misc
[ -e $MI ] && dd if=/dev/zero of=$MI bs=832 count=1 conv=notrunc 2>/dev/null
ui_print "Selesai. Reboot System."
exit 0
