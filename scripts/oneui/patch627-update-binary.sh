#!/sbin/sh
# One UI 8 vayu - patch 6.27 INKREMENTAL. Syarat: patch 6.23 sudah terpasang (6.24-6.26 boleh ada).
#  - telephony-common.jar: profileId gaya AOSP (bukan cid<<11 Samsung) -> qcrild cari profil via APN -> data seluler tersambung
#    (sudah termasuk perbaikan 6.23 + 6.25)
OUTFD="/proc/self/fd/$2"; ZIP="$3"
ui_print() { echo "ui_print $1" >> "$OUTFD"; echo "ui_print" >> "$OUTFD"; }
abort() { ui_print "GAGAL: $1"; umount /tmp/p627s 2>/dev/null; exit 1; }
DEVNAME=$(getprop ro.product.device); [ -z "$DEVNAME" ] && DEVNAME=$(getprop ro.build.product)
case "$DEVNAME" in vayu|bhima) ;; *) abort "khusus POCO X3 Pro (vayu), terdeteksi: $DEVNAME";; esac
ui_print "One UI 8 vayu - patch 6.27 (inkremental): data seluler 4G"
T=/tmp/p627; rm -rf $T; mkdir -p $T; cd $T || abort tmp
unzip -o "$ZIP" 'vayu/*' >/dev/null 2>&1 || abort "gagal membuka zip"
B=/dev/block/mapper/system; [ -e $B ] || B=/dev/block/bootdevice/by-name/system
[ -e $B ] || abort "partisi system tidak ditemukan"
for m in /system_root /system /mnt/system; do umount $m 2>/dev/null; done
blockdev --setrw $B 2>/dev/null
M=/tmp/p627s; mkdir -p $M; umount $M 2>/dev/null
mount -t ext4 -o rw $B $M || abort "gagal mount system (rw)"
S=$M/system; [ -d $S/apex ] || S=$M
grep -q 'ro.build.version.oneui' $S/build.prop 2>/dev/null || { umount $M; abort "ini bukan system One UI port"; }
[ -f $S/bin/vayu_livelog.sh ] || { umount $M; abort "patch 6.23 belum terpasang (pasang dulu 6.23)"; }
cp -f $T/vayu/telephony-common.jar $S/framework/telephony-common.jar || { umount $M; abort "salin telephony-common.jar gagal"; }
chmod 0644 $S/framework/telephony-common.jar; chown 0:0 $S/framework/telephony-common.jar; chcon u:object_r:system_file:s0 $S/framework/telephony-common.jar
ui_print "  + framework/telephony-common.jar (data seluler 4G)"
sync; cd /; umount $M; rm -rf $T
MI=/dev/block/bootdevice/by-name/misc
[ -e $MI ] && dd if=/dev/zero of=$MI bs=832 count=1 conv=notrunc 2>/dev/null
ui_print "Selesai. Reboot System (data tidak dihapus)."
exit 0
