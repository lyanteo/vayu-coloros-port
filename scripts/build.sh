#!/usr/bin/env bash
# Rakit ColorOS (port sweet) di atas vendor/boot/odm vayu (port HyperOS).
# Butuh: work/base/img (vayu) dan work/port/img (ColorOS) dari unpack.sh (SKIP_EXTRACT=1).
# Pakai: sudo -E bash build.sh   (DEBUG=1 untuk mode debug)
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
W="$ROOT/work"; B="$W/base/img"; P="$W/port/img"; O="$ROOT/out"; M="$W/mnt"
LP="$ROOT/tools/bin"
DEBUG="${DEBUG:-1}"
REPORT="$ROOT/laporan-rakit.md"
mkdir -p "$O" "$M"
: > "$REPORT"
log() { echo "== $*"; echo "- $*" >> "$REPORT"; }

to_raw() { # ubah sparse -> raw bila perlu
  if file "$1" | grep -qi sparse; then simg2img "$1" "$1.raw" && mv -f "$1.raw" "$1"; fi
}
grow_ext4() { # grow_ext4 <img> <tambahan_MB>
  local img="$1" add="$2"
  to_raw "$img"
  e2fsck -fy "$img" >/dev/null 2>&1 || true
  e2fsck -fy -E unshare_blocks "$img" >/dev/null 2>&1 || true
  local sz; sz=$(stat -c %s "$img")
  truncate -s $((sz + add*1024*1024)) "$img"
  resize2fs "$img" >/dev/null 2>&1
}
shrink_ext4() {
  e2fsck -fy "$1" >/dev/null 2>&1 || true
  resize2fs -M "$1" >/dev/null 2>&1 || true
  e2fsck -fy "$1" >/dev/null 2>&1 || true
  # bulatkan ke kelipatan 4 KiB
  local sz; sz=$(stat -c %s "$1"); truncate -s $(( (sz + 4095) / 4096 * 4096 )) "$1"
}

echo "# Laporan rakit ColorOS → vayu" >> "$REPORT"
echo >> "$REPORT"
echo "Mode debug: $DEBUG" >> "$REPORT"

# ---------- 1. Partisi system dari ColorOS (apa adanya, erofs) ----------
for p in system system_ext product; do
  [[ -f "$P/$p.img" ]] || { echo "::error::$p.img tidak ada di port"; exit 1; }
  to_raw "$P/$p.img"; mv -f "$P/$p.img" "$O/$p.img"
  log "$p.img dari ColorOS: $(du -h "$O/$p.img" | cut -f1)"
done

# ---------- 2. Vendor vayu + fstab erofs ----------
cp -f "$B/vendor.img" "$O/vendor.img"
grow_ext4 "$O/vendor.img" 32
mkdir -p "$M/vendor"
mount -o loop,rw "$O/vendor.img" "$M/vendor"
for f in "$M"/vendor/etc/fstab*; do
  [[ -f "$f" ]] && python3 "$ROOT/scripts/tools.py" fstab "$f" | tee -a "$REPORT"
done

# ---------- 3. Odm: dasar vayu + isi OPLUS dari ColorOS ----------
cp -f "$B/odm.img" "$O/odm.img"
grow_ext4 "$O/odm.img" 96
mkdir -p "$M/odm" "$W/port_odm"
mount -o loop,rw "$O/odm.img" "$M/odm"
to_raw "$P/odm.img"
fsck.erofs --extract="$W/port_odm" --xattrs "$P/odm.img" >/dev/null 2>&1 \
  || fsck.erofs --extract="$W/port_odm" "$P/odm.img" >/dev/null
VAYU_ODM_FILES=$(cd "$M/odm" && find . -type f | sort)
cp -a --update=none "$W/port_odm/." "$M/odm/" 2>/dev/null || cp -a -n "$W/port_odm/." "$M/odm/"
log "odm: $(cd "$W/port_odm" && find . -type f | wc -l) file OPLUS disalin (file vayu tidak ditimpa)"
# gabung manifest & prop
if [[ -f "$W/port_odm/etc/vintf/manifest.xml" && -f "$M/odm/etc/vintf/manifest.xml" ]]; then
  python3 "$ROOT/scripts/tools.py" merge-manifest "$M/odm/etc/vintf/manifest.xml" "$W/port_odm/etc/vintf/manifest.xml" | tee -a "$REPORT"
