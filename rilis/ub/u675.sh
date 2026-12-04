ui_print "6.75 Tentang ponsel: banner gepeng, One UI tebal + Maintainer HiraTeam (termasuk 6.71)"
mnt_sys || abort "gagal mount system"
A=$S/priv-app/SecSettings/SecSettings.apk; ASLI=@SS_ASLI@; B671=@SS_B671@; B673=f71bfe7439007c56d3b6aa12fd388e6a; B674=32c8f5797ea55a7c6f18f283d8a055f2; BARU=@SS_BARU@; NCUT=@SS_NCUT@
H=$(md5sum $A | cut -c1-32)
bersih_cache() { rm -rf $S/priv-app/SecSettings/oat; data_ok && { rm -f /data/dalvik-cache/arm64/*SecSettings* 2>/dev/null; rm -rf /data/system/package_cache/* 2>/dev/null; }; }
rakit() { # $1 ekor, $2 md5 target
  data_ok || abort "/data tidak bisa dipakai"; mkdir -p $KB
  head -c $NCUT $A > $KB/ss.tmp && cat "$1" >> $KB/ss.tmp
  [ "$(md5sum $KB/ss.tmp | cut -c1-32)" = "$2" ] || { rm -f $KB/ss.tmp; abort "rakit SecSettings gagal (system tidak berubah)"; }
  cat $KB/ss.tmp > $A; rm -f $KB/ss.tmp
  [ "$(md5sum $A | cut -c1-32)" = "$2" ] || abort "tulis SecSettings gagal! Flash ulang zip ini."
  chmod 0644 $A; chcon u:object_r:system_file:s0 $A; bersih_cache; }
x 'vayu/ss_ekor_asli.bin' 'vayu/ss_ekor_baru.bin'
if [ "$MODE" = batal ]; then
  [ "$H" = $BARU ] || [ "$H" = $B673 ] || [ "$H" = $B674 ] || lewat "6.73-6.75 tidak terpasang"
  rakit /tmp/vr_x/vayu/ss_ekor_asli.bin $ASLI; ui_print "  - SecSettings asli"; selesai; exit 0
fi
[ "$H" = $BARU ] && lewat "6.75 sudah terpasang"
[ "$H" = $ASLI ] || [ "$H" = $B671 ] || [ "$H" = $B673 ] || [ "$H" = $B674 ] || abort "SecSettings beda versi ($H)"
rakit /tmp/vr_x/vayu/ss_ekor_baru.bin $BARU
ui_print "  + SecSettings (banner About + ikon kanan)"; selesai; exit 0
