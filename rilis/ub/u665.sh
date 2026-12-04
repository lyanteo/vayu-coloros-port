ui_print "6.65 CNE tidak crash"
mnt_ven || abort "gagal mount vendor"
A=$V/app/CneApp/CneApp.apk; ASLI=0fa51ead293190ccb155686b21c6cfa3; BARU=e3d8b5e711a84a9b90042194124cbfd4
[ -f $A ] || lewat "CneApp tidak ada"
H=$(md5sum $A | cut -c1-32)
if [ "$MODE" = batal ]; then
  [ "$H" = $BARU ] || lewat "6.65 tidak terpasang"
  x 'vayu/cne_asli.apk'; [ "$(md5sum /tmp/vr_x/vayu/cne_asli.apk | cut -c1-32)" = $ASLI ] || abort "data pembatal rusak"
  cat /tmp/vr_x/vayu/cne_asli.apk > $A; [ -d $V/app/CneApp/oat.vayu665 ] && mv $V/app/CneApp/oat.vayu665 $V/app/CneApp/oat
  ui_print "  - CneApp asli"; selesai; exit 0
fi
[ "$H" = $BARU ] && lewat "6.65 sudah terpasang"
[ "$H" = $ASLI ] || abort "CneApp beda versi"
x 'vayu/cne.apk'; [ "$(md5sum /tmp/vr_x/vayu/cne.apk | cut -c1-32)" = $BARU ] || abort "file patch rusak"
cat /tmp/vr_x/vayu/cne.apk > $A
[ "$(md5sum $A | cut -c1-32)" = $BARU ] || { x 'vayu/cne_asli.apk'; cat /tmp/vr_x/vayu/cne_asli.apk > $A; abort "tulis gagal (dikembalikan)"; }
[ -d $V/app/CneApp/oat ] && mv $V/app/CneApp/oat $V/app/CneApp/oat.vayu665
ui_print "  + CneApp (unregisterNetworkCallback aman)"; selesai; exit 0
