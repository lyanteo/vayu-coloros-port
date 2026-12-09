#!/usr/bin/env bash
# Bungkus hasil rakit menjadi ROM zip TWRP (format OTA MIUI: dynamic_partitions_op_list + *.new.dat.br),
# lalu pecah jadi 7z (.7z.001, ...) < 2 GB supaya bisa jadi aset Release dan dibuka ZArchiver.
# Pakai: mkzip.sh <out_dir> <grup_bytes> <update-binary> <nama>
# Butuh: ~/tools/img2sdat (repo xpirt/img2sdat), brotli, zip, 7z
set -euo pipefail
O="$1"; GRP="$2"; UB="$3"; NAME="$4"
Z="$O/zip"; rm -rf "$Z"; mkdir -p "$Z/META-INF/com/google/android" "$Z/firmware-update"
PARTS=(); for p in system product vendor odm; do [[ -f "$O/$p.img" ]] && PARTS+=("$p"); done

# ---- daftar operasi partisi dinamis ----
OPL="$Z/dynamic_partitions_op_list"
{
  echo "# One UI 8 -> vayu"
  echo "remove_all_groups"
  echo "add_group qti_dynamic_partitions $GRP"
  for p in "${PARTS[@]}"; do echo "add $p qti_dynamic_partitions"; done
  for p in "${PARTS[@]}"; do echo "resize $p $(stat -c %s "$O/$p.img")"; done
} > "$OPL"
cat "$OPL"

# ---- image -> new.dat.br ----
for p in "${PARTS[@]}"; do
  echo "== $p -> $p.new.dat.br"
  python3 "${TOOLS:-$HOME/tools}/img2sdat/img2sdat.py" "$O/$p.img" -o "$Z" -v 4 -p "$p" >/dev/null
  rm -f "$O/$p.img"
  brotli -q 6 -w 24 --rm -o "$Z/$p.new.dat.br" "$Z/$p.new.dat"
  [[ -f "$Z/$p.patch.dat" ]] || : > "$Z/$p.patch.dat"
  ls -lh "$Z/$p.new.dat.br"
done

# ---- boot, dtbo, vbmeta (verifikasi dimatikan: flag AVB = 3) ----
cp "$O/boot.img" "$Z/boot.img"
[[ -f "$O/dtbo.img" ]] && cp "$O/dtbo.img" "$Z/firmware-update/dtbo.img"
for v in vbmeta vbmeta_system; do
  [[ -f "$O/$v.img" ]] || continue
  python3 - "$O/$v.img" "$Z/firmware-update/$v.img" <<'EOF'
import sys
d = bytearray(open(sys.argv[1], 'rb').read())
assert d[:4] == b'AVB0', 'bukan vbmeta'
d[120:124] = (3).to_bytes(4, 'big')   # HASHTREE_DISABLED | VERIFICATION_DISABLED
open(sys.argv[2], 'wb').write(d)
EOF
done

# ---- updater-script ----
cp "$UB" "$Z/META-INF/com/google/android/update-binary"
US="$Z/META-INF/com/google/android/updater-script"
{
  echo 'getprop("ro.product.device") == "vayu" || getprop("ro.build.product") == "vayu" || getprop("ro.product.device") == "bhima" || abort("E3004: Zip ini khusus POCO X3 Pro (vayu).");'
  echo 'ui_print("One UI 8 -> POCO X3 Pro (vayu) - uji coba");'
  echo 'ui_print("Vendor/boot: MIUI 12.5 Android 11 murni");'
  echo 'show_progress(0.100000, 5);'
  echo 'assert(update_dynamic_partitions(package_extract_file("dynamic_partitions_op_list")));'
  n=${#PARTS[@]}; i=0
  for p in "${PARTS[@]}"; do
    i=$((i+1))
    echo "ui_print(\"Menulis $p ($i/$n)...\");"
    echo "show_progress(0.$((80 / n))0000, 0);"
    echo "block_image_update(map_partition(\"$p\"), package_extract_file(\"$p.transfer.list\"), \"$p.new.dat.br\", \"$p.patch.dat\") || abort(\"E1001: gagal menulis $p.\");"
  done
  echo 'ui_print("Menulis boot, dtbo, vbmeta...");'
  echo 'package_extract_file("boot.img", "/dev/block/bootdevice/by-name/boot");'
  [[ -f "$Z/firmware-update/dtbo.img" ]] && echo 'package_extract_file("firmware-update/dtbo.img", "/dev/block/bootdevice/by-name/dtbo");'
  [[ -f "$Z/firmware-update/vbmeta.img" ]] && echo 'package_extract_file("firmware-update/vbmeta.img", "/dev/block/bootdevice/by-name/vbmeta");'
  [[ -f "$Z/firmware-update/vbmeta_system.img" ]] && echo 'package_extract_file("firmware-update/vbmeta_system.img", "/dev/block/bootdevice/by-name/vbmeta_system");'
  echo 'set_progress(1.000000);'
  echo 'ui_print("Selesai. WAJIB: Wipe > Format Data (ketik yes), lalu reboot.");'
  echo 'ui_print("Boot pertama 5-10 menit, JANGAN direstart minimal 3 menit.");'
} > "$US"
cat "$US"

# ---- zip + pecah 7z ----
( cd "$Z" && zip -q -r -0 "../$NAME.zip" . )
rm -rf "$Z"
ls -lh "$O/$NAME.zip"
md5sum "$O/$NAME.zip" | cut -d' ' -f1 > "$O/$NAME.zip.md5"
( cd "$O" && 7z a -bd -mx0 -v1900m "$NAME.7z" "$NAME.zip" >/dev/null && rm -f "$NAME.zip" )
ls -lh "$O"
