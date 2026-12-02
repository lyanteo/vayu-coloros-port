#!/sbin/sh
# One UI 8 vayu - patch 6.54: About phone gaya ColorOS 16 (kartu banner wallpaper blur + "One UI").
#  SecSettings.apk dirakit ulang DI HP dari APK asli + potongan baru (tanda tangan asli dipertahankan).
#  classes4.dex: panggil com.vayu.about.ColorAbout.apply(header) di DeviceInfoHeaderPreferenceController
#  classes5.dex: kode tampilan (dibungkus try/catch -> kalau gagal, tampilan Samsung asli)
#  Backup APK asli: /sdcard/vayu_backup/SecSettings.apk.orig (dipakai pembatal 6.54).
ORI_SIZE=114992240; ORI_MD5=6088f996a61ae5b250762142262b2f6f; NEW_SIZE=115250346; NEW_MD5=fb3787511f6f3bd272975a675e0d336e
C4_HDR=25001856; C4_END=33338944; LAST_END=114096465; SIG_START=114098176; CD_OFF=114102272
OUTFD="/proc/self/fd/$2"; ZIP="$3"
ui_print() { echo "ui_print $1" >> "$OUTFD"; echo "ui_print" >> "$OUTFD"; }
N=/tmp/p654; T=/tmp/p654z
bersih() { rm -rf $T; rm -f $BK/work.apk 2>/dev/null; umount $N 2>/dev/null; }
abort() { ui_print "GAGAL: $1"; ui_print "Tidak ada yang diubah."; bersih; exit 1; }
md5() { md5sum "$1" | cut -d' ' -f1; }
ui_print "One UI 8 vayu - patch 6.54: About phone gaya ColorOS"
# penyimpanan internal untuk backup + rakit
mount /data 2>/dev/null
BK=/data/media/0/vayu_backup
mkdir -p $BK 2>/dev/null && touch $BK/.t 2>/dev/null || abort "penyimpanan internal tidak bisa ditulis (data terenkripsi?)"
rm -f $BK/.t
rm -rf $T; mkdir -p $T
unzip -o "$ZIP" 'vayu/*' -d $T >/dev/null 2>&1 || abort "gagal buka zip"
for m in /system /mnt/system /system_root; do umount $m 2>/dev/null; done
B=/dev/block/mapper/system; [ -e $B ] || B=/dev/block/bootdevice/by-name/system
[ -e $B ] || abort "partisi system tidak ada"
blockdev --setrw $B 2>/dev/null
mkdir -p $N; umount $N 2>/dev/null
mount -t ext4 -o rw $B $N || abort "gagal mount system (rw)"
S=$N/system; [ -d $S/apex ] || S=$N
grep -q 'ro.build.version.oneui' $S/build.prop 2>/dev/null || abort "bukan system One UI port"
A=$S/priv-app/SecSettings/SecSettings.apk
[ -f $A ] || abort "SecSettings.apk tidak ada"
CUR=$(md5 $A)
if [ "$CUR" = "$NEW_MD5" ]; then ui_print "  sudah terpasang sebelumnya"; bersih; exit 0; fi
[ "$CUR" = "$ORI_MD5" ] || abort "SecSettings.apk beda dari yang diharapkan (md5 $CUR)"
FREE=$(df -k $N | tail -1 | awk '{print $4}')
ui_print "  ruang kosong system: ${FREE} KB"
[ "$FREE" -gt 2048 ] || abort "system penuh (butuh ~2 MB)"
# backup asli
if [ ! -f $BK/SecSettings.apk.orig ] || [ "$(md5 $BK/SecSettings.apk.orig)" != "$ORI_MD5" ]; then
  cp -f $A $BK/SecSettings.apk.orig || abort "backup gagal"
  [ "$(md5 $BK/SecSettings.apk.orig)" = "$ORI_MD5" ] || abort "backup rusak"
fi
ui_print "  + backup: /sdcard/vayu_backup/SecSettings.apk.orig"
# rakit
W=$BK/work.apk; rm -f $W
head -c $C4_HDR $A > $W || abort "rakit 1"
cat $T/vayu/c4_entry.bin >> $W || abort "rakit 2"
tail -c +$((C4_END+1)) $A | head -c $((LAST_END-C4_END)) >> $W || abort "rakit 3"
cat $T/vayu/c5_entry.bin >> $W || abort "rakit 4"
tail -c +$((SIG_START+1)) $A | head -c $((CD_OFF-SIG_START)) >> $W || abort "rakit 5"
cat $T/vayu/cd_eocd.bin >> $W || abort "rakit 6"
[ "$(md5 $W)" = "$NEW_MD5" ] || abort "hasil rakit tidak cocok (md5)"
ui_print "  + APK baru dirakit & cocok"
# pasang (inode & label tetap)
cat $W > $A; sync
if [ "$(md5 $A)" != "$NEW_MD5" ]; then
  cat $BK/SecSettings.apk.orig > $A; sync
  abort "tulis ke system gagal, APK asli dikembalikan"
fi
rm -f $W
ui_print "  + SecSettings.apk diperbarui"
umount $N
# buang cache kompilasi & cache paket supaya dibaca ulang
rm -f /data/dalvik-cache/arm64/system@priv-app@SecSettings@SecSettings.apk@* 2>/dev/null
rm -rf /data/system/package_cache/* 2>/dev/null
rm -rf $T
MI=/dev/block/bootdevice/by-name/misc
[ -e $MI ] && dd if=/dev/zero of=$MI bs=832 count=1 conv=notrunc 2>/dev/null
ui_print "Selesai. Reboot System (boot pertama agak lama)."
ui_print "Buka Settings > About phone."
exit 0
