#!/usr/bin/env bash
# Bongkar zip ROM (payload.bin / super.img / *.new.dat.br / *.img) sampai ke isi partisi.
# Pakai: unpack.sh <file.zip> <folder_keluaran>
set -euo pipefail

ZIP="$1"
OUT="$2"
TOOLS="${TOOLS:-$HOME/tools}"
mkdir -p "$OUT/zip" "$OUT/img" "$OUT/fs"

echo "== Isi zip: $ZIP"
unzip -l "$ZIP" | tee "$OUT/zip_list.txt"
unzip -q -o "$ZIP" -d "$OUT/zip"
rm -f "$ZIP"   # hemat disk

Z="$OUT/zip"
I="$OUT/img"

# 1) payload.bin (OTA A/B)
PAYLOAD=$(find "$Z" -name payload.bin | head -n1 || true)
if [[ -n "$PAYLOAD" ]]; then
  echo "== payload.bin ditemukan"
  payload-dumper-go -o "$I" "$PAYLOAD"
  rm -f "$PAYLOAD"
fi

# 2) *.zst -> buka kompresi zstd
find "$Z" -name '*.zst' -print0 | while IFS= read -r -d '' f; do
  echo "== zstd: $f"; zstd -d --rm -f "$f"
done

# 3) *.new.dat.br / *.new.dat -> .img (OTA non-A/B)
find "$Z" -name '*.new.dat.br' -print0 | while IFS= read -r -d '' f; do
  echo "== brotli: $f"; brotli -d -f -o "${f%.br}" "$f" && rm -f "$f"
done
find "$Z" -name '*.new.dat' -print0 | while IFS= read -r -d '' f; do
  base="${f%.new.dat}"; name="$(basename "$base")"
  echo "== sdat2img: $name"
  python3 "$TOOLS/sdat2img.py" "$base.transfer.list" "$f" "$I/$name.img" >/dev/null
  rm -f "$f"
done

# 4) super.img (bisa sparse, bisa terpecah super.img.0, .1, ...)
SUPER_PARTS=$(find "$Z" -name 'super.img*' ! -name '*.zst' | sort -V || true)
if [[ -n "$SUPER_PARTS" ]]; then
  echo "== super ditemukan: $SUPER_PARTS"
  if [[ $(echo "$SUPER_PARTS" | wc -l) -gt 1 ]]; then
    # shellcheck disable=SC2086
    simg2img $SUPER_PARTS "$I/super.raw"
  else
    if file "$SUPER_PARTS" | grep -qi 'sparse'; then
      simg2img "$SUPER_PARTS" "$I/super.raw"
    else
      mv "$SUPER_PARTS" "$I/super.raw"
    fi
  fi
  # shellcheck disable=SC2086
  rm -f $SUPER_PARTS
  python3 "$TOOLS/lpunpack.py" --info "$I/super.raw" > "$OUT/super_info.txt" 2>&1 || true
  python3 "$TOOLS/lpunpack.py" "$I/super.raw" "$I" || echo "!! lpunpack gagal"
  rm -f "$I/super.raw"
fi

# 4b) super_empty (base OTA non-A/B) -> info ukuran super & grup partisi
SE=$(find "$Z" -name '*super_empty*.img' | head -n1 || true)
if [[ -n "$SE" ]]; then
  echo "== super_empty: $SE"
  python3 "$TOOLS/lpunpack.py" --info "$SE" > "$OUT/super_info.txt" 2>&1 || true
  cp -f "$SE" "$OUT/super_empty.img"
fi

# 5) image lain yang tergeletak di zip (images/*.img, firmware, boot, dll)
find "$Z" -name '*.img' -print0 | while IFS= read -r -d '' f; do
  mv -f "$f" "$I/" 2>/dev/null || true
done

# 6) simpan file meta penting (op list partisi dinamis, prop, dll)
mkdir -p "$OUT/meta"
find "$Z" \( -name 'dynamic_partitions_op_list' -o -name 'dynamic_partitions_info.txt' \
  -o -name 'payload_properties.txt' -o -name '*.sh' -o -name '*.bat' -o -name 'updater-script' \
  -o -name 'metadata' \) -print0 2>/dev/null | while IFS= read -r -d '' f; do
  cp -f "$f" "$OUT/meta/$(echo "${f#"$Z"/}" | tr '/' '_')" 2>/dev/null || true
done

# 7) ekstrak isi partisi logis (lewati kalau SKIP_EXTRACT=1)
[[ "${SKIP_EXTRACT:-0}" == "1" ]] && { ls -la "$I" | tee "$OUT/img_list.txt"; exit 0; }
for img in "$I"/*.img; do
  [[ -e "$img" ]] || continue
  name="$(basename "$img" .img)"
  case "$name" in
    *_b) rm -f "$img"; continue ;;
  esac
  pname="${name%_a}"
  case "$pname" in
    system|system_ext|product|vendor|odm|vendor_dlkm|odm_dlkm|system_dlkm|mi_ext|cust|my_*) ;;
    *) continue ;;
  esac
  if file "$img" | grep -qi 'sparse'; then
    simg2img "$img" "$img.raw" && mv -f "$img.raw" "$img"
  fi
  dest="$OUT/fs/$pname"
  mkdir -p "$dest"
  magic_erofs=$(od -An -tx1 -j1024 -N4 "$img" | tr -d " \n" 2>/dev/null || true)
  magic_ext4=$(od -An -tx1 -j1080 -N2 "$img" | tr -d " \n" 2>/dev/null || true)
  if [[ "$magic_erofs" == "e2e1f5e0" ]]; then
    echo "erofs" > "$dest.fstype"
    fsck.erofs --extract="$dest" --no-preserve "$img" >/dev/null 2>&1 \
      || fsck.erofs --extract="$dest" "$img" >/dev/null 2>&1 || echo "!! gagal ekstrak $pname"
  elif [[ "$magic_ext4" == "53ef" ]]; then
    echo "ext4" > "$dest.fstype"
    debugfs -R "rdump / $dest" "$img" >/dev/null 2>&1 || echo "!! gagal ekstrak $pname"
  else
    echo "unknown" > "$dest.fstype"
    echo "!! format $pname tidak dikenal"
  fi
  echo "== $pname: $(cat "$dest.fstype"), $(du -h "$img" | cut -f1)"
done

ls -la "$I" | tee "$OUT/img_list.txt"
