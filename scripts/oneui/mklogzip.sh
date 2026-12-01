#!/usr/bin/env bash
# Buat zip TWRP "ambil_log" v4: kumpulkan log boot One UI + info kunci layar,
# lalu jadikan SATU arsip siap kirim (zip bila ada, selain itu tar.gz) di penyimpanan.
# Pakai: mklogzip.sh <zip_keluaran>
set -euo pipefail
OUT="$1"; Z=$(mktemp -d); mkdir -p "$Z/META-INF/com/google/android"
echo "# dummy" > "$Z/META-INF/com/google/android/updater-script"
cat > "$Z/META-INF/com/google/android/update-binary" <<'EOF'
#!/sbin/sh
OUTFD="/proc/self/fd/$2"
ui_print() { echo "ui_print $1" >> "$OUTFD"; echo "ui_print" >> "$OUTFD"; }
STAMP=$(date +%Y%m%d-%H%M%S 2>/dev/null || echo log)
T=/tmp/oneui_log_$STAMP; rm -rf $T; mkdir -p $T
ui_print "Mengambil log One UI + info kunci (pengambil log v4)"
# 1) log sangat awal di blok mentah cache (offset 32 MiB)
B=/dev/block/bootdevice/by-name/cache
if [ -e $B ]; then
  dd if=$B of=$T/raw.bin bs=1048576 skip=32 count=12 2>/dev/null
  tr -d '\000' < $T/raw.bin | sed -n '/=== VAYU-RAWLOG uptime/,/=== VAYU-RAWLOG-END ===/p' > $T/log_awal.txt
  rm -f $T/raw.bin
  if [ -s $T/log_awal.txt ]; then ui_print "  + log_awal.txt (dari tahap init)"; else echo "KOSONG: pencatat awal tidak sempat jalan" > $T/log_awal.txt; ui_print "  ! log awal KOSONG"; fi
fi
# 1b) bersihkan rekaman lama supaya log berikutnya pasti baru
if [ -e $B ] && [ -s $T/log_awal.txt ]; then
  dd if=/dev/zero of=$B bs=1048576 seek=32 count=12 conv=notrunc 2>/dev/null && sync && ui_print "  + rekaman lama di cache dibersihkan"
fi
# 1c) info boot yang SEDANG terpasang
BT=/dev/block/bootdevice/by-name/boot
if [ -e $BT ]; then
  {
    echo "magic: $(dd if=$BT bs=1 count=8 2>/dev/null)"
    echo "cmdline: $(dd if=$BT bs=1 skip=64 count=512 2>/dev/null | tr -d '\000')"
    echo "extra:   $(dd if=$BT bs=1 skip=608 count=1024 2>/dev/null | tr -d '\000')"
    echo "md5 4MB awal: $(dd if=$BT bs=1048576 count=4 2>/dev/null | md5sum | cut -d' ' -f1)"
  } > $T/boot_terpasang.txt 2>&1
fi
# 2) log /cache/oneui_log dan /metadata/oneui_log
for m in /cache /metadata; do
  mountpoint -q $m 2>/dev/null || mount $m 2>/dev/null
  if [ -d $m/oneui_log ]; then mkdir -p $T$m; cp -a $m/oneui_log/. $T$m/ 2>/dev/null && ui_print "  + $m/oneui_log"; fi
done
# 3) pstore & info recovery
[ -d /sys/fs/pstore ] && { mkdir -p $T/pstore; cp -a /sys/fs/pstore/. $T/pstore/ 2>/dev/null; }
cat /proc/cmdline > $T/cmdline_recovery.txt 2>/dev/null
getprop ro.boot.bootreason > $T/bootreason.txt 2>/dev/null
cat /sys/fs/pstore/* 2>/dev/null | tail -c 200000 > $T/pstore_gabung.txt
# 3b) INFO KUNCI LAYAR (butuh /data terdekripsi). Hanya pengaturan kunci, BUKAN sandi.
mount /data 2>/dev/null
if [ -f /data/system/locksettings.db ]; then
  mkdir -p $T/info_kunci_layar
  cp -f /data/system/locksettings.db* $T/info_kunci_layar/ 2>/dev/null
  ls -la /data/system/locksettings.db* /data/system_de/0/spblob/ /data/system/*.key /data/system/gatekeeper* > $T/info_kunci_layar/daftar.txt 2>&1
  ls -la /data/system/users/0/ >> $T/info_kunci_layar/daftar.txt 2>&1
  ui_print "  + info_kunci_layar (pengaturan kunci saja)"
else
  mkdir -p $T/info_kunci_layar; echo "GAGAL: /data belum terdekripsi / file tidak ada" > $T/info_kunci_layar/daftar.txt
  ui_print "  ! info kunci dilewati (/data belum terdekripsi)"
fi
ls -la $T > $T/daftar.txt
# 4) JADIKAN SATU ARSIP di penyimpanan (zip bila ada; selain itu tar.gz)
DEST=""
for d in /sdcard /data/media/0 /external_sd /sdcard1 /usb_otg; do
  if [ -d $d ] && touch $d/.oneui_tes 2>/dev/null; then rm -f $d/.oneui_tes; DEST=$d; break; fi
done
if [ -z "$DEST" ]; then ui_print "GAGAL: penyimpanan tidak bisa ditulis (data terenkripsi?)"; else
  A=""
  if command -v zip >/dev/null 2>&1; then
    A=$DEST/oneui_log_$STAMP.zip; ( cd /tmp && zip -q -r -1 $A oneui_log_$STAMP ) && ui_print "ZIP dibuat" || A=""
  fi
  if [ -z "$A" ]; then
    A=$DEST/oneui_log_$STAMP.tar.gz
    ( cd /tmp && tar -cf - oneui_log_$STAMP | gzip > $A ) 2>/dev/null && ui_print "tar.gz dibuat" || A=""
  fi
  if [ -n "$A" ] && [ -s "$A" ]; then
    chmod 0666 $A 2>/dev/null
    ui_print "SIAP KIRIM: $A"
  else
    # cadangan: salin folder kalau pengarsipan gagal
    mkdir -p $DEST/oneui_log; cp -a $T $DEST/oneui_log/ && ui_print "Arsip gagal; folder disalin: $DEST/oneui_log/$(basename $T)"
  fi
fi
# 5) bersihkan misc supaya Reboot System -> One UI
MI=/dev/block/bootdevice/by-name/misc
[ -e $MI ] && dd if=/dev/zero of=$MI bs=832 count=1 conv=notrunc 2>/dev/null && ui_print "  + misc dibersihkan"
ui_print "Selesai. Kirim satu file arsip tadi."
exit 0
EOF
( cd "$Z" && zip -q -r -9 "$OUT" . ); rm -rf "$Z"; ls -lh "$OUT"
