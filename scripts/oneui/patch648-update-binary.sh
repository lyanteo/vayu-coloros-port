#!/sbin/sh
# One UI 8 vayu - patch 6.48: matikan A2DP offload (perbaiki Bluetooth crash-loop dgn TWS).
#  - vendor/build.prop: ro.bluetooth.a2dp_offload.supported=false, vendor.audio.feature.a2dp_offload.enable=false
#  - system+vendor build.prop: persist.bluetooth.a2dp_offload.disabled=true
#  - system/etc/init/vayu_bt_a2dp.rc: setprop ulang saat boot (jaga-jaga)
#  Dibalik: flash pembatal / ubah nilai kembali.
OUTFD="/proc/self/fd/$2"; ZIP="$3"
ui_print() { echo "ui_print $1" >> "$OUTFD"; echo "ui_print" >> "$OUTFD"; }
abort() { ui_print "GAGAL: $1"; umount /tmp/p648 2>/dev/null; exit 1; }
flip() { # $1 = build.prop
  F=$1; [ -f $F ] || return 0
  grep -qE 'a2dp_offload' $F || return 0
  sed -e 's/^ro\.bluetooth\.a2dp_offload\.supported=true/ro.bluetooth.a2dp_offload.supported=false/' \
      -e 's/^vendor\.audio\.feature\.a2dp_offload\.enable=true/vendor.audio.feature.a2dp_offload.enable=false/' \
      -e 's/^persist\.bluetooth\.a2dp_offload\.disabled=false/persist.bluetooth.a2dp_offload.disabled=true/' \
      $F > /tmp/bp.n || abort "sed gagal $F"
  cat /tmp/bp.n > $F; rm -f /tmp/bp.n
  ui_print "  $2: offload dimatikan"
}
pasang() {
  for m in /$1 /mnt/$1 /system_root; do umount $m 2>/dev/null; done
  B=/dev/block/mapper/$1; [ -e $B ] || B=/dev/block/bootdevice/by-name/$1
  [ -e $B ] || abort "partisi $1 tidak ada"
  blockdev --setrw $B 2>/dev/null
  N=/tmp/p648; mkdir -p $N; umount $N 2>/dev/null
  mount -t ext4 -o rw $B $N || abort "gagal mount $1"
}
ui_print "One UI 8 vayu - patch 6.48: A2DP software (fix BT TWS)"
T=/tmp/p648z; rm -rf $T; mkdir -p $T
unzip -o "$ZIP" 'vayu/*' -d $T >/dev/null 2>&1 || abort "gagal buka zip"
# system
pasang system
S=$N/system; [ -d $S/apex ] || S=$N
grep -q 'ro.build.version.oneui' $S/build.prop 2>/dev/null || { umount $N; abort "bukan system One UI port"; }
flip $S/build.prop system
cp -f $T/vayu/vayu_bt_a2dp.rc $S/etc/init/vayu_bt_a2dp.rc || { umount $N; abort "salin rc gagal"; }
chmod 0644 $S/etc/init/vayu_bt_a2dp.rc; chown 0:0 $S/etc/init/vayu_bt_a2dp.rc
chcon u:object_r:system_file:s0 $S/etc/init/vayu_bt_a2dp.rc
ui_print "  + vayu_bt_a2dp.rc"
sync; umount $N
# vendor
pasang vendor
flip $N/build.prop vendor
sync; umount $N
rm -rf $T
MI=/dev/block/bootdevice/by-name/misc
[ -e $MI ] && dd if=/dev/zero of=$MI bs=832 count=1 conv=notrunc 2>/dev/null
ui_print "Selesai. Reboot System, lalu tes TWS lagi."
exit 0
