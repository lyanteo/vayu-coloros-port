#!/usr/bin/env bash
# Simpan/ambil file besar (firmware) sebagai Release "sumber-*" di repo ini, supaya cukup diunduh sekali.
# Pakai: cache.sh get <tag> <file_keluaran>   -> exit 0 kalau ada di cache
#        cache.sh put <tag> <file> <judul>
# Butuh GH_TOKEN & GITHUB_REPOSITORY.
set -euo pipefail
cmd="$1"; tag="$2"; file="$3"
case "$cmd" in
  get)
    gh release view "$tag" >/dev/null 2>&1 || { echo "cache $tag: belum ada"; exit 1; }
    d="$(dirname "$file")/.cache_$tag"; mkdir -p "$d"
    echo "cache $tag: ada, mengunduh dari Release (cepat)"
    gh release download "$tag" -D "$d" -p '*.part*' --clobber
    cat $(ls "$d"/*.part* | sort -V) > "$file"; rm -rf "$d"
    if gh release download "$tag" -p md5.txt -O /tmp/c.md5 --clobber 2>/dev/null; then
      [[ "$(md5sum "$file" | cut -d' ' -f1)" == "$(cat /tmp/c.md5)" ]] || { echo "::warning::cache $tag rusak"; rm -f "$file"; exit 1; }
    fi
    ls -lh "$file" ;;
  put)
    title="${4:-$tag}"
    d="$(dirname "$file")/.put_$tag"; mkdir -p "$d"
    md5sum "$file" | cut -d' ' -f1 > "$d/md5.txt"
    split -b 1900M -d -a 2 "$file" "$d/$(basename "$file").part"
    gh release create "$tag" "$d"/* --prerelease --title "Sumber (cache): $title" \
      --notes "File sumber untuk pipeline One UI, disimpan supaya run berikutnya tidak perlu mengunduh ulang. Boleh dihapus kapan saja." \
      || echo "::warning::gagal menyimpan cache $tag"
    rm -rf "$d" ;;
esac
