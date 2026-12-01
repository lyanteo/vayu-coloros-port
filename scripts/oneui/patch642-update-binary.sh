#!/sbin/sh
# One UI 8 vayu - patch 6.42 (kecil): perbaiki MiuiCamera.apk dari 6.41 langsung di HP (tanpa unduh ulang APK).
#  6.41 meninggalkan sisa instruksi setengah di applyAsdDirtyEnable/applyLensDirtyDetect -> VerifyError -> FC.
#  Sekarang seluruh isi kedua metode = return-void + nop; checksum dex & CRC zip diperbarui.
#  (verifikasi tanda tangan aplikasi di partisi system dilewati PackageManager)
OUTFD="/proc/self/fd/$2"
ui_print() { echo "ui_print $1" >> "$OUTFD"; echo "ui_print" >> "$OUTFD"; }
abort() { ui_print "GAGAL: $1"; cd /; umount /tmp/p642s 2>/dev/null; umount /tmp/p642p 2>/dev/null; exit 1; }
chk() { [ "$(dd if=$A bs=1 skip=$1 count=$2 2>/dev/null | od -An -tx1 | tr -d ' \n')" = "$3" ]; }
ui_print "One UI 8 vayu - patch 6.42: perbaikan Kamera MIUI (VerifyError)"
for m in /system_root /system /mnt/system /product; do umount $m 2>/dev/null; done
B=/dev/block/mapper/system; [ -e $B ] || B=/dev/block/bootdevice/by-name/system
P=/dev/block/mapper/product; [ -e $P ] || P=/dev/block/bootdevice/by-name/product
blockdev --setrw $B 2>/dev/null; blockdev --setrw $P 2>/dev/null
M=/tmp/p642s; N=/tmp/p642p; mkdir -p $M $N
mount -t ext4 -o rw $B $M || abort "gagal mount system (rw)"
mount -t ext4 -o rw $P $N 2>/dev/null
S=$M/system; [ -d $S/apex ] || S=$M
A=$S/priv-app/MiuiCamera/MiuiCamera.apk; [ -f $A ] || A=$N/priv-app/MiuiCamera/MiuiCamera.apk
[ -f $A ] || abort "MiuiCamera.apk tidak ditemukan"
[ "$(wc -c < $A)" = "171180029" ] || abort "ukuran APK beda (bukan versi 6.41)"
BAD=0
chk 13009692 4 f9acebec || BAD=1
chk 13009728 24 923ccee5a20385cf9c7afddb5955cd2a91fc2ab5114f0a70 || BAD=1
chk 18061070 17 f4557110e49402000c0271305c5901020e || BAD=1
chk 18063942 17 2c567110e29402000c0271305b5901020e || BAD=1
chk 170210139 4 f9acebec || BAD=1
if [ $BAD = 1 ]; then VER_ONLY=1; BAD=0
chk 13009692 4 00e71eed || BAD=1
chk 13009728 24 d033300184d60f42f334a9016e6baca2d96ee849330ff863 || BAD=1
chk 18061070 17 0000000000000000000000000000000000 || BAD=1
chk 18063942 17 0000000000000000000000000000000000 || BAD=1
chk 170210139 4 00e71eed || BAD=1
  [ $BAD = 0 ] && { ui_print "  = sudah diperbaiki sebelumnya"; sync; umount $M; umount $N; exit 0; }
  abort "isi APK tidak cocok (bukan versi 6.41)"
fi
printf '\000\347\036\355' | dd of=$A bs=1 seek=13009692 conv=notrunc 2>/dev/null
printf '\320\063\060\001\204\326\017\102\363\064\251\001\156\153\254\242\331\156\350\111\063\017\370\143' | dd of=$A bs=1 seek=13009728 conv=notrunc 2>/dev/null
printf '\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000' | dd of=$A bs=1 seek=18061070 conv=notrunc 2>/dev/null
printf '\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000' | dd of=$A bs=1 seek=18063942 conv=notrunc 2>/dev/null
printf '\000\347\036\355' | dd of=$A bs=1 seek=170210139 conv=notrunc 2>/dev/null
BAD=0
chk 13009692 4 00e71eed || BAD=1
chk 13009728 24 d033300184d60f42f334a9016e6baca2d96ee849330ff863 || BAD=1
chk 18061070 17 0000000000000000000000000000000000 || BAD=1
chk 18063942 17 0000000000000000000000000000000000 || BAD=1
chk 170210139 4 00e71eed || BAD=1
[ $BAD = 0 ] || abort "verifikasi tulis gagal - flash ulang 6.41"
rm -rf $(dirname $A)/oat
ui_print "  + MiuiCamera.apk diperbaiki ($A)"
sync; umount $M; umount $N 2>/dev/null
MI=/dev/block/bootdevice/by-name/misc
[ -e $MI ] && dd if=/dev/zero of=$MI bs=832 count=1 conv=notrunc 2>/dev/null
ui_print "Selesai. Reboot System."
exit 0
