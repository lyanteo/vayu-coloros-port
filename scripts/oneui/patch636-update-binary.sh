#!/sbin/sh
# One UI 8 vayu - 6.36 UJI LAMPU v2 (panel0+wled, toggle). Juga membatalkan percobaan 6.33 (displayfeature aktif lagi).
#  Setelah boot selesai, selama 150 dtk setiap perubahan nilai backlight kernel dicatat ke /cache/oneui_log/uji_lampu.txt
OUTFD="/proc/self/fd/$2"; ZIP="$3"
ui_print() { echo "ui_print $1" >> "$OUTFD"; echo "ui_print" >> "$OUTFD"; }
abort() { ui_print "GAGAL: $1"; umount /tmp/p636s 2>/dev/null; exit 1; }
ui_print "One UI 8 vayu - 6.36 uji lampu v2"
T=/tmp/p636; rm -rf $T; mkdir -p $T; cd $T || abort tmp
unzip -o "$ZIP" 'vayu/*' >/dev/null 2>&1 || abort "gagal membuka zip"
for m in /system_root /system /mnt/system; do umount $m 2>/dev/null; done
B=/dev/block/mapper/system; [ -e $B ] || B=/dev/block/bootdevice/by-name/system
[ -e $B ] || abort "partisi system tidak ditemukan"
blockdev --setrw $B 2>/dev/null
M=/tmp/p636s; mkdir -p $M; umount $M 2>/dev/null
mount -t ext4 -o rw $B $M || abort "gagal mount system (rw)"
S=$M/system; [ -d $S/apex ] || S=$M
grep -q 'ro.build.version.oneui' $S/build.prop 2>/dev/null || { umount $M; abort "ini bukan system One UI port"; }
[ -f $S/etc/init/vayu_dispfeat.rc ] && rm -f $S/etc/init/vayu_dispfeat.rc && ui_print "  - percobaan 6.33 dibatalkan (displayfeature aktif)"
if [ -f $S/etc/init/vayu_bltest.rc ] && grep -qi "uji lampu layar vayu v2" $S/bin/vayu_bltest.sh 2>/dev/null; then
  rm -f $S/etc/init/vayu_bltest.rc $S/bin/vayu_bltest.sh; ui_print "  - uji lampu DIHAPUS"
else
  cp -f $T/vayu/vayu_bltest.rc $S/etc/init/vayu_bltest.rc; cp -f $T/vayu/vayu_bltest.sh $S/bin/vayu_bltest.sh
  chmod 0644 $S/etc/init/vayu_bltest.rc; chmod 0755 $S/bin/vayu_bltest.sh
  chown 0:0 $S/etc/init/vayu_bltest.rc $S/bin/vayu_bltest.sh
  chcon u:object_r:system_file:s0 $S/etc/init/vayu_bltest.rc; chcon u:object_r:system_file:s0 $S/bin/vayu_bltest.sh
  ui_print "  + uji lampu AKTIF (180 dtk setelah boot)"
fi
sync; cd /; umount $M; rm -rf $T
MI=/dev/block/bootdevice/by-name/misc
[ -e $MI ] && dd if=/dev/zero of=$MI bs=832 count=1 conv=notrunc 2>/dev/null
ui_print "Selesai. Reboot System."
exit 0
