#!/usr/bin/env bash
# Varian B: super.img utuh (raw) dikompres zstd + zip flasher TWRP kecil yang menulisnya ke /dev/block/.../super.
# super.img.zst TIDAK dimasukkan ke dalam zip (menghindari zip >4 GB); flasher mencarinya di folder yang sama.
# Pakai: mksuper.sh <out_dir> <dev_bytes> <grup_bytes> <nama> <zstd_arm64> [rdswap_arm64]
# Boot: ramdisk port dipasang ke boot yang SEDANG terpasang (kernel pengguna tetap, mis. E404 4.19) lewat rdswap.
set -euo pipefail
O="$1"; DEV="$2"; GRP="$3"; NAME="$4"; ZARM="$5"; RDSW="${6:-}"
LP="$(cd "$(dirname "$0")/../.." && pwd)/tools/bin"
ARGS=()
for p in system product vendor odm; do
  [[ -f "$O/$p.img" ]] || continue
  s=$(stat -c %s "$O/$p.img")
  ARGS+=(--partition "$p:readonly:$s:qti_dynamic_partitions" --image "$p=$O/$p.img")
done
"$LP/lpmake" --metadata-size 65536 --super-name super --metadata-slots 2 \
  --device "super:$DEV" --group "qti_dynamic_partitions:$GRP" "${ARGS[@]}" --output "$O/super_raw.img"
ls -lh "$O/super_raw.img"
zstd -T0 -12 --long=27 --rm -q "$O/super_raw.img" -o "$O/super.img.zst"
ls -lh "$O/super.img.zst"
( cd "$O" && md5sum super.img.zst > super.img.zst.md5 )

# ---- zip flasher ----
F="$O/flasher"; rm -rf "$F"; mkdir -p "$F/META-INF/com/google/android" "$F/bin" "$F/img"
cp "$ZARM" "$F/bin/zstd"; chmod 755 "$F/bin/zstd"
cp "$O/boot.img" "$F/img/"
[[ -f "$O/ramdisk_port.gz" ]] && cp "$O/ramdisk_port.gz" "$F/img/"
[[ -f "$O/cmdline_port.txt" ]] && cp "$O/cmdline_port.txt" "$F/img/"
[[ -n "$RDSW" && -x "$RDSW" ]] && { cp "$RDSW" "$F/bin/rdswap"; chmod 755 "$F/bin/rdswap"; }
for v in vbmeta vbmeta_system; do [[ -f "$O/$v.img" ]] && cp "$O/$v.img" "$F/img/"; done
for v in vbmeta vbmeta_system; do
  [[ -f "$F/img/$v.img" ]] || continue
  python3 - "$F/img/$v.img" <<'EOF'
import sys
p = sys.argv[1]; d = bytearray(open(p, 'rb').read())
assert d[:4] == b'AVB0'
d[120:124] = (3).to_bytes(4, 'big')   # verifikasi dimatikan
open(p, 'wb').write(d)
EOF
done
echo "# dummy" > "$F/META-INF/com/google/android/updater-script"
cat > "$F/META-INF/com/google/android/update-binary" <<'EOF'
#!/sbin/sh
# Flasher One UI 8 vayu v6.2 (super + ramdisk + wipe metadata/data): ramdisk port ke boot terpasang (kernel tetap), lalu super.img.zst (di folder yang sama dengan zip ini) ke partisi super.
OUTFD="/proc/self/fd/$2"; ZIP="$3"
ui_print() { echo "ui_print $1" >> "$OUTFD"; echo "ui_print" >> "$OUTFD"; }
abort() { ui_print "GAGAL: $1"; exit 1; }
BB=$(command -v busybox || echo "")
DEVNAME=$(getprop ro.product.device); [ -z "$DEVNAME" ] && DEVNAME=$(getprop ro.build.product)
case "$DEVNAME" in vayu|bhima) ;; *) abort "zip ini khusus POCO X3 Pro (vayu), terdeteksi: $DEVNAME";; esac
DIR=$(dirname "$ZIP"); SRC="$DIR/super.img.zst"
ui_print "Lokasi zip: $ZIP"
if [ ! -f "$SRC" ]; then
  # recovery kadang memberi path lain (/tmp, /sideload, /sdcard1 vs /external_sd): cari sendiri
  for base in /external_sd /sdcard1 /storage/sdcard1 /mnt/media_rw /storage /usb_otg /usbstorage /sdcard /data/media/0; do
    [ -d "$base" ] || continue
    F=$(find "$base" -maxdepth 4 -name 'super.img.zst' -type f 2>/dev/null | head -n1)
    [ -n "$F" ] && { SRC=$F; DIR=$(dirname "$F"); break; }
  done
