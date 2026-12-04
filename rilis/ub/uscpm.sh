ui_print "SCPM: SamsungCloudClient dikembalikan"
mnt_sys || abort "gagal mount system"
x 'vayu/scpm.list'; L=/tmp/vr_x/vayu/scpm.list; [ -s $L ] || abort "daftar SCPM rusak"
if [ "$MODE" = batal ]; then
  [ -f $S/etc/vayu_scpm.list ] || lewat "SCPM tidak terpasang"
  while read f; do rm -f "$S/$f"; done < $S/etc/vayu_scpm.list
  rm -rf $S/priv-app/SamsungCloudClient; rm -f $S/etc/vayu_scpm.list; ui_print "  - SamsungCloudClient"; selesai; exit 0
fi
[ -f $S/etc/vayu_scpm.list ] && lewat "SCPM sudah terpasang"
while read f; do [ -e "$S/$f" ] && abort "$f sudah ada di system (tidak ditimpa)"; done < $L
NEED=$(($(unzip -l "$ZIP" 'vayu/scpm/*' | tail -1 | awk '{print $1}')/1024+2048))
FREE=$(df -k $M | tail -1 | awk '{print $4}'); [ "$FREE" -gt "$NEED" ] || abort "ruang system kurang (${FREE} KB, butuh ${NEED} KB)"
x 'vayu/scpm/*' || abort "ekstrak SCPM gagal"
while read f; do mkdir -p "$(dirname "$S/$f")"; cp /tmp/vr_x/vayu/scpm/"$f" "$S/$f" || { while read g; do rm -f "$S/$g"; done < $L; abort "salin $f gagal (dibersihkan)"; }; done < $L
cp $L $S/etc/vayu_scpm.list
while read f; do d=$(dirname "$S/$f"); chmod 0755 "$d"; chmod 0644 "$S/$f"; chown 0:0 "$S/$f" "$d"; chcon u:object_r:system_file:s0 "$S/$f" "$d"; done < $L
chcon u:object_r:system_file:s0 $S/etc/vayu_scpm.list
ui_print "  + SamsungCloudClient ($(wc -l < $L) file)"; selesai; exit 0
