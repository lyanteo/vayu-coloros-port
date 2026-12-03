#!/sbin/sh
# One UI 8 vayu - patch 6.58: audio Bluetooth (A2DP) jalur Samsung -> TWS bisa musik.
#  Temuan: stack BT Samsung hanya kenal HAL vendor.samsung.hardware.bluetooth.audio@2.x
#  (bukan android.hardware.bluetooth.audio@2.0 milik MIUI), lalu jatuh ke jalur offload -> crash.
#  Patch ini memasang provider audio BT Samsung (32-bit, dari vendor S21 FE) ke proses audio HAL:
#   - /vendor/bin/hw/android.hardware.audio.service  -> versi Samsung, DIPATCH: Sec Audio HAL tidak lagi wajib
#     (6.57 bootanim stuck karena abort "Could not register Sec Audio HIDL API"). Mendukung audio@6.0 MIUI
#     + mendaftarkan ISehBluetoothAudioProvidersFactory). Asli disimpan *.vayu658
#   - /vendor/lib: interface + session + impl Samsung; lib/hw/audio.bluetooth.default.so diganti
#   - VINTF fragment + label hwservice (hal_audio_hwservice)
#   - audio_policy_configuration*.xml: modul BT diarahkan ke modul "bluetooth" (halVersion 2.0)
#  Semua yang diubah dicatat di /vendor/etc/vayu658.list untuk pembatal.
OUTFD="/proc/self/fd/$2"; ZIP="$3"
ui_print() { echo "ui_print $1" >> "$OUTFD"; echo "ui_print" >> "$OUTFD"; }
N=/tmp/p658; T=/tmp/p658z
abort() { ui_print "GAGAL: $1"; rm -rf $T; umount $N 2>/dev/null; exit 1; }
pasang() {
  for m in /$1 /mnt/$1 /system_root; do umount $m 2>/dev/null; done
  B=/dev/block/mapper/$1; [ -e $B ] || B=/dev/block/bootdevice/by-name/$1
  [ -e $B ] || abort "partisi $1 tidak ada"
  blockdev --setrw $B 2>/dev/null; mkdir -p $N; umount $N 2>/dev/null
  mount -t ext4 -o rw $B $N || abort "gagal mount $1 (rw)"
}
ui_print "One UI 8 vayu - patch 6.58: audio BT Samsung (TWS)"
rm -rf $T; mkdir -p $T
unzip -o "$ZIP" 'vayu/*' -d $T >/dev/null 2>&1 || abort "gagal buka zip"
P=$T/vayu
pasang vendor
L=$N/etc/vayu658.list
[ -f $L ] && abort "6.58 sudah terpasang (flash pembatal dulu bila mau ulang)"
[ -f $N/etc/vayu657.list ] && abort "sisa 6.57 masih ada - flash pembatal 6.57 dulu"
# --- pemeriksaan sebelum mengubah apa pun ---
[ -f $N/bin/hw/android.hardware.audio.service ] || abort "audio service vendor tidak ada"
[ -f $N/lib/hw/android.hardware.audio@6.0-impl.so ] || abort "audio@6.0-impl 32-bit tidak ada"
[ -f $N/lib/hw/android.hardware.audio.effect@6.0-impl.so ] || abort "effect@6.0-impl 32-bit tidak ada"
ls $N/lib/hw/audio.primary.*.so >/dev/null 2>&1 || abort "audio.primary 32-bit tidak ada"
HC=$N/etc/selinux/vendor_hwservice_contexts
[ -f $HC ] || abort "vendor_hwservice_contexts tidak ada"
X=$(find $N/etc -name 'audio_policy_configuration*.xml' 2>/dev/null)
[ -n "$X" ] || abort "audio_policy_configuration tidak ditemukan"
: > $L
# --- 1. audio service ---
B=$N/bin/hw/android.hardware.audio.service
cp -p $B $B.vayu658 || abort "backup audio service gagal"
cat $P/bin/android.hardware.audio.service > $B || abort "tulis audio service gagal"
echo "bin $B" >> $L; ui_print "  audio service -> Samsung (asli: .vayu658)"
# --- 2. library ---
for f in vendor.samsung.hardware.bluetooth.audio@2.0.so vendor.samsung.hardware.bluetooth.audio@2.1.so \
         vendor.samsung.hardware.bluetooth.a2dp@1.0.so libsehbluetooth_audio_session.so \
         hw/vendor.samsung.hardware.bluetooth.audio@2.1-impl.so; do
  d=$N/lib/$f
  if [ -f $d ]; then ui_print "  (sudah ada, dilewati: lib/$f)"; continue; fi
  cp $P/lib/$f $d || abort "salin lib/$f gagal"
  chmod 0644 $d; chown 0:0 $d; chcon u:object_r:vendor_file:s0 $d
  echo "new $d" >> $L
