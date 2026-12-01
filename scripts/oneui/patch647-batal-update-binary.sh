#!/sbin/sh
# Pembatal patch 6.47: hapus ro.build.fingerprint yg diset manual -> kembali dihitung otomatis.
OUTFD="/proc/self/fd/$2"
ui_print() { echo "ui_print $1" >> "$OUTFD"; echo "ui_print" >> "$OUTFD"; }
abort() { ui_print "GAGAL: $1"; umount /tmp/p647b 2>/dev/null; exit 1; }
ui_print "Pembatal patch 6.47 (balik sidik build)"
for m in /system /mnt/system /system_root; do umount $m 2>/dev/null; done
B=/dev/block/mapper/system; [ -e $B ] || B=/dev/block/bootdevice/by-name/system
blockdev --setrw $B 2>/dev/null
N=/tmp/p647b; mkdir -p $N; umount $N 2>/dev/null
mount -t ext4 -o rw $B $N || abort "gagal mount system (rw)"
S=$N/system; [ -d $S/apex ] || S=$N
F=$S/build.prop
grep -v '^ro.build.fingerprint=' $F | grep -v '# vayu-fp' > /tmp/bpb.tmp || abort "gagal baca"
grep -q 'ro.build.version.oneui' /tmp/bpb.tmp || abort "hasil aneh"
cat /tmp/bpb.tmp > $F; rm -f /tmp/bpb.tmp
ui_print "  baris sidik build manual dihapus"
sync; umount $N
MI=/dev/block/bootdevice/by-name/misc
[ -e $MI ] && dd if=/dev/zero of=$MI bs=832 count=1 conv=notrunc 2>/dev/null
ui_print "Selesai. Reboot System."
exit 0