fi
if [[ -f "$W/port_odm/etc/build.prop" && -f "$M/odm/etc/build.prop" ]]; then
  python3 "$ROOT/scripts/tools.py" merge-prop "$M/odm/etc/build.prop" "$W/port_odm/etc/build.prop" | tee -a "$REPORT"
fi
LABEL=$(getfattr -n security.selinux --only-values "$M/odm/etc/build.prop" 2>/dev/null | tr -d '\0' || true)
LABEL="${LABEL:-u:object_r:vendor_configs_file:s0}"

if [[ "$DEBUG" == "1" ]]; then
  cat >> "$M/odm/etc/build.prop" <<'EOF'

# --- mode debug port (hapus untuk rilis) ---
ro.adb.secure=0
ro.debuggable=1
ro.secure=0
persist.sys.usb.config=mtp,adb
persist.service.adb.enable=1
persist.service.debuggable=1
EOF
  mkdir -p "$M/odm/etc/init"
  cat > "$M/odm/etc/init/vayu_bootlog.rc" <<'EOF'
# Simpan logcat sejak awal boot ke /data/local/tmp/boot_log*.txt (mode debug port)
on post-fs-data
    mkdir /data/local/tmp 0771 shell shell
    start vayu_bootlog
    start vayu_dmesg

service vayu_bootlog /system/bin/logcat -b all -v threadtime -f /data/local/tmp/boot_log.txt -r 8192 -n 4
    user root
    group root log
    seclabel u:r:shell:s0
    disabled
    oneshot

service vayu_dmesg /system/bin/sh -c "dmesg -w > /data/local/tmp/boot_dmesg.txt"
    user root
    group root
    seclabel u:r:shell:s0
    disabled
    oneshot
EOF
  setfattr -n security.selinux -v "$LABEL" "$M/odm/etc/init/vayu_bootlog.rc" 2>/dev/null || true
  [[ -d "$M/odm/etc/init" ]] && setfattr -n security.selinux -v "$LABEL" "$M/odm/etc/init" 2>/dev/null || true
  log "mode debug: adb tanpa izin + log boot ke /data/local/tmp"
fi

# ---------- 4. Cek otomatis ----------
SYSLIST="$W/system_libs.txt"
: > "$SYSLIST"
for p in system system_ext; do
  mkdir -p "$M/$p"
  if mount -t erofs -o loop,ro "$O/$p.img" "$M/$p" 2>/dev/null; then
    find "$M/$p" \( -path '*/lib64/*' -o -path '*/lib/*' \) -name '*.so' -printf '%f\n' >> "$SYSLIST" 2>/dev/null || true
    # library dari APEX VNDK tidak terlihat di sini; tandai
    umount "$M/$p"
  else
    echo "- (tidak bisa mount $p erofs di runner; cek library system dilewati)" >> "$REPORT"
  fi
done
{
  echo
  python3 "$ROOT/scripts/tools.py" check "$M/vendor" "$M/odm" "$SYSLIST" || true
  echo
  echo "### File odm baru dari ColorOS (contoh 60 pertama)"
  echo '```'
  comm -13 <(echo "$VAYU_ODM_FILES") <(cd "$M/odm" && find . -type f | sort) > "$W/odm_new.txt" || true
  sed -n '1,60p' "$W/odm_new.txt"
  echo '```'
  echo "### fstab vendor (partisi logis)"
  echo '```'
  for f in "$M"/vendor/etc/fstab*; do echo "# $(basename "$f")"; grep -E 'logical|first_stage' "$f" || true; done
  echo '```'
} >> "$REPORT"

umount "$M/odm"; umount "$M/vendor"
shrink_ext4 "$O/vendor.img"; shrink_ext4 "$O/odm.img"
log "vendor.img: $(du -h "$O/vendor.img" | cut -f1), odm.img: $(du -h "$O/odm.img" | cut -f1)"

# ---------- 5. mi_ext (kalau ada) ----------
EXTRA=()
if [[ -f "$B/mi_ext.img" ]]; then to_raw "$B/mi_ext.img"; mv -f "$B/mi_ext.img" "$O/mi_ext.img"; EXTRA+=(mi_ext); fi

