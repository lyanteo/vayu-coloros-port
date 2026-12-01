#!/sbin/sh
# One UI 8 vayu - patch 6.46 (gabungan, menggantikan 6.45):
#  1. log cerewet build.prop dimatikan (isi 6.45; baris diberi awalan #vayu-off#)
#  2. hapus SDHMS (SamsungDeviceHealthManagerService, crash SiopExpression)
#  3. hapus /vendor/app/GFTest (aplikasi tes Goodix: 7000+ panggilan IMiFxTunnel/menit)
#  4. vayu_ringan.rc: stop vendor.atfwd, ss_conn_daemon2_service, vendor.fps_hal (sensor sidik jari rusak)
OUTFD="/proc/self/fd/$2"; ZIP="$3"
ui_print() { echo "ui_print $1" >> "$OUTFD"; echo "ui_print" >> "$OUTFD"; }
abort() { ui_print "GAGAL: $1"; umount /tmp/p646 2>/dev/null; exit 1; }
PAT='^(persist\.log\.level|persist\.log\.semlevel|log\.tag\.[^=]*|persist\.debug\.coresight\.config)='
matikan() {
  F=$1; [ -f $F ] || return 0
  n=$(grep -cE "$PAT" $F)
  [ "$n" -gt 0 ] || { ui_print "  $2: log sudah bersih"; return 0; }
  cp -f $F /tmp/bp.bak
  sed -E "s/$PAT/#vayu-off#&/" /tmp/bp.bak > /tmp/bp.new || abort "sed gagal"
  [ "$(wc -l < /tmp/bp.new)" -eq "$(wc -l < /tmp/bp.bak)" ] || abort "hasil aneh, dibatalkan"
  cat /tmp/bp.new > $F; rm -f /tmp/bp.new /tmp/bp.bak
  ui_print "  $2: $n baris log dimatikan"
}
pasang() {
  for m in /$1 /mnt/$1 /system_root; do umount $m 2>/dev/null; done
  B=/dev/block/mapper/$1; [ -e $B ] || B=/dev/block/bootdevice/by-name/$1
  [ -e $B ] || abort "partisi $1 tidak ditemukan"
  blockdev --setrw $B 2>/dev/null
  N=/tmp/p646; mkdir -p $N; umount $N 2>/dev/null
  mount -t ext4 -o rw $B $N || abort "gagal mount $1 (rw)"
}
ui_print "One UI 8 vayu - patch 6.46: lebih ringan"
T=/tmp/p646z; rm -rf $T; mkdir -p $T
unzip -o "$ZIP" 'vayu/*' -d $T >/dev/null 2>&1 || abort "gagal membuka zip"
pasang system
S=$N/system; [ -d $S/apex ] || S=$N
grep -q 'ro.build.version.oneui' $S/build.prop 2>/dev/null || { umount $N; abort "ini bukan system One UI port"; }
matikan $S/build.prop system
if [ -d $S/priv-app/SamsungDeviceHealthManagerService ]; then
  rm -rf $S/priv-app/SamsungDeviceHealthManagerService; ui_print "  - SDHMS dihapus"
else ui_print "  - SDHMS sudah tidak ada"; fi
cp -f $T/vayu/vayu_ringan.rc $S/etc/init/vayu_ringan.rc || { umount $N; abort "salin rc gagal"; }
chmod 0644 $S/etc/init/vayu_ringan.rc; chown 0:0 $S/etc/init/vayu_ringan.rc
chcon u:object_r:system_file:s0 $S/etc/init/vayu_ringan.rc
ui_print "  + stop atfwd, ss_conn_daemon2, fps_hal"
sync; umount $N
pasang vendor
matikan $N/build.prop vendor
if [ -d $N/app/GFTest ]; then rm -rf $N/app/GFTest; ui_print "  - GFTest (tes Goodix) dihapus"
else ui_print "  - GFTest sudah tidak ada"; fi
sync; umount $N
rm -rf $T
MI=/dev/block/bootdevice/by-name/misc
[ -e $MI ] && dd if=/dev/zero of=$MI bs=832 count=1 conv=notrunc 2>/dev/null
ui_print "Selesai. Reboot System (boot pertama agak lama)."
exit 0
