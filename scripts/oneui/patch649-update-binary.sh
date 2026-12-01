#!/sbin/sh
# One UI 8 vayu - patch 6.49: hentikan BT crash-loop dgn TWS.
#  Penyebab: stack Samsung cari HAL audio BT (AIDL IBluetoothAudioProviderFactory
#  & Samsung ISehBluetoothAudioOffload) -> tidak ada di vendor MIUI -> btAudio null -> FATAL -> loop.
#  6.48 tak mempan krn Samsung pakai offload-nya sendiri. Di sini:
#   - kosongkan persist.bluetooth.samsung.a2dp_offload.cap (matikan offload Samsung)
#   - pertahankan offload standar mati (6.48)
#  Harapan: tidak crash lagi (BT stabil utk telepon/jam/transfer). Musik TWS mungkin
#  masih senyap sampai HAL audio BT diport (pekerjaan terpisah yg lebih besar).
OUTFD="/proc/self/fd/$2"; ZIP="$3"
ui_print() { echo "ui_print $1" >> "$OUTFD"; echo "ui_print" >> "$OUTFD"; }
abort() { ui_print "GAGAL: $1"; umount /tmp/p649 2>/dev/null; exit 1; }
flip() {
  F=$1; [ -f $F ] || return 0
  grep -qiE 'a2dp_offload' $F || return 0
  sed -e 's/^ro\.bluetooth\.a2dp_offload\.supported=true/ro.bluetooth.a2dp_offload.supported=false/' \
      -e 's/^vendor\.audio\.feature\.a2dp_offload\.enable=true/vendor.audio.feature.a2dp_offload.enable=false/' \
      -e 's/^persist\.bluetooth\.a2dp_offload\.disabled=false/persist.bluetooth.a2dp_offload.disabled=true/' \
      -e 's/^persist\.bluetooth\.samsung\.a2dp_offload\.cap=.*/persist.bluetooth.samsung.a2dp_offload.cap=/' \
      $F > /tmp/bp.n || abort "sed gagal $F"
  cat /tmp/bp.n > $F; rm -f /tmp/bp.n
  ui_print "  $2: offload (standar+samsung) dimatikan"
}
pasang() {
  for m in /$1 /mnt/$1 /system_root; do umount $m 2>/dev/null; done
  B=/dev/block/mapper/$1; [ -e $B ] || B=/dev/block/bootdevice/by-name/$1
  [ -e $B ] || abort "partisi $1 tidak ada"
  blockdev --setrw $B 2>/dev/null
  N=/tmp/p649; mkdir -p $N; umount $N 2>/dev/null
  mount -t ext4 -o rw $B $N || abort "gagal mount $1"
}
ui_print "One UI 8 vayu - patch 6.49: stop BT crash-loop"
T=/tmp/p649z; rm -rf $T; mkdir -p $T
unzip -o "$ZIP" 'vayu/*' -d $T >/dev/null 2>&1 || abort "gagal buka zip"
pasang system
S=$N/system; [ -d $S/apex ] || S=$N
grep -q 'ro.build.version.oneui' $S/build.prop 2>/dev/null || { umount $N; abort "bukan system One UI port"; }
flip $S/build.prop system
cp -f $T/vayu/vayu_bt_a2dp.rc $S/etc/init/vayu_bt_a2dp.rc || { umount $N; abort "salin rc gagal"; }
chmod 0644 $S/etc/init/vayu_bt_a2dp.rc; chown 0:0 $S/etc/init/vayu_bt_a2dp.rc
chcon u:object_r:system_file:s0 $S/etc/init/vayu_bt_a2dp.rc
ui_print "  + vayu_bt_a2dp.rc (reapply saat boot)"
sync; umount $N
pasang vendor
flip $N/build.prop vendor
sync; umount $N
rm -rf $T
MI=/dev/block/bootdevice/by-name/misc
[ -e $MI ] && dd if=/dev/zero of=$MI bs=832 count=1 conv=notrunc 2>/dev/null
ui_print "Selesai. Reboot System, tes TWS: BT harus stabil (tidak loop)."
exit 0
