#!/sbin/sh
# One UI 8 vayu - patch 6.59 (di atas 6.58): interface offload A2DP lama Samsung.
#  6.58 membuat sesi audio BT software Samsung jalan (AAC), tapi stack BT juga memanggil
#  vendor.samsung.hardware.bluetooth.a2dp@1.0::ISehBluetoothAudioOffload -> tidak ada -> crash
#  "btAudio != nullptr". Patch ini memasang impl Samsung (32-bit, dimuat service audio 6.58)
#  + VINTF + label hwservice. Dicatat di /vendor/etc/vayu659.list.
OUTFD="/proc/self/fd/$2"; ZIP="$3"
ui_print() { echo "ui_print $1" >> "$OUTFD"; echo "ui_print" >> "$OUTFD"; }
N=/tmp/p659; T=/tmp/p659z
abort() { ui_print "GAGAL: $1"; rm -rf $T; umount $N 2>/dev/null; exit 1; }
pasang() {
  for m in /$1 /mnt/$1 /system_root; do umount $m 2>/dev/null; done
  B=/dev/block/mapper/$1; [ -e $B ] || B=/dev/block/bootdevice/by-name/$1
  [ -e $B ] || abort "partisi $1 tidak ada"
  blockdev --setrw $B 2>/dev/null; mkdir -p $N; umount $N 2>/dev/null
  mount -t ext4 -o rw $B $N || abort "gagal mount $1 (rw)"
}
ui_print "One UI 8 vayu - patch 6.59: offload A2DP Samsung (TWS)"
rm -rf $T; mkdir -p $T
unzip -o "$ZIP" 'vayu/*' -d $T >/dev/null 2>&1 || abort "gagal buka zip"
P=$T/vayu
pasang vendor
L=$N/etc/vayu659.list
[ -f $N/etc/vayu658.list ] || abort "6.58 belum terpasang - flash 6.58 dulu"
[ -f $L ] && abort "6.59 sudah terpasang"
[ -f $N/lib/vendor.samsung.hardware.bluetooth.a2dp@1.0.so ] || abort "interface a2dp@1.0 (dari 6.58) tidak ada"
HC=$N/etc/selinux/vendor_hwservice_contexts
: > $L
d=$N/lib/hw/vendor.samsung.hardware.bluetooth.a2dp@1.0-impl.so
[ -f $d ] && abort "impl a2dp@1.0 sudah ada (tidak diharapkan)"
cp "$P/lib/hw/vendor.samsung.hardware.bluetooth.a2dp@1.0-impl.so" $d || abort "salin impl gagal"
chmod 0644 $d; chown 0:0 $d; chcon u:object_r:vendor_file:s0 $d; echo "new $d" >> $L
d=$N/etc/vintf/manifest/vayu_sehbt_a2dp.xml
cp $P/vayu_sehbt_a2dp.xml $d; chmod 0644 $d; chcon u:object_r:vendor_configs_file:s0 $d; echo "new $d" >> $L
if ! grep -q 'ISehBluetoothAudioOffload' $HC; then
  printf '# vayu-659\nvendor.samsung.hardware.bluetooth.a2dp::ISehBluetoothAudioOffload u:object_r:hal_audio_hwservice:s0\n' >> $HC
  echo "hwc $HC" >> $L
fi
chcon u:object_r:vendor_configs_file:s0 $L
ui_print "  + impl offload A2DP Samsung + VINTF + label"
sync; umount $N; rm -rf $T
MI=/dev/block/bootdevice/by-name/misc
[ -e $MI ] && dd if=/dev/zero of=$MI bs=832 count=1 conv=notrunc 2>/dev/null
ui_print "Selesai. Reboot, cek speaker, lalu tes TWS."
ui_print "Bermasalah: flash pembatal 6.59 (6.58 tetap terpasang)."
exit 0