# ---------- 6. Boot: fstab erofs di ramdisk + SELinux permissive (debug) ----------
BW="$W/boot"; rm -rf "$BW"; mkdir -p "$BW/rd"
unpack_bootimg --boot_img "$B/boot.img" --out "$BW/unpacked" --format mkbootimg > "$BW/args.txt"
RD="$BW/unpacked/ramdisk"
if [[ -s "$RD" ]]; then
  if file "$RD" | grep -qi 'lz4'; then COMP=lz4; lz4 -dc "$RD" > "$BW/rd.cpio"
  elif file "$RD" | grep -qi 'gzip'; then COMP=gzip; gzip -dc "$RD" > "$BW/rd.cpio"
  else COMP=none; cp "$RD" "$BW/rd.cpio"; fi
  (cd "$BW/rd" && cpio -idm --quiet < "$BW/rd.cpio")
  FOUND=0
  while IFS= read -r f; do
    python3 "$ROOT/scripts/tools.py" fstab "$f" | tee -a "$REPORT"; FOUND=1
  done < <(find "$BW/rd" -name 'fstab*' -type f)
  [[ "$FOUND" == "0" ]] && log "ramdisk boot tidak berisi fstab (first-stage pakai fstab vendor/dt)"
  (cd "$BW/rd" && find . | LC_ALL=C sort | cpio -o -H newc -R root:root --quiet > "$BW/rd.new.cpio")
  case "$COMP" in
    lz4) lz4 -l -12 --favor-decSpeed -c "$BW/rd.new.cpio" > "$RD" ;;
    gzip) gzip -9 -c "$BW/rd.new.cpio" > "$RD" ;;
    none) cp "$BW/rd.new.cpio" "$RD" ;;
  esac
  log "ramdisk boot ($COMP) diperbarui"
fi
ARGS=$(cat "$BW/args.txt")
if [[ "$DEBUG" == "1" ]]; then
  # tambahkan androidboot.selinux=permissive ke cmdline
  ARGS=$(python3 - "$ARGS" <<'PY'
import shlex, sys
a = shlex.split(sys.argv[1])
if "--cmdline" in a:
    i = a.index("--cmdline") + 1
    if "androidboot.selinux=" not in a[i]:
        a[i] = (a[i] + " androidboot.selinux=permissive").strip()
else:
    a += ["--cmdline", "androidboot.selinux=permissive"]
print(shlex.join(a))
PY
)
  log "boot: SELinux permissive (debug)"
fi
eval mkbootimg $ARGS -o "$O/boot.img"
for f in dtbo vbmeta vbmeta_system; do [[ -f "$B/$f.img" ]] && cp -f "$B/$f.img" "$O/"; done

# ---------- 7. Ukuran & super ----------
DEV=9126805504
GRP=$(grep -A2 'Name: qti_dynamic_partitions' "$W/base/super_info.txt" 2>/dev/null | grep -o 'Maximum size: [0-9]*' | grep -o '[0-9]*' | head -n1)
GRP="${GRP:-9124708352}"
PARTS=(system system_ext product vendor odm "${EXTRA[@]}")
TOTAL=0; LPARGS=()
for p in "${PARTS[@]}"; do
  s=$(stat -c %s "$O/$p.img"); TOTAL=$((TOTAL + s))
  LPARGS+=(--partition "$p:readonly:$s:qti_dynamic_partitions" --image "$p=$O/$p.img")
done
echo >> "$REPORT"
echo "### Ukuran" >> "$REPORT"
echo "Total $((TOTAL/1024/1024)) MiB dari maksimum $((GRP/1024/1024)) MiB" >> "$REPORT"
if (( TOTAL > GRP )); then
  echo "::error::Total partisi ($TOTAL) melebihi grup super ($GRP)"; exit 1
fi
"$LP/lpmake" --metadata-size 65536 --super-name super --metadata-slots 2 \
  --device "super:$DEV" --group "qti_dynamic_partitions:$GRP" \
  "${LPARGS[@]}" --sparse --output "$O/super.img"
for p in "${PARTS[@]}"; do rm -f "$O/$p.img"; done

# pecah super sparse jadi potongan < 2 GB (bisa di-flash satu per satu dengan fastboot)
simg2simg "$O/super.img" "$O/super_chunk" 1600000000
rm -f "$O/super.img"
i=0; for f in $(ls "$O"/super_chunk* | sort -V); do mv "$f" "$O/super_$(printf %02d $i).img"; i=$((i+1)); done
log "super dipecah menjadi $i bagian"
ls -lh "$O" | tee -a "$REPORT"
