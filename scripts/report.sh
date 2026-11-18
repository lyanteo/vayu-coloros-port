#!/usr/bin/env bash
# Buat laporan inspeksi (markdown) dari folder hasil unpack.sh
# Pakai: report.sh <judul> <folder_hasil_unpack>
set -uo pipefail

TITLE="$1"
OUT="$2"
FS="$OUT/fs"

KEYS='ro\.(system|vendor|product|system_ext|odm)?\.?build\.version\.(release|sdk|incremental|security_patch)=|ro\.build\.version\.(release|sdk)=|ro\.vndk\.version=|ro\.board\.(api_level|first_api_level)=|ro\.vendor\.api_level=|ro\.product\.first_api_level=|ro\.product\.(system|vendor|product|odm)?\.?(device|model|brand|name)=|ro\.build\.flavor=|ro\.(system|vendor|product)?\.?build\.fingerprint=|ro\.oplus\.|ro\.build\.version\.ota=|ro\.build\.display\.id='

echo "# Laporan: $TITLE"
echo
echo "## Image yang ditemukan"
echo '```'
for f in "$OUT"/img/*.img; do
  [[ -e "$f" ]] || continue
  n="$(basename "$f" .img)"; n="${n%_a}"
  printf '%-24s %8s  %s\n' "$(basename "$f")" "$(du -h "$f" | cut -f1)" "$(cat "$FS/$n.fstype" 2>/dev/null || echo '-')"
done
echo '```'

if [[ -s "$OUT/super_info.txt" ]]; then
  echo "## Info super.img"
  echo '```'; head -n 80 "$OUT/super_info.txt"; echo '```'
fi

for f in "$OUT"/meta/*dynamic_partitions*; do
  [[ -e "$f" ]] || continue
  echo "## $(basename "$f")"
  echo '```'; cat "$f"; echo '```'
done

echo "## Properti penting per partisi"
for d in "$FS"/*/; do
  p="$(basename "$d")"
  props=$(find "$d" -maxdepth 3 \( -name 'build.prop' -o -name 'default.prop' \) 2>/dev/null)
  [[ -z "$props" ]] && continue
  echo "### $p"
  echo '```'
  for bp in $props; do
    echo "# ${bp#"$FS"/}"
    grep -E "^($KEYS)" "$bp" 2>/dev/null | sort -u | head -n 60
  done
  echo '```'
done

echo "## APEX (fokus VNDK)"
echo '```'
find "$FS" -maxdepth 4 -path '*/apex/*' \( -name '*.apex' -o -name '*.capex' \) 2>/dev/null \
  | sed "s|$FS/||" | sort
echo '```'
echo "VNDK apex:"
echo '```'
find "$FS" -maxdepth 4 -name 'com.android.vndk*' 2>/dev/null | sed "s|$FS/||" || true
find "$FS" -maxdepth 4 -type d -name 'vndk*' 2>/dev/null | sed "s|$FS/||" || true
echo '```'

echo "## VINTF vendor (target-level)"
echo '```'
find "$FS" \( -path '*/etc/vintf/manifest.xml' -o -path '*/etc/vintf/manifest/*.xml' \) 2>/dev/null \
  | head -n 30 | while read -r m; do
    echo "# ${m#"$FS"/}: $(grep -o 'target-level="[^"]*"' "$m" | head -n1)"
  done
echo '```'

echo "## Ukuran isi partisi (setelah diekstrak)"
echo '```'
du -sh "$FS"/*/ 2>/dev/null | sed "s|$FS/||"
echo '```'

echo "## Fitur khusus OPPO (oplus) di system"
echo '```'
find "$FS" -maxdepth 3 -type d -iname '*oplus*' 2>/dev/null | sed "s|$FS/||" | head -n 40
echo "jumlah file *oplus* di partisi: $(find "$FS" -iname '*oplus*' 2>/dev/null | wc -l)"
echo '```'

echo "## Isi zip asli"
echo '```'; head -n 80 "$OUT/zip_list.txt"; echo '```'
