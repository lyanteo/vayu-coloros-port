#!/sbin/sh
# One UI 8 vayu - patch 6.64: hemat log (logd 22% CPU -> ~3%).
#  build.prop system: log.tag=W (hanya Warning/Error dicatat), FeatureUtil & RILQ hanya Error
#  (FeatureUtil spam ~80 baris/detik mencari customer_carrier_feature.json). Blok ditandai vayu-log.
#  Debug sementara: setprop persist.log.tag V  (kembali: setprop persist.log.tag "")
OUTFD="/proc/self/fd/$2"
ui_print() { echo "ui_print $1" >> "$OUTFD"; echo "ui_print" >> "$OUTFD"; }
M=/tmp/p664s
abort() { ui_print "GAGAL: $1"; umount $M 2>/dev/null; exit 1; }
ui_print "One UI 8 vayu - patch 6.64: hemat log"
B=/dev/block/mapper/system; [ -e $B ] || B=/dev/block/bootdevice/by-name/system
for m in /system_root /system /mnt/system; do umount $m 2>/dev/null; done
blockdev --setrw $B 2>/dev/null; mkdir -p $M; umount $M 2>/dev/null
mount -t ext4 -o rw $B $M || abort "gagal mount system (rw)"
S=$M/system; [ -d $S/apex ] || S=$M; F=$S/build.prop
grep -q 'ro.build.version.oneui' $F 2>/dev/null || abort "bukan system One UI port"
grep -q '# vayu-log-begin' $F && abort "6.64 sudah terpasang"
grep -qE '^log\.tag=' $F && abort "build.prop sudah punya log.tag (tidak diubah)"
printf '\n# vayu-log-begin\nlog.tag=W\nlog.tag.FeatureUtil=E\nlog.tag.RILQ=E\n# vayu-log-end\n' >> $F || abort "tulis build.prop gagal"
ui_print "  + log.tag=W, FeatureUtil/RILQ=E"
sync; umount $M
MI=/dev/block/bootdevice/by-name/misc
[ -e $MI ] && dd if=/dev/zero of=$MI bs=832 count=1 conv=notrunc 2>/dev/null
ui_print "Selesai. Reboot System."
exit 0
