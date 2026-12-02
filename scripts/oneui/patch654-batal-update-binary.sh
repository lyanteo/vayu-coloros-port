#!/sbin/sh
# Pembatal 6.54: kembalikan SecSettings.apk asli dari /sdcard/vayu_backup/SecSettings.apk.orig
ORI_MD5=6088f996a61ae5b250762142262b2f6f
OUTFD="/proc/self/fd/$2"
ui_print() { echo "ui_print $1" >> "$OUTFD"; echo "ui_print" >> "$OUTFD"; }
N=/tmp/p654b
abort() { ui_print "GAGAL: $1"; umount $N 2>/dev/null; exit 1; }
md5() { md5sum "$1" | cut -d' ' -f1; }
ui_print "Pembatal 6.54 (About phone gaya ColorOS)"
mount /data 2>/dev/null
O=/data/media/0/vayu_backup/SecSettings.apk.orig
[ -f $O ] || abort "backup tidak ada: /sdcard/vayu_backup/SecSettings.apk.orig"
[ "$(md5 $O)" = "$ORI_MD5" ] || abort "backup rusak (md5 beda)"
for m in /system /mnt/system /system_root; do umount $m 2>/dev/null; done
B=/dev/block/mapper/system; [ -e $B ] || B=/dev/block/bootdevice/by-name/system
blockdev --setrw $B 2>/dev/null; mkdir -p $N; umount $N 2>/dev/null
mount -t ext4 -o rw $B $N || abort "gagal mount system"
S=$N/system; [ -d $S/apex ] || S=$N
A=$S/priv-app/SecSettings/SecSettings.apk
cat $O > $A; sync
[ "$(md5 $A)" = "$ORI_MD5" ] || abort "tulis gagal"
ui_print "  SecSettings.apk asli dikembalikan"
umount $N
rm -f /data/dalvik-cache/arm64/system@priv-app@SecSettings@SecSettings.apk@* 2>/dev/null
rm -rf /data/system/package_cache/* 2>/dev/null
MI=/dev/block/bootdevice/by-name/misc
[ -e $MI ] && dd if=/dev/zero of=$MI bs=832 count=1 conv=notrunc 2>/dev/null
ui_print "Selesai. Reboot System."
exit 0
