#!/sbin/sh
# Pembatal patch 6.49/6.48: kembalikan offload & hapus rc.
OUTFD="/proc/self/fd/$2"
ui_print() { echo "ui_print $1" >> "$OUTFD"; echo "ui_print" >> "$OUTFD"; }
abort() { ui_print "GAGAL: $1"; umount /tmp/p649b 2>/dev/null; exit 1; }
unflip() {
  F=$1; [ -f $F ] || return 0; grep -qiE 'a2dp_offload' $F || return 0
  sed -e 's/^ro\.bluetooth\.a2dp_offload\.supported=false/ro.bluetooth.a2dp_offload.supported=true/' \
      -e 's/^vendor\.audio\.feature\.a2dp_offload\.enable=false/vendor.audio.feature.a2dp_offload.enable=true/' \
      -e 's/^persist\.bluetooth\.a2dp_offload\.disabled=true/persist.bluetooth.a2dp_offload.disabled=false/' \
      -e 's/^persist\.bluetooth\.samsung\.a2dp_offload\.cap=$/persist.bluetooth.samsung.a2dp_offload.cap=sbc-aptx-ssc-hifi/' \
      $F > /tmp/bpb.n || abort "sed gagal"; cat /tmp/bpb.n > $F; rm -f /tmp/bpb.n; ui_print "  $2: dikembalikan"
}
pasang() {
  for m in /$1 /mnt/$1 /system_root; do umount $m 2>/dev/null; done
  B=/dev/block/mapper/$1; [ -e $B ] || B=/dev/block/bootdevice/by-name/$1
  blockdev --setrw $B 2>/dev/null; N=/tmp/p649b; mkdir -p $N; umount $N 2>/dev/null
  mount -t ext4 -o rw $B $N || abort "gagal mount $1"
}
ui_print "Pembatal patch 6.48/6.49"
pasang system; S=$N/system; [ -d $S/apex ] || S=$N
unflip $S/build.prop system; rm -f $S/etc/init/vayu_bt_a2dp.rc
sync; umount $N
pasang vendor; unflip $N/build.prop vendor; sync; umount $N
MI=/dev/block/bootdevice/by-name/misc
[ -e $MI ] && dd if=/dev/zero of=$MI bs=832 count=1 conv=notrunc 2>/dev/null
ui_print "Selesai. Reboot System."
exit 0
