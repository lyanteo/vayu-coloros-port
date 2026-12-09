#!/usr/bin/env bash
# Bangun zip patch 3 (pasang & hapus). Butuh Magisk apk untuk magiskboot + busybox arm64.
set -euo pipefail
OUT="$1"; mkdir -p "$OUT"; T=$(mktemp -d)
MURL=$(curl -fsSL https://api.github.com/repos/topjohnwu/Magisk/releases/latest | python3 -c "import json,sys;print([a['browser_download_url'] for a in json.load(sys.stdin)['assets'] if a['name'].endswith('.apk')][0])")
curl -fsSL -o "$T/m.apk" "$MURL"
mkdir -p "$T/z/bin" "$T/z/META-INF/com/google/android"
unzip -p "$T/m.apk" lib/arm64-v8a/libmagiskboot.so > "$T/z/bin/magiskboot"
unzip -p "$T/m.apk" lib/arm64-v8a/libbusybox.so > "$T/z/bin/busybox"
file "$T/z/bin/"*
D="$(cd "$(dirname "$0")" && pwd)"
cp "$D/initwrap.sh" "$T/z/initwrap.sh"; cp "$D/update-binary" "$T/z/META-INF/com/google/android/update-binary"
echo "# dummy" > "$T/z/META-INF/com/google/android/updater-script"
echo pasang > "$T/z/MODE"; (cd "$T/z" && zip -q -r -9 "$OUT/OneUI8_vayu_patch3_pralog.zip" .)
echo hapus  > "$T/z/MODE"; rm -f "$T/z/initwrap.sh"; (cd "$T/z" && zip -q -r -9 "$OUT/OneUI8_vayu_patch3_HAPUS.zip" .)
ls -lh "$OUT"; rm -rf "$T"
