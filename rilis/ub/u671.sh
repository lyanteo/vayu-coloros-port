ui_print "6.71 Settings: ikon menu di kanan"
mnt_sys || abort "gagal mount system"
A=$S/priv-app/SecSettings/SecSettings.apk; ASLI=@SS_ASLI@; BARU=@SS_BARU@; NCUT=@SS_NCUT@
H=$(md5sum $A | cut -c1-32)
if [ "$MODE" = batal ]; then
  [ "$H" = $BARU ] || lewat "6.71 tidak terpasang"
  x 'vayu/ss_ekor_asli.bin'; data_ok || abort "/data tidak bisa dipakai"; mkdir -p $KB
  head -c $NCUT $A > $KB/ss.tmp && cat /tmp/vr_x/vayu/ss_ekor_asli.bin >> $KB/ss.tmp
  [ "$(md5sum $KB/ss.tmp | cut -c1-32)" = $ASLI ] || { rm -f $KB/ss.tmp; abort "rakit ulang asli gagal"; }
  rm -f $A; cat $KB/ss.tmp > $A; rm -f $KB/ss.tmp
  [ "$(md5sum $A | cut -c1-32)" = $ASLI ] || abort "tulis SecSettings gagal"
  rm -rf $S/priv-app/SecSettings/oat; ui_print "  - SecSettings asli"; selesai; exit 0
fi
[ "$H" = $BARU ] && lewat "6.71 sudah terpasang"
[ "$H" = $ASLI ] || lewat "SecSettings sudah diubah / beda versi"
x 'vayu/ss_ekor_baru.bin' 'vayu/ss_ekor_asli.bin'; data_ok || abort "/data tidak bisa dipakai"; mkdir -p $KB
head -c $NCUT $A > $KB/ss.tmp && cat /tmp/vr_x/vayu/ss_ekor_baru.bin >> $KB/ss.tmp
[ "$(md5sum $KB/ss.tmp | cut -c1-32)" = $BARU ] || { rm -f $KB/ss.tmp; abort "rakit SecSettings gagal (system tidak berubah)"; }
cp $KB/ss.tmp $KB/ss_baru.apk; rm -f $KB/ss.tmp
rm -f $A; cat $KB/ss_baru.apk > $A
if [ "$(md5sum $A | cut -c1-32)" != $BARU ]; then
  head -c $NCUT $KB/ss_baru.apk > $A; cat /tmp/vr_x/vayu/ss_ekor_asli.bin >> $A; rm -f $KB/ss_baru.apk
  abort "tulis gagal (SecSettings asli dirakit kembali)"; fi
rm -f $KB/ss_baru.apk; chmod 0644 $A; chcon u:object_r:system_file:s0 $A; rm -rf $S/priv-app/SecSettings/oat
ui_print "  + SecSettings (layout baris menu)"; selesai; exit 0
