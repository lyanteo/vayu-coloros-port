#!/sbin/sh
# One UI 8 vayu - patch 6.56: A2DP offload benar-benar dimatikan (BT tidak mati saat TWS tersambung).
#  Temuan: /vendor/etc/init/hw/init.qcom.rc menjalankan
#    setprop persist.bluetooth.a2dp_offload.disabled false
#  setiap boot -> menimpa build.prop & rc 6.49. Di sini:
#   - vendor rc (etc/init/**/*.rc): baris itu diubah ke true; setprop vendor.audio.feature.a2dp_offload.enable -> false
#   - vendor build.prop: vendor.audio.feature.a2dp_offload.enable=false
#   - system/etc/init/vayu_bt_a2dp.rc: penjaga nilai (pemicu properti, setelah persist dimuat)
#  Baris vendor yang diubah ditandai komentar "# vayu-656" di atasnya supaya mudah dibatalkan.
OUTFD="/proc/self/fd/$2"; ZIP="$3"
ui_print() { echo "ui_print $1" >> "$OUTFD"; echo "ui_print" >> "$OUTFD"; }
N=/tmp/p656; T=/tmp/p656z
abort() { ui_print "GAGAL: $1"; rm -rf $T; umount $N 2>/dev/null; exit 1; }
pasang() {
  for m in /$1 /mnt/$1 /system_root; do umount $m 2>/dev/null; done
  B=/dev/block/mapper/$1; [ -e $B ] || B=/dev/block/bootdevice/by-name/$1
  [ -e $B ] || abort "partisi $1 tidak ada"
  blockdev --setrw $B 2>/dev/null; mkdir -p $N; umount $N 2>/dev/null
  mount -t ext4 -o rw $B $N || abort "gagal mount $1 (rw)"
}
tulis() { # $1 file, $2 file baru -> tulis dgn inode sama
  [ "$(wc -l < $2)" -ge "$(wc -l < $1)" ] || abort "hasil aneh pada $1"
  cat $2 > $1; rm -f $2
}
ui_print "One UI 8 vayu - patch 6.56: A2DP offload mati (BT TWS)"
rm -rf $T; mkdir -p $T
unzip -o "$ZIP" 'vayu/*' -d $T >/dev/null 2>&1 || abort "gagal buka zip"
pasang vendor
n=0
for f in $(grep -rlE 'setprop[[:space:]]+(persist\.bluetooth\.a2dp_offload\.disabled[[:space:]]+false|vendor\.audio\.feature\.a2dp_offload\.enable[[:space:]]+true)' $N/etc/init 2>/dev/null); do
  awk '/setprop[ \t]+persist\.bluetooth\.a2dp_offload\.disabled[ \t]+false/{print "    # vayu-656 asli: disabled false"; sub(/false/,"true")}
       /setprop[ \t]+vendor\.audio\.feature\.a2dp_offload\.enable[ \t]+true/{print "    # vayu-656 asli: enable true"; sub(/true/,"false")} {print}' $f > /tmp/rc.n || abort "awk gagal"
  tulis $f /tmp/rc.n; n=$((n+1)); ui_print "  rc: ${f#$N}"
done
[ $n -gt 0 ] || ui_print "  (tidak ada setprop offload di rc vendor)"
F=$N/build.prop
if grep -q '^vendor\.audio\.feature\.a2dp_offload\.enable=true' $F; then
  sed 's/^vendor\.audio\.feature\.a2dp_offload\.enable=true/vendor.audio.feature.a2dp_offload.enable=false/' $F > /tmp/bp.n; tulis $F /tmp/bp.n
  ui_print "  build.prop: audio a2dp_offload -> false"
fi
sync; umount $N
pasang system
S=$N/system; [ -d $S/apex ] || S=$N
grep -q 'ro.build.version.oneui' $S/build.prop 2>/dev/null || abort "bukan system One UI port"
cp -f $T/vayu/vayu_bt_a2dp.rc $S/etc/init/vayu_bt_a2dp.rc || abort "salin rc gagal"
chmod 0644 $S/etc/init/vayu_bt_a2dp.rc; chown 0:0 $S/etc/init/vayu_bt_a2dp.rc
chcon u:object_r:system_file:s0 $S/etc/init/vayu_bt_a2dp.rc
ui_print "  + vayu_bt_a2dp.rc (penjaga nilai)"
sync; umount $N; rm -rf $T
MI=/dev/block/bootdevice/by-name/misc
[ -e $MI ] && dd if=/dev/zero of=$MI bs=832 count=1 conv=notrunc 2>/dev/null
ui_print "Selesai. Reboot System, lalu tes TWS."
exit 0
