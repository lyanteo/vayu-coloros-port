#!/sbin/sh
# One UI 8 vayu - patch 6.44: suara pecah, percobaan 2.
#  6.43 (ro.audio.ignore_effects) TIDAK menolong: underrun tetap ~700x, malah suara cuma kanan -> dibatalkan.
#  Underrun terjadi di low-latency-playback (period 192 x3 = ~12 ms); AudioFlinger Samsung menulis terlambat.
#  vendor.audio.feature.deepbuffer_as_primary.enable=true -> output utama pakai buffer deep (jauh lebih besar).
OUTFD="/proc/self/fd/$2"
ui_print() { echo "ui_print $1" >> "$OUTFD"; echo "ui_print" >> "$OUTFD"; }
abort() { ui_print "GAGAL: $1"; umount /tmp/p644p 2>/dev/null; exit 1; }
ui_print "One UI 8 vayu - patch 6.44: buffer audio utama diperbesar"
for m in /product /mnt/product; do umount $m 2>/dev/null; done
P=/dev/block/mapper/product; [ -e $P ] || P=/dev/block/bootdevice/by-name/product
blockdev --setrw $P 2>/dev/null
N=/tmp/p644p; mkdir -p $N; umount $N 2>/dev/null
mount -t ext4 -o rw $P $N || abort "gagal mount product (rw)"
F=$N/etc/build.prop; [ -f $F ] || abort "product/etc/build.prop tidak ada"
sed -i '/# vayu-audio-begin/,/# vayu-audio-end/d' $F
printf '# vayu-audio-begin\nvendor.audio.feature.deepbuffer_as_primary.enable=true\n# vayu-audio-end\n' >> $F
ui_print "  - efek audio aktif lagi (6.43 dibatalkan)"
ui_print "  + vendor.audio.feature.deepbuffer_as_primary.enable=true"
sync; umount $N
MI=/dev/block/bootdevice/by-name/misc
[ -e $MI ] && dd if=/dev/zero of=$MI bs=832 count=1 conv=notrunc 2>/dev/null
ui_print "Selesai. Reboot System."
exit 0
