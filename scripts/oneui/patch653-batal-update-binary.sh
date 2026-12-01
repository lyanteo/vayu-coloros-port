#!/sbin/sh
# Pembatal 6.53: kembalikan pm.dexopt ke speed-profile (default One UI).
OUTFD="/proc/self/fd/$2"
ui_print() { echo "ui_print $1" >> "$OUTFD"; echo "ui_print" >> "$OUTFD"; }
abort() { ui_print "GAGAL: $1"; umount /tmp/p653b 2>/dev/null; exit 1; }
ui_print "Pembatal 6.53 (kompilasi native)"
for m in /system /mnt/system /system_root; do umount $m 2>/dev/null; done
B=/dev/block/mapper/system; [ -e $B ] || B=/dev/block/bootdevice/by-name/system
blockdev --setrw $B 2>/dev/null; N=/tmp/p653b; mkdir -p $N; umount $N 2>/dev/null
mount -t ext4 -o rw $B $N || abort "gagal mount system"
S=$N/system; [ -d $S/apex ] || S=$N; F=$S/build.prop
sed -e 's/^pm\.dexopt\.bg-dexopt=speed$/pm.dexopt.bg-dexopt=speed-profile/' \
    -e 's/^pm\.dexopt\.install=speed$/pm.dexopt.install=speed-profile/' \
    -e 's/^pm\.dexopt\.install-bulk=speed$/pm.dexopt.install-bulk=speed-profile/' \
    -e 's/^pm\.dexopt\.ab-ota=speed$/pm.dexopt.ab-ota=speed-profile/' \
    $F > /tmp/bpb.n || abort "sed gagal"; cat /tmp/bpb.n > $F; rm -f /tmp/bpb.n
ui_print "  dikembalikan ke speed-profile"
sync; umount $N
MI=/dev/block/bootdevice/by-name/misc
[ -e $MI ] && dd if=/dev/zero of=$MI bs=832 count=1 conv=notrunc 2>/dev/null
ui_print "Selesai. Reboot System."
exit 0
