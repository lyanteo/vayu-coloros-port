#!/usr/bin/env bash
# Unduh file dari pixeldrain / Google Drive / link langsung, pastikan hasilnya zip.
# Pakai: dl.sh <url> <file_keluaran>
set -euo pipefail
url="$1"; out="$2"
mkdir -p "$(dirname "$out")"
if [[ "$url" =~ pixeldrain\.com/u/([A-Za-z0-9]+) ]]; then
  url="https://pixeldrain.com/api/file/${BASH_REMATCH[1]}?download"
fi
echo "Mengunduh $url"
if [[ "$url" == *drive.google.com* ]]; then
  gid=$(echo "$url" | sed -E 's#.*/d/([^/?]+).*#\1#; s#.*[?&]id=([^&]+).*#\1#')
  gdown "https://drive.google.com/uc?id=$gid" -O "$out"
else
  aria2c -q -x 8 -s 8 --max-tries=5 --retry-wait=10 -o "$(basename "$out")" -d "$(dirname "$out")" "$url" \
    || curl -fL --retry 5 -o "$out" "$url"
fi
ls -lh "$out"
if ! file "$out" | grep -qi 'zip'; then
  echo "::error::$out bukan file zip (mungkin link dibatasi)."
  head -c 400 "$out"; exit 1
fi
