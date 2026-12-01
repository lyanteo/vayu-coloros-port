#!/sbin/sh
# One UI 8 vayu - patch 6.40 (toggle): video Kamera MIUI tidak FC.
#  Matikan modul deteksi lensa kotor (vendor/lib64/libcamera_dirty.so) lewat bind-mount file kosong saat boot.
#  Flash lagi untuk membatalkan.
OUTFD="/proc/self/fd/$2"; ZIP="$3"
ui_print() { echo "ui_print $1" >> "$OUTFD"; echo "ui_print" >> "$OUTFD"; }
abort() { ui_print "GAGAL: $1"; cd /; umount /tmp/p640s 2>/dev/null; exit 1; }
ui_print "One UI 8 vayu - patch 6.40: matikan deteksi lensa kotor"
T=/tmp/p640; rm -rf $T; mkdir -p $T; cd $T || abort tmp
unzip -o "$ZIP" 'vayu/*' >/dev/null 2>&1 || abort "gagal membuka zip"
for m in /system_root /system /mnt/system; do umount $m 2>/dev/null; done
B=/dev/block/mapper/system; [ -e $B ] || B=/dev/block/bootdevice/by-name/system
[ -e $B ] || abort "partisi system tidak ditemukan"
blockdev --setrw $B 2>/dev/null
M=/tmp/p640s; mkdir -p $M; umount $M 2>/dev/null
mount -t ext4 -o rw $B $M || abort "gagal mount system (rw)"
S=$M/system; [ -d $S/apex ] || S=$M
grep -q 'ro.build.version.oneui' $S/build.prop 2>/dev/null || abort "ini bukan system One UI port"
if [ -f $S/etc/init/vayu_camfix.rc ]; then
  rm -f $S/etc/init/vayu_camfix.rc $S/etc/vayu_kosong; ui_print "  - DIBATALKAN (deteksi lensa kotor aktif lagi)"
else
  : > $S/etc/vayu_kosong; chmod 0644 $S/etc/vayu_kosong; chown 0:0 $S/etc/vayu_kosong; chcon u:object_r:vendor_file:s0 $S/etc/vayu_kosong
  cp -f $T/vayu/vayu_camfix.rc $S/etc/init/vayu_camfix.rc || abort "salin rc gagal"
  chmod 0644 $S/etc/init/vayu_camfix.rc; chown 0:0 $S/etc/init/vayu_camfix.rc; chcon u:object_r:system_file:s0 $S/etc/init/vayu_camfix.rc
  ui_print "  + deteksi lensa kotor DIMATIKAN"
fi
sync; cd /; umount $M; rm -rf $T
MI=/dev/block/bootdevice/by-name/misc
[ -e $MI ] && dd if=/dev/zero of=$MI bs=832 count=1 conv=notrunc 2>/dev/null
ui_print "Selesai. Reboot System."
exit 0
