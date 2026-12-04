ui_print "6.81 vayu Island ramping (ukuran kamera asli)"
mnt_sys || abort "gagal mount system"
data_ok || abort "/data tidak bisa dipakai (decrypt dulu)"
A=$S/priv-app/SecSettings/SecSettings.apk; NC=114098176
S676=97520dddff6de1503bb6a12cba554cdd; S678=dce6423b705351e6b5a0831cd00e0c08; S679=511c80f1dd399b127bdbac537c0fb6c3; S680=4537415143164fa51a0b8bed033dcb72; BARU=@SS_BARU@
H=$(md5sum $A | cut -c1-32); x 'vayu/*'; E=/tmp/vr_x/vayu; mkdir -p $KB
rakit() { head -c $NC $A > $KB/ss.t && cat "$1" >> $KB/ss.t || abort "ruang /data kurang"
  [ "$(md5sum $KB/ss.t | cut -c1-32)" = "$2" ] || { rm -f $KB/ss.t; abort "rakit gagal (system tidak berubah)"; }
  cat $KB/ss.t > $A; rm -f $KB/ss.t
  [ "$(md5sum $A | cut -c1-32)" = "$2" ] || abort "tulis gagal! Flash ulang zip ini."
  chmod 0644 $A; chcon u:object_r:system_file:s0 $A; rm -rf $S/priv-app/SecSettings/oat
  rm -rf /data/system/package_cache/* /data/dalvik-cache/arm64/*SecSettings* 2>/dev/null; }
if [ "$MODE" = batal ]; then
  [ "$H" = $BARU ] || [ "$H" = $S678 ] || [ "$H" = $S679 ] || [ "$H" = $S680 ] || lewat "6.78-6.81 tidak terpasang"
  rakit $E/ss_ekor_676.bin $S676; ui_print "  - SecSettings 6.76"; selesai; exit 0
fi
[ "$H" = $BARU ] && lewat "6.81 sudah terpasang"
[ "$H" = $S676 ] || [ "$H" = $S678 ] || [ "$H" = $S679 ] || [ "$H" = $S680 ] || abort "SecSettings bukan 6.76-6.80 ($H)"
rakit $E/ss_ekor_baru.bin $BARU
ui_print "  + SecSettings (vayu Island)"; ui_print "Nyalakan di Settings > vayu Lab > vayu Island"; selesai; exit 0
