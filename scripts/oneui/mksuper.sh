#!/usr/bin/env bash
# Varian B: super.img utuh (raw) dikompres zstd + zip flasher TWRP kecil yang menulisnya ke /dev/block/.../super.
# super.img.zst TIDAK dimasukkan ke dalam zip (menghindari zip >4 GB); flasher mencarinya di folder yang sama.
# Pakai: mksuper.sh <out_dir> <dev_bytes> <grup_bytes> <nama> <zstd_arm64>
set -euo pipefail
O="$1"; DEV="$2"; GRP="$3"; NAME="$4"; ZARM="$5"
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
for v in dtbo vbmeta vbmeta_system; do [[ -f "$O/$v.img" ]] && cp "$O/$v.img" "$F/img/"; done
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
# Flasher One UI 8 -> vayu: tulis super.img.zst (di folder yang sama dengan zip ini) ke partisi super.
OUTFD="/proc/self/fd/$2"; ZIP="$3"
ui_print() { echo "ui_print $1" >> "$OUTFD"; echo "ui_print" >> "$OUTFD"; }
abort() { ui_print "GAGAL: $1"; exit 1; }
BB=$(command -v busybox || echo "")
DEVNAME=$(getprop ro.product.device); [ -z "$DEVNAME" ] && DEVNAME=$(getprop ro.build.product)
case "$DEVNAME" in vayu|bhima) ;; *) abort "zip ini khusus POCO X3 Pro (vayu), terdeteksi: $DEVNAME";; esac
DIR=$(dirname "$ZIP"); SRC="$DIR/super.img.zst"
[ -f "$SRC" ] || abort "super.img.zst tidak ada di $DIR (taruh satu folder dengan zip ini)"
BLK=/dev/block/bootdevice/by-name
[ -e "$BLK/super" ] || abort "partisi super tidak ditemukan"
T=/tmp/oneui_flash; rm -rf $T; mkdir -p $T
unzip -o "$ZIP" 'bin/*' 'img/*' -d $T >/dev/null 2>&1 || abort "gagal membuka zip"
chmod 755 $T/bin/zstd
ui_print "One UI 8 -> POCO X3 Pro (vayu) - uji coba"
ui_print "Melepas partisi..."
for m in /system_root /system /system_ext /product /vendor /odm; do umount -l $m 2>/dev/null; done
ui_print "Menulis super (3-8 menit, jangan dimatikan)..."
$T/bin/zstd -d -c --long=27 "$SRC" | dd of="$BLK/super" bs=4M 2>/dev/null || abort "menulis super"
sync
ui_print "Menulis boot, dtbo, vbmeta..."
dd if=$T/img/boot.img of=$BLK/boot bs=4M 2>/dev/null || abort "boot"
[ -f $T/img/dtbo.img ] && { dd if=$T/img/dtbo.img of=$BLK/dtbo bs=4M 2>/dev/null || abort "dtbo"; }
[ -f $T/img/vbmeta.img ] && { dd if=$T/img/vbmeta.img of=$BLK/vbmeta bs=4M 2>/dev/null || abort "vbmeta"; }
[ -f $T/img/vbmeta_system.img ] && { dd if=$T/img/vbmeta_system.img of=$BLK/vbmeta_system bs=4M 2>/dev/null || abort "vbmeta_system"; }
sync; rm -rf $T
ui_print "Selesai. WAJIB: Reboot > Recovery dulu, lalu Wipe > Format Data (ketik yes), lalu Reboot System."
ui_print "Boot pertama 5-10 menit, JANGAN restart sebelum 3 menit."
exit 0
EOF
( cd "$F" && zip -q -r -9 "../${NAME}_flasher_superimg.zip" . )
rm -rf "$F"
( cd "$O" && 7z a -bd -mx0 -v1900m "${NAME}_super.7z" super.img.zst >/dev/null && rm -f super.img.zst )
ls -lh "$O"