fi
[ -f "$SRC" ] || abort "super.img.zst tidak ditemukan. Cek namanya PERSIS super.img.zst (bukan .zst.zst / (1)) dan ada di microSD"
SZS=$(ls -l "$SRC" | awk '{print $5}')
ui_print "super.img.zst: $SRC ($SZS byte)"
[ "${SZS:-0}" -gt 2000000000 ] || abort "super.img.zst terlalu kecil ($SZS byte) - unduhan/ekstrak belum lengkap"
BLK=/dev/block/bootdevice/by-name
[ -e "$BLK/super" ] || abort "partisi super tidak ditemukan"
T=/tmp/oneui_flash; rm -rf $T; mkdir -p $T
unzip -o "$ZIP" 'bin/*' 'img/*' -d $T >/dev/null 2>&1 || abort "gagal membuka zip"
chmod 755 $T/bin/zstd $T/bin/rdswap 2>/dev/null
ui_print "One UI 8 -> POCO X3 Pro (vayu) v6.2 - uji coba"
ui_print "PERHATIAN: memori internal akan DIHAPUS (simpan file di microSD)"
# (1) boot DULU: kalau gagal, super belum disentuh. boot: kernel & dtbo yang terpasang DIPERTAHANKAN, hanya ramdisk diganti ramdisk port (+ cmdline log)
PRM=$(cat $T/img/cmdline_port.txt 2>/dev/null)
if [ -f "$DIR/PAKAI_BOOT_PORT" ]; then
  ui_print "PAKAI_BOOT_PORT ada: menulis boot.img port utuh (kernel MIUI)"
  dd if=$T/img/boot.img of=$BLK/boot bs=4M 2>/dev/null || abort "boot"
elif [ -x $T/bin/rdswap ] && [ -f $T/img/ramdisk_port.gz ]; then
  ui_print "Boot: kernel terpasang tetap, ramdisk diganti ramdisk port..."
  if OUT=$($T/bin/rdswap $BLK/boot $T/img/ramdisk_port.gz "$DIR/boot_sebelum_oneui.img" "$PRM" 2>&1); then
    echo "$OUT" | while IFS= read -r l; do case "$l" in cmdline:*) ;; *) ui_print "  $l";; esac; done
    ui_print "  cadangan boot lama: $DIR/boot_sebelum_oneui.img"
  else
    ui_print "  rdswap gagal: $OUT"
    abort "boot & super TIDAK diubah (ROM lama aman). Flash kernel lagi lalu ulangi, atau buat file PAKAI_BOOT_PORT di folder zip"
  fi
else
  dd if=$T/img/boot.img of=$BLK/boot bs=4M 2>/dev/null || abort "boot"
fi
ui_print "Melepas partisi..."
for m in /system_root /system /system_ext /product /vendor /odm; do umount -l $m 2>/dev/null; done
ui_print "Menulis super (3-8 menit, jangan dimatikan)..."
$T/bin/zstd -d -c --long=27 "$SRC" | dd of="$BLK/super" bs=4M 2>/dev/null || abort "menulis super"
sync
ui_print "Menulis vbmeta (verifikasi mati)..."
[ -f $T/img/vbmeta.img ] && { dd if=$T/img/vbmeta.img of=$BLK/vbmeta bs=4M 2>/dev/null || abort "vbmeta"; }
[ -f $T/img/vbmeta_system.img ] && { dd if=$T/img/vbmeta_system.img of=$BLK/vbmeta_system bs=4M 2>/dev/null || abort "vbmeta_system"; }
# (3) wipe bersih: kunci enkripsi ROM lama di /metadata + /data (tanpa decrypt). Tanpa ini vold Samsung
#     gagal membuka kunci lama -> "wiping data via recovery" -> bolak-balik logo POCO.
if [ -f "$DIR/JANGAN_FORMAT" ]; then
  ui_print "JANGAN_FORMAT ada: metadata & data TIDAK dihapus"
else
  ui_print "Menghapus kunci enkripsi lama (/metadata) dan /data..."
  MD=$BLK/metadata; UD=$BLK/userdata
  for m in /sdcard /storage/emulated /data/media /data /metadata; do umount -l $m 2>/dev/null; done
  if [ -e $MD ]; then
    dd if=/dev/zero of=$MD bs=1048576 count=16 2>/dev/null
    if command -v mke2fs >/dev/null 2>&1 && mke2fs -F -t ext4 $MD >/dev/null 2>&1; then ui_print "  metadata: diformat ext4"
    else ui_print "  metadata: dikosongkan (diformat saat boot)"; fi
  fi
  if [ -e $UD ]; then
    dd if=/dev/zero of=$UD bs=1048576 count=64 2>/dev/null
    SZ=$(blockdev --getsize64 $UD 2>/dev/null)
    [ -n "$SZ" ] && dd if=/dev/zero of=$UD bs=1048576 seek=$(( SZ/1048576 - 16 )) count=16 2>/dev/null
    OK=0
    for t in make_f2fs mkfs.f2fs; do
      command -v $t >/dev/null 2>&1 || continue
      if $t -g android -f $UD >/dev/null 2>&1 || $t -f $UD >/dev/null 2>&1; then OK=1; ui_print "  data: diformat F2FS"; break; fi
    done
    [ $OK = 1 ] || ui_print "  data: dikosongkan (diformat One UI saat boot)"
  fi
fi
sync; rm -rf $T
ui_print "Selesai. Langsung Reboot System (TIDAK perlu Format Data lagi)."
ui_print "Kalau gagal boot: Power+Vol Atas -> TWRP -> Install ambil_log_oneui_vayu.zip"
ui_print "Boot pertama 5-10 menit, JANGAN restart sebelum 3 menit."
exit 0
EOF
( cd "$F" && zip -q -r -9 "../${NAME}_flasher_superimg.zip" . )
rm -rf "$F"
( cd "$O" && 7z a -bd -mx0 -v1900m "${NAME}_super.7z" super.img.zst >/dev/null && rm -f super.img.zst )
ls -lh "$O"
