#!/sbin/sh
# One UI 8 vayu - patch 6.52: kembalikan PhotoRemasterService (fitur AI Photo Editor: hapus objek, remaster)
#  dari firmware S21 FE G990BXXSLIZH2 (dulu ikut di-debloat). Dipakai Photo Editor.
OUTFD="/proc/self/fd/$2"; ZIP="$3"
ui_print() { echo "ui_print $1" >> "$OUTFD"; echo "ui_print" >> "$OUTFD"; }
abort() { ui_print "GAGAL: $1"; umount /tmp/p652 2>/dev/null; exit 1; }
ui_print "One UI 8 vayu - patch 6.52: PhotoRemasterService"
for m in /system /mnt/system /system_root; do umount $m 2>/dev/null; done
B=/dev/block/mapper/system; [ -e $B ] || B=/dev/block/bootdevice/by-name/system
[ -e $B ] || abort "partisi system tidak ada"
blockdev --setrw $B 2>/dev/null
N=/tmp/p652; mkdir -p $N; umount $N 2>/dev/null
mount -t ext4 -o rw $B $N || abort "gagal mount system (rw)"
S=$N/system; [ -d $S/apex ] || S=$N
grep -q 'ro.build.version.oneui' $S/build.prop 2>/dev/null || { umount $N; abort "bukan system One UI port"; }
FREE=$(df -k $N | tail -1 | awk '{print $4}')
ui_print "  ruang kosong system: ${FREE} KB"
[ "$FREE" -gt 90000 ] || { umount $N; abort "system penuh (butuh ~90 MB)"; }
D=$S/priv-app/PhotoRemasterService
mkdir -p $D; chmod 0755 $D; chown 0:0 $D; chcon u:object_r:system_file:s0 $D
unzip -o -p "$ZIP" vayu/PhotoRemasterService.apk > $D/PhotoRemasterService.apk || { umount $N; abort "ekstrak apk gagal"; }
[ -s $D/PhotoRemasterService.apk ] || { rm -rf $D; umount $N; abort "apk kosong"; }
chmod 0644 $D/PhotoRemasterService.apk; chown 0:0 $D/PhotoRemasterService.apk
chcon u:object_r:system_file:s0 $D/PhotoRemasterService.apk
ui_print "  + priv-app/PhotoRemasterService terpasang"
sync; umount $N
MI=/dev/block/bootdevice/by-name/misc
[ -e $MI ] && dd if=/dev/zero of=$MI bs=832 count=1 conv=notrunc 2>/dev/null
ui_print "Selesai. Reboot System (boot pertama agak lama)."
exit 0
