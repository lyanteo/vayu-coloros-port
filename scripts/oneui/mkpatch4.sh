#!/usr/bin/env bash
# Zip TWRP patch 4: tambahkan blok "semua domain permissive" ke /product/etc/selinux/product_sepolicy.cil
# di HP (tanpa flash super ulang). Boot.img (perekam log patch 3) TIDAK disentuh.
# Pakai: mkpatch4.sh <perm4.cil> <zip_keluaran>
set -euo pipefail
CIL="$1"; OUT="$2"; T=$(mktemp -d)
mkdir -p "$T/META-INF/com/google/android"
cp "$CIL" "$T/perm4.cil"
echo "# dummy" > "$T/META-INF/com/google/android/updater-script"
cat > "$T/META-INF/com/google/android/update-binary" <<'EOF'
#!/sbin/sh
OUTFD="/proc/self/fd/$2"; ZIP="$3"
ui_print() { echo "ui_print $1" >> "$OUTFD"; echo "ui_print" >> "$OUTFD"; }
abort() { ui_print "GAGAL: $1"; umount /tmp/p4m 2>/dev/null; exit 1; }
DEVNAME=$(getprop ro.product.device); [ -z "$DEVNAME" ] && DEVNAME=$(getprop ro.build.product)
case "$DEVNAME" in vayu|bhima) ;; *) abort "khusus POCO X3 Pro (vayu), terdeteksi: $DEVNAME";; esac
ui_print "One UI 8 vayu - patch 4: SELinux semua domain permissive"
T=/tmp/p4; rm -rf $T; mkdir -p $T; cd $T || abort tmp
unzip -o "$ZIP" perm4.cil >/dev/null 2>&1 || abort "gagal membuka zip"
BLK=/dev/block/mapper/product
[ -e $BLK ] || BLK=/dev/block/bootdevice/by-name/product
[ -e $BLK ] || abort "partisi product tidak ditemukan"
umount /product 2>/dev/null
blockdev --setrw $BLK 2>/dev/null
M=/tmp/p4m; mkdir -p $M; umount $M 2>/dev/null
mount -t ext4 -o rw $BLK $M || abort "gagal mount product (rw)"
F=$M/etc/selinux/product_sepolicy.cil
BK=$F.sebelum_patch4
[ -f "$F" ] || abort "product_sepolicy.cil tidak ada"
# simpan asli sekali saja; isi ditulis ulang di tempat (inode & label SELinux tetap)
[ -f "$BK" ] || cp -p "$F" "$BK" || abort "gagal backup"
cat "$BK" > "$F" || abort "gagal pulihkan"
cat $T/perm4.cil >> "$F" || abort "gagal menambah"
N=$(grep -c '^(typepermissive' $T/perm4.cil)
sync; cd /; umount $M
rm -rf $T
ui_print "  $N domain ditandai permissive"
ui_print "Selesai. Reboot System."
ui_print "Kalau masih gagal: masuk TWRP, Install ambil_log_oneui_vayu.zip"
exit 0
EOF
(cd "$T" && zip -q -r -9 "$OUT" .)
rm -rf "$T"
echo "patch 4: $OUT ($(du -h "$OUT" | cut -f1))"
