#!/sbin/sh
# Pembatal 6.50: hapus Dolby dari vendor.
OUTFD="/proc/self/fd/$2"
ui_print() { echo "ui_print $1" >> "$OUTFD"; echo "ui_print" >> "$OUTFD"; }
abort() { ui_print "GAGAL: $1"; umount /tmp/p650b 2>/dev/null; exit 1; }
ui_print "Pembatal 6.50 (Dolby)"
for m in /vendor /mnt/vendor; do umount $m 2>/dev/null; done
B=/dev/block/mapper/vendor; [ -e $B ] || B=/dev/block/bootdevice/by-name/vendor
blockdev --setrw $B 2>/dev/null; N=/tmp/p650b; mkdir -p $N; umount $N 2>/dev/null
mount -t ext4 -o rw $B $N || abort "gagal mount vendor"
for X in $N/etc/audio_effects.xml $N/etc/audio_effects_sec.xml; do
  [ -f $X ] && grep -q vayu-dap $X && { grep -v vayu-dap $X > /tmp/ae.b; cat /tmp/ae.b > $X; rm -f /tmp/ae.b; ui_print "  $(basename $X) dipulihkan"; }
done
rm -f $N/lib64/soundfx/libswdap.so $N/lib/soundfx/libswdap.so $N/etc/dolby/dax-default.xml
ui_print "  libswdap dihapus (lib pendukung dibiarkan, tidak berbahaya)"
sync; umount $N
MI=/dev/block/bootdevice/by-name/misc
[ -e $MI ] && dd if=/dev/zero of=$MI bs=832 count=1 conv=notrunc 2>/dev/null
ui_print "Selesai. Reboot System."
exit 0
