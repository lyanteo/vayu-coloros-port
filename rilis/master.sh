#!/sbin/sh
# One UI 8 vayu - paket rilis @VER@ (@MODE@). Menjalankan sub-patch satu per satu; yang sudah terpasang dilewati.
OUTFD="/proc/self/fd/$2"; ZIP="$3"
ui_print() { echo "ui_print $1" >> "$OUTFD"; echo "ui_print" >> "$OUTFD"; }
ui_print "=========================================="
ui_print " One UI 8 vayu - paket @VER@ (@MODE@)"
ui_print "=========================================="
T=/tmp/vr_master; rm -rf $T; mkdir -p $T
unzip -o "$ZIP" 'sub/*' -d $T >/dev/null 2>&1 || { ui_print "GAGAL: zip rusak"; exit 1; }
OK=0; GAGAL=""
for z in @URUTAN@; do
  f=$T/sub/$z.zip; [ -f $f ] || { GAGAL="$GAGAL $z(hilang)"; continue; }
  rm -rf $T/u; mkdir -p $T/u; unzip -o $f 'META-INF/com/google/android/update-binary' -d $T/u >/dev/null 2>&1
  ui_print " "; ui_print "[$z]"
  if MODE=@MODEVAL@ sh $T/u/META-INF/com/google/android/update-binary 3 "$2" "$f"; then OK=$((OK+1)); else GAGAL="$GAGAL $z"; fi
done
rm -rf $T
ui_print " "; ui_print "=========================================="
ui_print " Berhasil/dilewati: $OK"
[ -n "$GAGAL" ] && ui_print " Gagal:$GAGAL (lihat pesan di atas)"
ui_print " Selesai. Reboot System."
ui_print "=========================================="
exit 0
