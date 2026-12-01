#!/sbin/sh
# One UI 8 vayu - patch 6.43 (toggle): suara pecah ("radio rusak").
#  Log: HAL audio underrun terus di low-latency-playback; mixer AudioFlinger telat ~50 ms tiap tulis,
#  sementara efek Samsung (Dolby DAP, SoundAlive, SoundBooster) diproses di thread mixer & Dolby salah konfigurasi.
#  ro.audio.ignore_effects=true -> semua efek audio tidak dimuat. Flash lagi untuk membatalkan.
OUTFD="/proc/self/fd/$2"
ui_print() { echo "ui_print $1" >> "$OUTFD"; echo "ui_print" >> "$OUTFD"; }
abort() { ui_print "GAGAL: $1"; umount /tmp/p643p 2>/dev/null; exit 1; }
ui_print "One UI 8 vayu - patch 6.43: matikan efek audio"
for m in /product /mnt/product; do umount $m 2>/dev/null; done
P=/dev/block/mapper/product; [ -e $P ] || P=/dev/block/bootdevice/by-name/product
blockdev --setrw $P 2>/dev/null
N=/tmp/p643p; mkdir -p $N; umount $N 2>/dev/null
mount -t ext4 -o rw $P $N || abort "gagal mount product (rw)"
F=$N/etc/build.prop; [ -f $F ] || abort "product/etc/build.prop tidak ada"
if grep -q '# vayu-audio-begin' $F; then
  sed -i '/# vayu-audio-begin/,/# vayu-audio-end/d' $F; ui_print "  - DIBATALKAN (efek audio aktif lagi)"
else
  printf '# vayu-audio-begin\nro.audio.ignore_effects=true\n# vayu-audio-end\n' >> $F; ui_print "  + efek audio dimatikan (ro.audio.ignore_effects=true)"
fi
sync; umount $N
MI=/dev/block/bootdevice/by-name/misc
[ -e $MI ] && dd if=/dev/zero of=$MI bs=832 count=1 conv=notrunc 2>/dev/null
ui_print "Selesai. Reboot System."
exit 0
