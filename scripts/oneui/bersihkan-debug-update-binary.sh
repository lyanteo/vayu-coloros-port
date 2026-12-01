#!/sbin/sh
# One UI 8 vayu - BERSIHKAN MODE DEBUG (sebelum backup system).
#  - hapus: auto-recovery BCB, livelog, log qcrild, batasan sysrq, uji lampu, percobaan displayfeature
#  - vayu_fix.rc tinggal perbaikan locksettings.db
#  - penanda patch: /system/etc/vayu_oneui_patch (pengganti vayu_livelog.sh untuk patch berikutnya)
OUTFD="/proc/self/fd/$2"; ZIP="$3"
ui_print() { echo "ui_print $1" >> "$OUTFD"; echo "ui_print" >> "$OUTFD"; }
abort() { ui_print "GAGAL: $1"; umount /tmp/bersihs 2>/dev/null; exit 1; }
ui_print "One UI 8 vayu - bersihkan mode debug"
T=/tmp/bersih; rm -rf $T; mkdir -p $T; cd $T || abort tmp
unzip -o "$ZIP" 'vayu/*' >/dev/null 2>&1 || abort "gagal membuka zip"
for m in /system_root /system /mnt/system; do umount $m 2>/dev/null; done
B=/dev/block/mapper/system; [ -e $B ] || B=/dev/block/bootdevice/by-name/system
[ -e $B ] || abort "partisi system tidak ditemukan"
blockdev --setrw $B 2>/dev/null
M=/tmp/bersihs; mkdir -p $M; umount $M 2>/dev/null
mount -t ext4 -o rw $B $M || abort "gagal mount system (rw)"
S=$M/system; [ -d $S/apex ] || S=$M
grep -q 'ro.build.version.oneui' $S/build.prop 2>/dev/null || { umount $M; abort "ini bukan system One UI port"; }
cp -f $T/vayu/vayu_fix.rc $S/etc/init/vayu_fix.rc || { umount $M; abort "salin vayu_fix.rc gagal"; }
chmod 0644 $S/etc/init/vayu_fix.rc; chown 0:0 $S/etc/init/vayu_fix.rc; chcon u:object_r:system_file:s0 $S/etc/init/vayu_fix.rc
rm -f $S/bin/vayu_bcb.sh $S/bin/vayu_livelog.sh $S/bin/vayu_bltest.sh $S/etc/init/vayu_bltest.rc $S/etc/init/vayu_dispfeat.rc
echo "oneui8-vayu 6.38 bersih" > $S/etc/vayu_oneui_patch; chmod 0644 $S/etc/vayu_oneui_patch; chcon u:object_r:system_file:s0 $S/etc/vayu_oneui_patch
ui_print "  - auto-recovery, livelog, log radio, sysrq, uji lampu dihapus"
sync; cd /; umount $M; rm -rf $T
mount /cache 2>/dev/null; rm -rf /cache/oneui_log; umount /cache 2>/dev/null
MI=/dev/block/bootdevice/by-name/misc
[ -e $MI ] && dd if=/dev/zero of=$MI bs=832 count=1 conv=notrunc 2>/dev/null
ui_print "Selesai. Reboot System, cek normal, lalu backup system di OrangeFox."
exit 0
