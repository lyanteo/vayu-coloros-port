#!/sbin/sh
# One UI 8 vayu - patch 6.53: kompilasi aplikasi native penuh (ART AOT "speed").
#  Ubah pm.dexopt.{bg-dexopt,install,install-bulk,ab-ota} -> speed di system/build.prop.
#  bg-dexopt jalan saat HP nganggur + dicas, mengkompilasi semua aplikasi ke kode mesin.
#  Boot (first-boot/post-boot) sengaja TIDAK diubah supaya boot pertama tidak terlalu lama.
#  Efek: buka aplikasi lebih mulus; storage sedikit lebih boros. Dibalik via pembatal.
OUTFD="/proc/self/fd/$2"
ui_print() { echo "ui_print $1" >> "$OUTFD"; echo "ui_print" >> "$OUTFD"; }
abort() { ui_print "GAGAL: $1"; umount /tmp/p653 2>/dev/null; exit 1; }
ui_print "One UI 8 vayu - patch 6.53: kompilasi native (speed)"
for m in /system /mnt/system /system_root; do umount $m 2>/dev/null; done
B=/dev/block/mapper/system; [ -e $B ] || B=/dev/block/bootdevice/by-name/system
[ -e $B ] || abort "partisi system tidak ada"
blockdev --setrw $B 2>/dev/null
N=/tmp/p653; mkdir -p $N; umount $N 2>/dev/null
mount -t ext4 -o rw $B $N || abort "gagal mount system (rw)"
S=$N/system; [ -d $S/apex ] || S=$N
F=$S/build.prop
grep -q 'ro.build.version.oneui' $F 2>/dev/null || { umount $N; abort "bukan system One UI port" ; }
sed -e 's/^pm\.dexopt\.bg-dexopt=.*/pm.dexopt.bg-dexopt=speed/' \
    -e 's/^pm\.dexopt\.install=.*/pm.dexopt.install=speed/' \
    -e 's/^pm\.dexopt\.install-bulk=.*/pm.dexopt.install-bulk=speed/' \
    -e 's/^pm\.dexopt\.ab-ota=.*/pm.dexopt.ab-ota=speed/' \
    $F > /tmp/bp.n || abort "sed gagal"
grep -q 'ro.build.version.oneui' /tmp/bp.n || abort "hasil aneh, dibatalkan"
cat /tmp/bp.n > $F; rm -f /tmp/bp.n
ui_print "  bg-dexopt/install/install-bulk/ab-ota -> speed"
sync; umount $N
MI=/dev/block/bootdevice/by-name/misc
[ -e $MI ] && dd if=/dev/zero of=$MI bs=832 count=1 conv=notrunc 2>/dev/null
ui_print "Selesai. Reboot System. Kompilasi penuh jalan saat HP dicas & nganggur."
exit 0
