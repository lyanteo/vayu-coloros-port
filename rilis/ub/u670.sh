ui_print "6.70 Side button (services.jar, Knox Guard palsu)"
mnt_sys || abort "gagal mount system"
J=$S/framework/services.jar; ASLI=9645258b8a0b5dd68139d4d38546f1bc; BARU=63bfaf7c6cfce63957f8faf4c18417e6
oat() { for f in $S/framework/oat/arm64/services.odex $S/framework/oat/arm64/services.vdex $S/framework/oat/arm64/services.art; do [ -f $f$1 ] && mv $f$1 $f$2; done; }
H=$(md5sum $J | cut -c1-32)
if [ "$MODE" = batal ]; then
  [ "$H" = $BARU ] || lewat "6.70 tidak terpasang"
  printf '\270\331\143\251' | dd of=$J bs=1 seek=14 conv=notrunc 2>/dev/null
  printf '\171\210\273\151' | dd of=$J bs=1 seek=9874964 conv=notrunc 2>/dev/null
  printf '\012' | dd of=$J bs=1 seek=13956040 conv=notrunc 2>/dev/null
  printf '\012' | dd of=$J bs=1 seek=13978900 conv=notrunc 2>/dev/null
  printf '\270\331\143\251' | dd of=$J bs=1 seek=25376026 conv=notrunc 2>/dev/null
  [ "$(md5sum $J | cut -c1-32)" = $ASLI ] || abort "pemulihan services.jar gagal"
  oat .vayu670 ""; ui_print "  - services.jar asli"; selesai; exit 0
fi
[ "$H" = $BARU ] && lewat "6.70 sudah terpasang"
[ "$H" = $ASLI ] || abort "services.jar beda versi"
  printf '\201\205\110\376' | dd of=$J bs=1 seek=14 conv=notrunc 2>/dev/null
  printf '\211\210\310\334' | dd of=$J bs=1 seek=9874964 conv=notrunc 2>/dev/null
  printf '\022' | dd of=$J bs=1 seek=13956040 conv=notrunc 2>/dev/null
  printf '\022' | dd of=$J bs=1 seek=13978900 conv=notrunc 2>/dev/null
  printf '\201\205\110\376' | dd of=$J bs=1 seek=25376026 conv=notrunc 2>/dev/null
[ "$(md5sum $J | cut -c1-32)" = $BARU ] || { 
  printf '\270\331\143\251' | dd of=$J bs=1 seek=14 conv=notrunc 2>/dev/null
  printf '\171\210\273\151' | dd of=$J bs=1 seek=9874964 conv=notrunc 2>/dev/null
  printf '\012' | dd of=$J bs=1 seek=13956040 conv=notrunc 2>/dev/null
  printf '\012' | dd of=$J bs=1 seek=13978900 conv=notrunc 2>/dev/null
  printf '\270\331\143\251' | dd of=$J bs=1 seek=25376026 conv=notrunc 2>/dev/null
  abort "patch services.jar gagal (dikembalikan)"; }
oat "" .vayu670; ui_print "  + services.jar (13 byte)"; selesai; exit 0
