ui_print "6.76 vayu Lab: spoof per aplikasi + downgrade + menu Settings"
mnt_sys || abort "gagal mount system"
data_ok || abort "/data tidak bisa dipakai (decrypt dulu)"
FW=$S/framework/framework.jar; SV=$S/framework/services.jar; SS=$S/priv-app/SecSettings/SecSettings.apk
FW_ASLI=f03fe4b8be6b54c8a568342dcd3b2973; FW_NCUT=@FW_NCUT@; FW_TAIL=@FW_TAIL@
SV_670=63bfaf7c6cfce63957f8faf4c18417e6; SV_NCUT=@SV_NCUT@; SV_BARU=@SV_BARU@
SS_NCUT=114098176; SS_675=6b68724110eaf3fe344c6dfd1e748229; SS_BARU=@SS_BARU@
m5() { md5sum "$1" | cut -c1-32; }
ekor5() { tail -c +$(($2+1)) "$1" | md5sum | cut -c1-32; }
x 'vayu/*'; E=/tmp/vr_x/vayu; mkdir -p $KB
# siapkan: $1 file, $2 ncut, $3 ekor, $4 nama tmp
siap() { head -c $2 "$1" > $KB/$4 && cat "$3" >> $KB/$4 || abort "ruang /data kurang"; }
tulis() { cat $KB/$1 > "$2" || abort "tulis $2 gagal! Flash ulang zip ini."; rm -f $KB/$1; chmod 0644 "$2"; chcon u:object_r:system_file:s0 "$2"; }

FH=$(m5 $FW); VH=$(m5 $SV); SH=$(m5 $SS)
if [ "$MODE" = batal ]; then
  [ "$(ekor5 $FW $FW_NCUT)" = $FW_TAIL ] && { siap $FW $FW_NCUT $E/fw_ekor_asli.bin fw.t; [ "$(m5 $KB/fw.t)" = $FW_ASLI ] || abort "pulih framework gagal"; tulis fw.t $FW; ui_print "  - framework.jar asli"; }
  [ "$VH" = $SV_BARU ] && { siap $SV $SV_NCUT $E/sv_ekor_asli.bin sv.t; [ "$(m5 $KB/sv.t)" = $SV_670 ] || abort "pulih services gagal"; tulis sv.t $SV; ui_print "  - services.jar 6.70"; }
  [ "$SH" = $SS_BARU ] && { siap $SS $SS_NCUT $E/ss_ekor_675.bin ss.t; [ "$(m5 $KB/ss.t)" = $SS_675 ] || abort "pulih SecSettings gagal"; tulis ss.t $SS; rm -rf $S/priv-app/SecSettings/oat; ui_print "  - SecSettings 6.75"; }
  rm -rf /data/system/package_cache/* /data/dalvik-cache/arm64/*SecSettings* 2>/dev/null
  selesai; exit 0
fi
# cek semua dulu (semua atau tidak sama sekali)
FWOK=0; [ "$(ekor5 $FW $FW_NCUT)" = $FW_TAIL ] && FWOK=1
[ $FWOK = 1 ] || [ "$FH" = $FW_ASLI ] || abort "framework.jar beda versi ($FH)"
[ "$VH" = $SV_BARU ] || [ "$VH" = $SV_670 ] || abort "services.jar bukan 6.70 ($VH)"
[ "$SH" = $SS_BARU ] || [ "$SH" = $SS_675 ] || abort "SecSettings bukan 6.75 ($SH) - flash 6.75 dulu"
F=$(df -k $M | tail -1 | awk '{print $4}'); ui_print "  ruang system: ${F} KB"
[ "$F" -gt 40000 ] || abort "system kurang ruang (butuh ~40 MB)"
if [ $FWOK = 0 ]; then siap $FW $FW_NCUT $E/fw_ekor_baru.bin fw.t; [ "$(ekor5 $KB/fw.t $FW_NCUT)" = $FW_TAIL ] || abort "rakit framework gagal"; fi
if [ "$VH" != $SV_BARU ]; then siap $SV $SV_NCUT $E/sv_ekor_baru.bin sv.t; [ "$(m5 $KB/sv.t)" = $SV_BARU ] || abort "rakit services gagal"; fi
if [ "$SH" != $SS_BARU ]; then siap $SS $SS_NCUT $E/ss_ekor_baru.bin ss.t; [ "$(m5 $KB/ss.t)" = $SS_BARU ] || abort "rakit SecSettings gagal"; fi
[ -f $KB/fw.t ] && { tulis fw.t $FW; [ "$(ekor5 $FW $FW_NCUT)" = $FW_TAIL ] || abort "cek framework gagal"; ui_print "  + framework.jar (spoof per aplikasi)"; }
[ -f $KB/sv.t ] && { tulis sv.t $SV; [ "$(m5 $SV)" = $SV_BARU ] || abort "cek services gagal"; ui_print "  + services.jar (izin downgrade)"; }
[ -f $KB/ss.t ] && { tulis ss.t $SS; [ "$(m5 $SS)" = $SS_BARU ] || abort "cek SecSettings gagal"; rm -rf $S/priv-app/SecSettings/oat; ui_print "  + SecSettings (menu vayu Lab)"; }
rm -rf /data/system/package_cache/* /data/dalvik-cache/arm64/*SecSettings* 2>/dev/null
ui_print "Selesai. Boot pertama agak lama."
selesai; exit 0
