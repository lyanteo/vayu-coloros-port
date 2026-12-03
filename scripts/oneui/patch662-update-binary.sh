#!/sbin/sh
# One UI 8 vayu - patch 6.62: VoLTE tidak hilang lagi (VoPS).
#  RIL QTI (vendor MIUI) melaporkan lteVopsInfo.isVopsSupported=false -> IMS Samsung mencabut registrasi
#  VoLTE ("empty service list" / "REG FAIL: VOPS_OFF"). IMS QTI di MIUI tidak mewajibkan VoPS.
#  telephony-common.jar (basis 6.27): CellularNetworkService.convertHalLteVopsSupportInfo -> nilai
#  NOT_SUPPORTED(3) diganti SUPPORTED(2). Asli disimpan framework/telephony-common.jar.vayu662
OUTFD="/proc/self/fd/$2"; ZIP="$3"
ui_print() { echo "ui_print $1" >> "$OUTFD"; echo "ui_print" >> "$OUTFD"; }
M=/tmp/p662s; T=/tmp/p662
abort() { ui_print "GAGAL: $1"; rm -rf $T; umount $M 2>/dev/null; exit 1; }
ui_print "One UI 8 vayu - patch 6.62: VoLTE (VoPS)"
rm -rf $T; mkdir -p $T; unzip -o "$ZIP" 'vayu/*' -d $T >/dev/null 2>&1 || abort "gagal buka zip"
B=/dev/block/mapper/system; [ -e $B ] || B=/dev/block/bootdevice/by-name/system
for m in /system_root /system /mnt/system; do umount $m 2>/dev/null; done
blockdev --setrw $B 2>/dev/null; mkdir -p $M; umount $M 2>/dev/null
mount -t ext4 -o rw $B $M || abort "gagal mount system (rw)"
S=$M/system; [ -d $S/apex ] || S=$M
grep -q 'ro.build.version.oneui' $S/build.prop 2>/dev/null || abort "bukan system One UI port"
J=$S/framework/telephony-common.jar
[ -f $J.vayu662 ] && abort "6.62 sudah terpasang"
[ "$(md5sum $J | cut -c1-32)" = 485ce23fdfc5b484a599b226919c392b ] || abort "telephony-common bukan versi 6.27 (tidak dipatch)"
[ "$(md5sum $T/vayu/telephony-common.jar | cut -c1-32)" = d3c520801a628a124222fab2c821bf56 ] || abort "file patch rusak"
cp -p $J $J.vayu662 || abort "backup gagal"
cat $T/vayu/telephony-common.jar > $J || { cat $J.vayu662 > $J; abort "tulis gagal (dikembalikan)"; }
ui_print "  + telephony-common.jar (VoPS dianggap didukung)"
sync; umount $M; rm -rf $T
MI=/dev/block/bootdevice/by-name/misc
[ -e $MI ] && dd if=/dev/zero of=$MI bs=832 count=1 conv=notrunc 2>/dev/null
ui_print "Selesai. Reboot (boot pertama sedikit lebih lama)."
exit 0
