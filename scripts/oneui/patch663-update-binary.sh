#!/sbin/sh
# One UI 8 vayu - patch 6.63: tombol VoLTE (dan Panggilan Wi-Fi Telkomsel) di Pengaturan.
#  CarrierConfig AOSP: aset operator Indonesia hanya berisi smsToMmsTextThreshold -> carrier_volte_available_bool
#  false -> menu VoLTE disembunyikan. Ditambah: volte/vt available, editable & tidak disembunyikan
#  (Telkomsel 787 + wfc, Indosat 1537/789, XL 788, Smartfren 1978). Asli disimpan *.vayu663
OUTFD="/proc/self/fd/$2"; ZIP="$3"
ui_print() { echo "ui_print $1" >> "$OUTFD"; echo "ui_print" >> "$OUTFD"; }
M=/tmp/p663s; T=/tmp/p663
abort() { ui_print "GAGAL: $1"; rm -rf $T; umount $M 2>/dev/null; exit 1; }
ui_print "One UI 8 vayu - patch 6.63: menu VoLTE (CarrierConfig)"
rm -rf $T; mkdir -p $T; unzip -o "$ZIP" 'vayu/*' -d $T >/dev/null 2>&1 || abort "gagal buka zip"
B=/dev/block/mapper/system; [ -e $B ] || B=/dev/block/bootdevice/by-name/system
for m in /system_root /system /mnt/system; do umount $m 2>/dev/null; done
blockdev --setrw $B 2>/dev/null; mkdir -p $M; umount $M 2>/dev/null
mount -t ext4 -o rw $B $M || abort "gagal mount system (rw)"
S=$M/system; [ -d $S/apex ] || S=$M
grep -q 'ro.build.version.oneui' $S/build.prop 2>/dev/null || abort "bukan system One UI port"
D=$S/system_ext/priv-app/CarrierConfig; A=$D/CarrierConfig.apk
[ -f $A ] || abort "CarrierConfig.apk tidak ada"
[ -f $A.vayu663 ] && abort "6.63 sudah terpasang"
[ "$(md5sum $A | cut -c1-32)" = 5b5159ee8ac74b8d73f2568629819457 ] || abort "CarrierConfig beda versi (tidak dipatch)"
[ "$(md5sum $T/vayu/CarrierConfig.apk | cut -c1-32)" = 69cb3c35096e6c7530e23926c6d97004 ] || abort "file patch rusak"
cp -p $A $A.vayu663 || abort "backup gagal"
cat $T/vayu/CarrierConfig.apk > $A || { cat $A.vayu663 > $A; abort "tulis gagal (dikembalikan)"; }
if [ -d $D/oat ]; then mv $D/oat $D/oat.vayu663; ui_print "  oat lama dinonaktifkan"; fi
ui_print "  + CarrierConfig.apk (VoLTE operator Indonesia)"
sync; umount $M; rm -rf $T
MI=/dev/block/bootdevice/by-name/misc
[ -e $MI ] && dd if=/dev/zero of=$MI bs=832 count=1 conv=notrunc 2>/dev/null
ui_print "Selesai. Reboot, cek Pengaturan > Koneksi > Jaringan seluler."
exit 0
