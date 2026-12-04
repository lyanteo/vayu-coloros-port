ui_print "6.84 vayu Island: Liquid glass + Live Activity banyak aplikasi"
mnt_sys || abort "gagal mount system"
data_ok || abort "/data tidak bisa dipakai (decrypt dulu)"
A=$S/priv-app/SecSettings/SecSettings.apk; NC=114098176
S676=97520dddff6de1503bb6a12cba554cdd; BARU=@SS_BARU@
LAMA="dce6423b705351e6b5a0831cd00e0c08 511c80f1dd399b127bdbac537c0fb6c3 4537415143164fa51a0b8bed033dcb72 afd6d258727c55a6ef16ad973e66dad2 92712ef1393d34d8cde70c2ff7216e88 5dabb55d3517d549efb830bd37b90f3a"
H=$(md5sum $A | cut -c1-32); x 'vayu/*'; E=/tmp/vr_x/vayu; mkdir -p $KB
ada() { for k in $LAMA; do [ "$1" = $k ] && return 0; done; return 1; }
rakit() { head -c $NC $A > $KB/ss.t && cat "$1" >> $KB/ss.t || abort "ruang /data kurang"
  [ "$(md5sum $KB/ss.t | cut -c1-32)" = "$2" ] || { rm -f $KB/ss.t; abort "rakit gagal (system tidak berubah)"; }
  cat $KB/ss.t > $A; rm -f $KB/ss.t
  [ "$(md5sum $A | cut -c1-32)" = "$2" ] || abort "tulis gagal! Flash ulang zip ini."
  chmod 0644 $A; chcon u:object_r:system_file:s0 $A; rm -rf $S/priv-app/SecSettings/oat
  rm -rf /data/system/package_cache/* /data/dalvik-cache/arm64/*SecSettings* 2>/dev/null; }
if [ "$MODE" = batal ]; then
  [ "$H" = $BARU ] || ada $H || lewat "island tidak terpasang"
  rakit $E/ss_ekor_676.bin $S676; ui_print "  - SecSettings 6.76"; selesai; exit 0
fi
[ "$H" = $BARU ] && lewat "6.84 sudah terpasang"
[ "$H" = $S676 ] || ada $H || abort "SecSettings bukan 6.76-6.83 ($H)"
rakit $E/ss_ekor_baru.bin $BARU
ui_print "  + SecSettings (vayu Island + maps)"; selesai; exit 0
