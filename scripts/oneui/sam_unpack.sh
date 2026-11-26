#!/usr/bin/env bash
# Bongkar firmware Samsung (zip berisi AP/BL/CP/CSC *.tar.md5) -> image partisi system-side.
# Pakai: sam_unpack.sh <firmware.zip> <folder_keluaran>
set -euo pipefail
ZIP="$1"; OUT="$2"
TOOLS="${TOOLS:-$HOME/tools}"
mkdir -p "$OUT/img" "$OUT/tmp"
echo "== Isi firmware:"; unzip -l "$ZIP" | tee "$OUT/zip_list.txt"

AP=$(unzip -Z1 "$ZIP" | grep -E '^AP_.*\.tar(\.md5)?$' | head -n1)
[[ -n "$AP" ]] || { echo "::error::AP_*.tar.md5 tidak ada di firmware"; exit 1; }
echo "$AP" | sed -E 's/^AP_([^_]+)_.*/\1/' > "$OUT/build_id.txt" || true
unzip -q -o "$ZIP" "$AP" -d "$OUT/tmp"
CSC=$(unzip -Z1 "$ZIP" | grep -E '^CSC_.*\.tar(\.md5)?$' | head -n1 || true)
[[ -n "$CSC" ]] && unzip -q -o "$ZIP" "$CSC" -d "$OUT/tmp"
rm -f "$ZIP"

echo "== Isi AP:"; tar -tf "$OUT/tmp/$AP" | tee "$OUT/ap_list.txt"
tar -xf "$OUT/tmp/$AP" -C "$OUT/tmp" --wildcards 'super.img*' 'boot.img*' 'vendor_boot.img*' 2>/dev/null || \
  tar -xf "$OUT/tmp/$AP" -C "$OUT/tmp" --wildcards 'super.img*'
rm -f "$OUT/tmp/$AP"
if [[ -n "$CSC" ]]; then
  tar -xf "$OUT/tmp/$CSC" -C "$OUT/tmp" --wildcards 'optics.img*' 'prism.img*' 2>/dev/null || true
  rm -f "$OUT/tmp/$CSC"
fi

for f in "$OUT"/tmp/*.lz4; do [[ -e "$f" ]] || continue; lz4 -d -q --rm "$f" "${f%.lz4}"; done
SUP="$OUT/tmp/super.img"
[[ -f "$SUP" ]] || { echo "::error::super.img tidak ada di AP"; exit 1; }
if file "$SUP" | grep -qi sparse; then simg2img "$SUP" "$SUP.raw" && rm -f "$SUP" && mv "$SUP.raw" "$SUP"; fi
python3 "$TOOLS/lpunpack.py" --info "$SUP" > "$OUT/super_info.txt" 2>&1 || true
python3 "$TOOLS/lpunpack.py" "$SUP" "$OUT/img"
rm -f "$SUP"
# image CSC (fitur negara) disimpan untuk dipakai nanti
for f in optics prism; do
  [[ -f "$OUT/tmp/$f.img" ]] || continue
  if file "$OUT/tmp/$f.img" | grep -qi sparse; then simg2img "$OUT/tmp/$f.img" "$OUT/img/$f.img"; else mv "$OUT/tmp/$f.img" "$OUT/img/"; fi
done
rm -rf "$OUT/tmp"
# yang tidak dipakai dari Samsung: vendor-side
rm -f "$OUT"/img/{vendor,odm,vendor_dlkm,odm_dlkm,system_dlkm}*.img
ls -lh "$OUT/img" | tee "$OUT/img_list.txt"
