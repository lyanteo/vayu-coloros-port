#!/usr/bin/env bash
# Bungkus perubahan kecil jadi zip patch TWRP (tanpa flash ulang super).
# Pakai: mkpatch.sh stage <folder_kerja> <P> <root_image_terpasang>   (saat image P masih ter-mount)
#        mkpatch.sh pack  <folder_kerja> <zip_keluaran> <judul>
# Folder kerja berisi, per partisi P (system|vendor):
#   P.changed  : path relatif root image yang ditambah/diganti
#   P.delete   : path relatif yang dihapus
#   P.links    : "path|target" symlink yang dibuat
set -euo pipefail
CMD="$1"; W="$2"
Z="$W/zip"; mkdir -p "$Z/META-INF/com/google/android"
if [[ "$CMD" == stage ]]; then
  P="$3"; R="$4"
  : > "$Z/$P.meta"
  if [[ -s "$W/$P.changed" ]]; then
    sort -u "$W/$P.changed" | while IFS= read -r f; do
      [[ -z "$f" ]] && continue
      mkdir -p "$Z/${P}_img/$(dirname "$f")"
      cp -f "$R/$f" "$Z/${P}_img/$f"
      mode=$(stat -c %a "$R/$f"); own=$(stat -c %u:%g "$R/$f")
      lab=$(getfattr -n security.selinux --only-values "$R/$f" 2>/dev/null | tr -d '\0' || true)
      echo "$f|$mode|$own|${lab:-u:object_r:system_file:s0}" >> "$Z/$P.meta"
    done
  fi
  if [[ -s "$W/$P.delete" ]]; then sort -u "$W/$P.delete" > "$Z/$P.delete"; fi
  if [[ -s "$W/$P.links" ]]; then cp "$W/$P.links" "$Z/$P.links"; fi
  [[ -s "$Z/$P.meta" ]] || rm -f "$Z/$P.meta"
  echo "patch $P: $(ls "$Z" | grep -c "^$P\.") daftar"
  exit 0
fi
OUTZIP="$3"; TITLE="$4"
[[ -f "$W/boot.img" ]] && cp -f "$W/boot.img" "$Z/boot.img"

cat > "$Z/META-INF/com/google/android/update-binary" <<'EOF'
#!/sbin/sh
OUTFD="/proc/self/fd/$2"; ZIP="$3"
ui_print() { echo "ui_print $1" >> "$OUTFD"; echo "ui_print" >> "$OUTFD"; }
abort() { ui_print "GAGAL: $1"; exit 1; }
DEVNAME=$(getprop ro.product.device); [ -z "$DEVNAME" ] && DEVNAME=$(getprop ro.build.product)
case "$DEVNAME" in vayu|bhima) ;; *) abort "khusus POCO X3 Pro (vayu), terdeteksi: $DEVNAME";; esac
T=/tmp/oneui_patch; rm -rf $T; mkdir -p $T; cd $T || abort "tmp"
unzip -o "$ZIP" >/dev/null 2>&1 || abort "gagal membuka zip"
ui_print "__TITLE__"
for P in system vendor; do
  [ -f $T/$P.meta ] || [ -f $T/$P.delete ] || [ -f $T/$P.links ] || continue
  BLK=/dev/block/mapper/$P
  [ -e $BLK ] || BLK=/dev/block/bootdevice/by-name/$P
  [ -e $BLK ] || abort "partisi $P tidak ditemukan"
  for m in /$P /system_root /mnt/$P; do umount $m 2>/dev/null; done
  blockdev --setrw $BLK 2>/dev/null
  M=/tmp/pm_$P; mkdir -p $M; umount $M 2>/dev/null
  mount -t ext4 -o rw $BLK $M || abort "gagal mount $P (rw)"
  ui_print "Menambal $P ..."
  if [ -f $T/$P.delete ]; then
    while IFS= read -r f; do [ -n "$f" ] && rm -rf "$M/$f" && ui_print "  - $f"; done < $T/$P.delete
  fi
  if [ -f $T/$P.meta ]; then
    while IFS='|' read -r f mode own lab; do
      [ -n "$f" ] || continue
      mkdir -p "$M/$(dirname "$f")"
      cp -f "$T/${P}_img/$f" "$M/$f" || abort "salin $f"
      chmod "$mode" "$M/$f"; chown "$own" "$M/$f"; chcon "$lab" "$M/$f" 2>/dev/null
      ui_print "  + $f"
    done < $T/$P.meta
  fi
  if [ -f $T/$P.links ]; then
    while IFS='|' read -r f tgt; do
      [ -n "$f" ] || continue
      rm -f "$M/$f"; ln -s "$tgt" "$M/$f"; chcon -h u:object_r:system_file:s0 "$M/$f" 2>/dev/null
      ui_print "  ~ $f -> $tgt"
    done < $T/$P.links
  fi
  sync; umount $M
done
if [ -f $T/boot.img ]; then
  ui_print "Menulis boot ..."
  dd if=$T/boot.img of=/dev/block/bootdevice/by-name/boot bs=4194304 2>/dev/null || abort "menulis boot"
  sync
fi
rm -rf $T
ui_print "Selesai. Reboot System (tidak perlu Format Data)."
ui_print "Kalau masih bootloop: TWRP > File Manager > /cache/oneui_log/"
exit 0
EOF
sed -i "s|__TITLE__|$TITLE|" "$Z/META-INF/com/google/android/update-binary"
echo "# dummy" > "$Z/META-INF/com/google/android/updater-script"
( cd "$Z" && zip -q -r -9 "$OUTZIP" . )
rm -rf "$Z"
ls -lh "$OUTZIP"
