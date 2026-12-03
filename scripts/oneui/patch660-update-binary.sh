#!/sbin/sh
# One UI 8 vayu - patch 6.60: suara TWS keluar di TWS (bukan speaker).
#  audio_policy_configuration(_sec).xml MIUI menaruh A2DP di modul primary sebagai offload QTI
#  (port encoded). Offload sudah dimatikan -> tidak ada modul untuk A2DP software -> suara ke speaker.
#  Patch: hapus 3 devicePort + 3 route A2DP offload dari primary, tambah modul "bluetooth"
#  (vayu_bt_audio_policy_configuration.xml, HAL BT Samsung dari 6.58). Backup *.vayu660.
OUTFD="/proc/self/fd/$2"; ZIP="$3"
ui_print() { echo "ui_print $1" >> "$OUTFD"; echo "ui_print" >> "$OUTFD"; }
N=/tmp/p660; T=/tmp/p660z
abort() { ui_print "GAGAL: $1"; rm -rf $T; umount $N 2>/dev/null; exit 1; }
pasang() {
  for m in /$1 /mnt/$1 /system_root; do umount $m 2>/dev/null; done
  B=/dev/block/mapper/$1; [ -e $B ] || B=/dev/block/bootdevice/by-name/$1
  [ -e $B ] || abort "partisi $1 tidak ada"
  blockdev --setrw $B 2>/dev/null; mkdir -p $N; umount $N 2>/dev/null
  mount -t ext4 -o rw $B $N || abort "gagal mount $1 (rw)"
}
ui_print "One UI 8 vayu - patch 6.60: rute audio A2DP ke TWS"
rm -rf $T; mkdir -p $T
unzip -o "$ZIP" 'vayu/*' -d $T >/dev/null 2>&1 || abort "gagal buka zip"
P=$T/vayu
pasang vendor
L=$N/etc/vayu660.list
[ -f $N/etc/vayu658.list ] || abort "6.58 belum terpasang - flash 6.58 dulu"
[ -f $L ] && abort "6.60 sudah terpasang"
[ -f $N/lib/hw/audio.bluetooth.default.so ] || abort "audio.bluetooth.default.so tidak ada"
# proses semua file dulu ke /tmp, baru tulis kalau semua lolos
X=""
for f in $N/etc/audio_policy_configuration_sec.xml $N/etc/audio_policy_configuration.xml; do
  [ -f $f ] || continue
  grep -q 'vayu_bt_audio_policy_configuration' $f && abort "${f#$N} sudah berisi modul bluetooth"
  awk -f $P/ap660.awk $f > /tmp/$(basename $f).n 2>/tmp/ap.err || abort "${f#$N}: $(cat /tmp/ap.err)"
  X="$X $f"
done
[ -n "$X" ] || abort "audio_policy_configuration tidak ditemukan"
: > $L
for f in $X; do
  cp -p $f $f.vayu660; cat /tmp/$(basename $f).n > $f; rm -f /tmp/$(basename $f).n
  echo "xml $f" >> $L; ui_print "  policy: ${f#$N} (3 port + 3 rute A2DP offload -> modul bluetooth)"
done
d=$N/etc/vayu_bt_audio_policy_configuration.xml
if [ ! -f $d ]; then cp $P/vayu_bt_audio_policy_configuration.xml $d; chmod 0644 $d; chown 0:0 $d; chcon u:object_r:vendor_configs_file:s0 $d; echo "new $d" >> $L; fi
chcon u:object_r:vendor_configs_file:s0 $L
sync; umount $N; rm -rf $T
MI=/dev/block/bootdevice/by-name/misc
[ -e $MI ] && dd if=/dev/zero of=$MI bs=832 count=1 conv=notrunc 2>/dev/null
ui_print "Selesai. Reboot, cek speaker, lalu tes TWS."
ui_print "Bermasalah: flash pembatal 6.60."
exit 0
