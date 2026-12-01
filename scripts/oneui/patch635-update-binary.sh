#!/sbin/sh
# One UI 8 vayu - patch 6.35 INKREMENTAL: matikan Assertive Display (AD) & CABC Qualcomm.
#  Uji lampu 6.34: nilai backlight kernel melompat acak (80..4095) walau One UI tidak mengubah kecerahan.
#  Pelakunya AD (ro.vendor.display.ad=1, pakai sensor cahaya) yang di MIUI dimatikan oleh displayfeature;
#  di One UI tidak ada yang mematikannya. product/etc/build.prop dimuat paling akhir -> menimpa nilai vendor.
OUTFD="/proc/self/fd/$2"
ui_print() { echo "ui_print $1" >> "$OUTFD"; echo "ui_print" >> "$OUTFD"; }
abort() { ui_print "GAGAL: $1"; umount /tmp/p635p 2>/dev/null; exit 1; }
ui_print "One UI 8 vayu - patch 6.35: matikan Assertive Display + CABC"
for m in /product /mnt/product; do umount $m 2>/dev/null; done
P=/dev/block/mapper/product; [ -e $P ] || P=/dev/block/bootdevice/by-name/product
[ -e $P ] || abort "partisi product tidak ditemukan"
blockdev --setrw $P 2>/dev/null
N=/tmp/p635p; mkdir -p $N; umount $N 2>/dev/null
mount -t ext4 -o rw $P $N || abort "gagal mount product (rw)"
F=$N/etc/build.prop
[ -f $F ] || { umount $N; abort "product/etc/build.prop tidak ada"; }
sed -i '/# vayu-ad-begin/,/# vayu-ad-end/d' $F
cat >> $F <<'P'
# vayu-ad-begin
ro.vendor.display.ad=0
ro.vendor.cabc.enable=false
# vayu-ad-end
P
ui_print "  + product/etc/build.prop: ro.vendor.display.ad=0, ro.vendor.cabc.enable=false"
sync; umount $N
MI=/dev/block/bootdevice/by-name/misc
[ -e $MI ] && dd if=/dev/zero of=$MI bs=832 count=1 conv=notrunc 2>/dev/null
ui_print "Selesai. Reboot System."
exit 0