done
d=$N/lib/hw/audio.bluetooth.default.so
if [ -f $d ]; then cp -p $d $d.vayu658; cat $P/lib/hw/audio.bluetooth.default.so > $d; echo "rep $d" >> $L
else cp $P/lib/hw/audio.bluetooth.default.so $d; chmod 0644 $d; chcon u:object_r:vendor_file:s0 $d; echo "new $d" >> $L; fi
ui_print "  + lib provider/session/HAL BT Samsung (32-bit)"
# --- 3. VINTF + hwservice label ---
mkdir -p $N/etc/vintf/manifest
d=$N/etc/vintf/manifest/vayu_sehbt_audio.xml
cp $P/vayu_sehbt_audio.xml $d; chmod 0644 $d; chcon u:object_r:vendor_configs_file:s0 $d; echo "new $d" >> $L
if ! grep -q 'ISehBluetoothAudioProvidersFactory' $HC; then
  printf '# vayu-658\nvendor.samsung.hardware.bluetooth.audio::ISehBluetoothAudioProvidersFactory u:object_r:hal_audio_hwservice:s0\n' >> $HC
  echo "hwc $HC" >> $L
fi
ui_print "  + VINTF + label hwservice"
# --- 4. audio policy ---
for x in $X; do
  awk 'BEGIN{done=0; inc=0}
    { line=$0
      if (inc) { if (line ~ /-->/) inc=0; print; next }
      if (line ~ /<!--/ && line !~ /-->/) { inc=1; print; next }
      if (line ~ /<!--/) { print; next }
      if (line ~ /href="[^"]*(a2dp_audio_policy_configuration|bluetooth_qti_audio_policy_configuration|bluetooth_audio_policy_configuration)[^"]*\.xml"/) {
        o=line; gsub(/--/,"- -",o)
        if (!done) { print "<!-- vayu-658 asli: " o " -->"
                     sub(/href="[^"]*\.xml"/, "href=\"vayu_bt_audio_policy_configuration.xml\"", line); print line; done=1 }
        else { print "<!-- vayu-658 nonaktif: " o " -->" }
        next }
      print }
    END{ if (!done) exit 3 }' $x > /tmp/ap.n
  r=$?
  if [ $r -eq 0 ]; then
    cp -p $x $x.vayu658; cat /tmp/ap.n > $x; echo "xml $x" >> $L
    dd=$(dirname $x)/vayu_bt_audio_policy_configuration.xml
    if [ ! -f $dd ]; then cp $P/vayu_bt_audio_policy_configuration.xml $dd; chmod 0644 $dd; chcon u:object_r:vendor_configs_file:s0 $dd; echo "new $dd" >> $L; fi
    ui_print "  policy: ${x#$N}"
  elif [ $r -eq 3 ]; then
    grep -q '<module name="a2dp"' $x && ui_print "  ! ${x#$N}: modul a2dp inline (tidak diubah)"
  else
    ui_print "  ! awk gagal pada ${x#$N} "
  fi
  rm -f /tmp/ap.n
done
grep -q '^xml ' $L || ui_print "  ! tidak ada include BT yang diubah - kirim isi audio_policy ke saya"
chcon u:object_r:vendor_configs_file:s0 $L
sync; umount $N; rm -rf $T
MI=/dev/block/bootdevice/by-name/misc
[ -e $MI ] && dd if=/dev/zero of=$MI bs=832 count=1 conv=notrunc 2>/dev/null
ui_print "Selesai. Reboot, cek suara speaker dulu, lalu tes TWS."
ui_print "Kalau suara hilang total: flash pembatal 6.58."
exit 0
