#!/sbin/sh
# One UI 8 vayu - patch 6.33 INKREMENTAL (percobaan kedip kecerahan). Syarat: 6.32 terpasang.
#  - etc/init/vayu_dispfeat.rc: hentikan vendor.displayfeature-hal-1-0 (layanan layar MIUI: CABC/dimming)
#    setelah boot. Layanan ini mengatur backlight panel di belakang framework -> dicurigai bikin kedip.
#    Untuk membatalkan: hapus /system/etc/init/vayu_dispfeat.rc (atau flash ulang zip ini, ia toggle).
OUTFD="/proc/self/fd/$2"
ui_print() { echo "ui_print $1" >> "$OUTFD"; echo "ui_print" >> "$OUTFD"; }
abort() { ui_print "GAGAL: $1"; umount /tmp/p633s 2>/dev/null; exit 1; }
ui_print "One UI 8 vayu - patch 6.33 (percobaan): matikan displayfeature MIUI"
for m in /system_root /system /mnt/system; do umount $m 2>/dev/null; done
B=/dev/block/mapper/system; [ -e $B ] || B=/dev/block/bootdevice/by-name/system
[ -e $B ] || abort "partisi system tidak ditemukan"
blockdev --setrw $B 2>/dev/null
M=/tmp/p633s; mkdir -p $M; umount $M 2>/dev/null
mount -t ext4 -o rw $B $M || abort "gagal mount system (rw)"
S=$M/system; [ -d $S/apex ] || S=$M
grep -q 'ro.build.version.oneui' $S/build.prop 2>/dev/null || { umount $M; abort "ini bukan system One UI port"; }
R=$S/etc/init/vayu_dispfeat.rc
if [ -f $R ]; then
  rm -f $R; ui_print "  - vayu_dispfeat.rc DIHAPUS (displayfeature MIUI aktif lagi)"
else
  cat > $R <<'RC'
on property:sys.boot_completed=1
    stop vendor.displayfeature-hal-1-0
RC
  chmod 0644 $R; chown 0:0 $R; chcon u:object_r:system_file:s0 $R
  ui_print "  + vayu_dispfeat.rc (displayfeature MIUI dihentikan setelah boot)"
fi
sync; umount $M
MI=/dev/block/bootdevice/by-name/misc
[ -e $MI ] && dd if=/dev/zero of=$MI bs=832 count=1 conv=notrunc 2>/dev/null
ui_print "Selesai. Reboot System."
exit 0
