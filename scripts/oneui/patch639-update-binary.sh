#!/sbin/sh
# One UI 8 vayu - patch 6.39 INKREMENTAL: Kamera MIUI/Leica tidak FC lagi.
#  - framework.jar classes2.dex: + 2 konstruktor kompat StreamConfigurationMap (13 & 16 array, dari crDroid)
#    Kamera MIUI memanggilnya lewat refleksi -> NoSuchMethodException -> "picture size list null" -> keluar.
#    (sudah termasuk patch bar sinyal 6.24)
OUTFD="/proc/self/fd/$2"; ZIP="$3"
ui_print() { echo "ui_print $1" >> "$OUTFD"; echo "ui_print" >> "$OUTFD"; }
abort() { ui_print "GAGAL: $1"; cd /; umount /tmp/p639s 2>/dev/null; exit 1; }
ui_print "One UI 8 vayu - patch 6.39: framework untuk Kamera MIUI"
T=/tmp/p639; rm -rf $T; mkdir -p $T; cd $T || abort tmp
unzip -o "$ZIP" 'vayu/*' >/dev/null 2>&1 || abort "gagal membuka zip"
for m in /system_root /system /mnt/system; do umount $m 2>/dev/null; done
B=/dev/block/mapper/system; [ -e $B ] || B=/dev/block/bootdevice/by-name/system
[ -e $B ] || abort "partisi system tidak ditemukan"
blockdev --setrw $B 2>/dev/null
M=/tmp/p639s; mkdir -p $M; umount $M 2>/dev/null
mount -t ext4 -o rw $B $M || abort "gagal mount system (rw)"
S=$M/system; [ -d $S/apex ] || S=$M
grep -q 'ro.build.version.oneui' $S/build.prop 2>/dev/null || abort "ini bukan system One UI port"
F=$(df -k $M | tail -1 | awk '{print $4}'); ui_print "  ruang kosong system: ${F} KB"
[ "$F" -gt 52000 ] || abort "system kurang ruang (butuh ~52 MB sementara)"
cp -f $T/vayu/framework.jar $S/framework/framework.jar.new || { rm -f $S/framework/framework.jar.new; abort "salin gagal"; }
cmp -s $T/vayu/framework.jar $S/framework/framework.jar.new || { rm -f $S/framework/framework.jar.new; abort "salinan tidak utuh"; }
mv -f $S/framework/framework.jar.new $S/framework/framework.jar
chmod 0644 $S/framework/framework.jar; chown 0:0 $S/framework/framework.jar; chcon u:object_r:system_file:s0 $S/framework/framework.jar
ui_print "  + framework/framework.jar (konstruktor kamera MIUI)"
sync; cd /; umount $M; rm -rf $T
MI=/dev/block/bootdevice/by-name/misc
[ -e $MI ] && dd if=/dev/zero of=$MI bs=832 count=1 conv=notrunc 2>/dev/null
ui_print "Selesai. Reboot System (boot pertama lebih lama)."
exit 0
