#!/sbin/sh
# One UI 8 vayu - patch 6.30 INKREMENTAL. Syarat: patch 6.23 sudah terpasang. Sudah termasuk isi 6.28 + 6.29.
#  - product/overlay/framework-res__r9qxxx (overlay S21 FE): status_bar_height_portrait 6.138mm -> 99px.
#    Satuan mm dihitung dari DPI fisik panel; panel vayu melaporkan DPI ~10x lebih besar -> status bar 947px.
#  - app/UnifiedWFC dibuang (sama seperti 6.28).
#  - framework/services.jar: tanpa token refresh rate "BrightnessAnim" -> layar tidak berkedip saat ubah kecerahan
#    (sudah termasuk patch KnoxGuard sebelumnya).
OUTFD="/proc/self/fd/$2"; ZIP="$3"
ui_print() { echo "ui_print $1" >> "$OUTFD"; echo "ui_print" >> "$OUTFD"; }
abort() { ui_print "GAGAL: $1"; umount /tmp/p630s 2>/dev/null; umount /tmp/p630p 2>/dev/null; exit 1; }
DEVNAME=$(getprop ro.product.device); [ -z "$DEVNAME" ] && DEVNAME=$(getprop ro.build.product)
case "$DEVNAME" in vayu|bhima) ;; *) abort "khusus POCO X3 Pro (vayu), terdeteksi: $DEVNAME";; esac
ui_print "One UI 8 vayu - patch 6.30 (inkremental): status bar, kedip kecerahan, Wi-Fi Calling"
T=/tmp/p630; rm -rf $T; mkdir -p $T; cd $T || abort tmp
unzip -o "$ZIP" 'vayu/*' >/dev/null 2>&1 || abort "gagal membuka zip"
for m in /system_root /system /mnt/system /product; do umount $m 2>/dev/null; done
B=/dev/block/mapper/system; [ -e $B ] || B=/dev/block/bootdevice/by-name/system
[ -e $B ] || abort "partisi system tidak ditemukan"
blockdev --setrw $B 2>/dev/null
M=/tmp/p630s; mkdir -p $M; umount $M 2>/dev/null
mount -t ext4 -o rw $B $M || abort "gagal mount system (rw)"
S=$M/system; [ -d $S/apex ] || S=$M
grep -q 'ro.build.version.oneui' $S/build.prop 2>/dev/null || { umount $M; abort "ini bukan system One UI port"; }
[ -f $S/bin/vayu_livelog.sh ] || { umount $M; abort "patch 6.23 belum terpasang (pasang dulu 6.23)"; }
rm -rf $S/app/UnifiedWFC
ui_print "  - app/UnifiedWFC dibuang"
cp -f $T/vayu/services.jar $S/framework/services.jar || { umount $M; abort "salin services.jar gagal"; }
chmod 0644 $S/framework/services.jar; chown 0:0 $S/framework/services.jar; chcon u:object_r:system_file:s0 $S/framework/services.jar
rm -f $S/framework/oat/arm64/services.odex $S/framework/oat/arm64/services.vdex $S/framework/oat/arm64/services.art
ui_print "  + framework/services.jar (kecerahan tanpa kedip)"
sync; umount $M
P=/dev/block/mapper/product; [ -e $P ] || P=/dev/block/bootdevice/by-name/product
[ -e $P ] || abort "partisi product tidak ditemukan"
blockdev --setrw $P 2>/dev/null
N=/tmp/p630p; mkdir -p $N; umount $N 2>/dev/null
mount -t ext4 -o rw $P $N || abort "gagal mount product (rw)"
O=$N/overlay/framework-res__r9qxxx__auto_generated_rro_product.apk
[ -f $O ] || { umount $N; abort "overlay framework r9q tidak ada di product"; }
[ -f $N/overlay/.r9q_asli.bak ] || cp -f $O $N/overlay/.r9q_asli.bak
cp -f $T/vayu/framework-res__r9qxxx__auto_generated_rro_product.apk $O || { umount $N; abort "salin overlay gagal"; }
chmod 0644 $O; chown 0:0 $O; chcon u:object_r:system_file:s0 $O
ui_print "  + product/overlay framework r9q (status bar 99px)"
sync; cd /; umount $N; rm -rf $T
MI=/dev/block/bootdevice/by-name/misc
[ -e $MI ] && dd if=/dev/zero of=$MI bs=832 count=1 conv=notrunc 2>/dev/null
ui_print "Selesai. Reboot System (data tidak dihapus)."
exit 0
