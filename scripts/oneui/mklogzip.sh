#!/usr/bin/env bash
# Buat zip TWRP "ambil_log": salin semua log boot One UI ke /sdcard/oneui_log/<waktu>/ (dan microSD bila ada).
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
ui_print "Mengambil log boot One UI ... (pengambil log v3)"
# 1) log sangat awal di blok mentah cache (offset 32 MiB)
B=/dev/block/bootdevice/by-name/cache
if [ -e $B ]; then
  dd if=$B of=$T/raw.bin bs=1048576 skip=32 count=12 2>/dev/null
  tr -d '\000' < $T/raw.bin | sed -n '/=== VAYU-RAWLOG uptime/,/=== VAYU-RAWLOG-END ===/p' > $T/log_awal.txt
  rm -f $T/raw.bin
  if [ -s $T/log_awal.txt ]; then ui_print "  + log_awal.txt (dari tahap init)"; else echo "KOSONG: pencatat awal tidak sempat jalan (gagal sebelum tahap init / kernel)" > $T/log_awal.txt; ui_print "  ! log awal KOSONG"; fi
fi
# 1b) hapus rekaman lama supaya log berikutnya pasti baru (tidak tertukar dengan sisa lama)
if [ -e $B ] && [ -s $T/log_awal.txt ]; then
  dd if=/dev/zero of=$B bs=1048576 seek=32 count=12 conv=notrunc 2>/dev/null && sync && ui_print "  + rekaman lama di cache dibersihkan"
fi
# 1c) info boot yang SEDANG terpasang (cmdline, ukuran kernel) untuk memastikan patch yang aktif
BT=/dev/block/bootdevice/by-name/boot
if [ -e $BT ]; then
  {
    echo "magic: $(dd if=$BT bs=1 count=8 2>/dev/null)"
    echo "cmdline: $(dd if=$BT bs=1 skip=64 count=512 2>/dev/null | tr -d '\000')"
    echo "extra:   $(dd if=$BT bs=1 skip=608 count=1024 2>/dev/null | tr -d '\000')"
    echo "md5 4MB awal: $(dd if=$BT bs=1048576 count=4 2>/dev/null | md5sum | cut -d' ' -f1)"
    echo "header v: $(dd if=$BT bs=1 skip=40 count=1 2>/dev/null | od -An -tu1 | tr -d ' ')"
  } > $T/boot_terpasang.txt 2>&1
  grep -q devkmsg $T/boot_terpasang.txt && ui_print "  + boot: v5 (log lengkap) terpasang" || ui_print "  ! boot TANPA printk.devkmsg=on (bukan boot v5)"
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
ls -la $T > $T/daftar.txt
# 4) simpan ke penyimpanan
OK=0
for d in /sdcard /data/media/0 /external_sd /sdcard1 /usb_otg; do
  if [ -d $d ] && touch $d/.oneui_tes 2>/dev/null; then
    rm -f $d/.oneui_tes; mkdir -p $d/oneui_log; cp -a $T $d/oneui_log/ && ui_print "Disimpan: $d/oneui_log/$(basename $T)" && OK=1
  fi
done
[ $OK = 1 ] || ui_print "GAGAL menyimpan: penyimpanan tidak bisa ditulis (data terenkripsi?)"
# 5) hapus perintah "boot-recovery" di misc (mode auto-recovery patch 6.16) supaya Reboot System ke One UI
MI=/dev/block/bootdevice/by-name/misc
[ -e $MI ] && dd if=/dev/zero of=$MI bs=832 count=1 conv=notrunc 2>/dev/null && ui_print "  + misc dibersihkan (Reboot System -> One UI)"
ui_print "Selesai. Kirim isi folder itu."
exit 0
EOF
( cd "$Z" && zip -q -r -9 "$OUT" . ); rm -rf "$Z"; ls -lh "$OUT"
