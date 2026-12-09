#!/usr/bin/env bash
# Rakit One UI 8 (Galaxy S21 FE) di atas vendor/odm/boot MIUI asli vayu (v6: MIUI 14 A13, VNDK 30).
# Perbaikan dari port renoir (One UI 8 di vendor MIUI asli) ada di renoir_fixes.sh.
# Butuh: work/base (unpack.sh ROM MIUI, SKIP_EXTRACT=1) dan work/sam (sam_unpack.sh).
# Pakai: sudo -E bash scripts/oneui/build.sh   (DEBUG=1 untuk mode debug)
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
W="$ROOT/work"; B="$W/base/img"; S_IMG="$W/sam/img"; O="$ROOT/out"; M="$W/mnt"
LP="$ROOT/tools/bin"; PY="python3 $ROOT/scripts/oneui/patch.py"
DEBUG="${DEBUG:-1}"
REPORT="$ROOT/laporan-oneui.md"
PW="$W/patch"; rm -rf "$PW"; mkdir -p "$O" "$M" "$PW"
: > "$REPORT"
log()  { echo "== $*"; echo "- $*" >> "$REPORT"; }
warn() { echo "::warning::$*"; echo "- ⚠️ $*" >> "$REPORT"; }

to_raw() { if file "$1" | grep -qi sparse; then simg2img "$1" "$1.raw" && mv -f "$1.raw" "$1"; fi; }
fstype() {
  if [[ "$(od -An -tx1 -j1024 -N4 "$1" | tr -d ' \n')" == "e2e1f5e0" ]]; then echo erofs
  elif [[ "$(od -An -tx1 -j1080 -N2 "$1" | tr -d ' \n')" == "53ef" ]]; then echo ext4
  else echo unknown; fi
}
# jadikan image ext4 yang bisa ditulis, dengan ruang tambahan <MB>
make_rw_ext4() { # <src.img> <dst.img> <tambahan_MB>
  local src="$1" dst="$2" add="$3" t
  to_raw "$src"; t=$(fstype "$src")
  if [[ "$t" == ext4 ]]; then
    mv -f "$src" "$dst"
    e2fsck -fy "$dst" >/dev/null 2>&1 || true
    truncate -s $(( $(stat -c %s "$dst") + (add+256)*1024*1024 )) "$dst"
    resize2fs "$dst" >/dev/null 2>&1 || true
    e2fsck -fy -E unshare_blocks "$dst" >/dev/null 2>&1 || true
    tune2fs -O ^read-only "$dst" >/dev/null 2>&1 || true
  elif [[ "$t" == erofs ]]; then
    local mnt="$M/ro_$(basename "$dst" .img)"; mkdir -p "$mnt" "$M/rw_tmp"
    mount -t erofs -o loop,ro "$src" "$mnt"
    local used; used=$(du -sxb "$mnt" | cut -f1)
    truncate -s $(( used * 115 / 100 + add*1024*1024 + 64*1024*1024 )) "$dst"
    mkfs.ext4 -q -O ^has_journal,^metadata_csum -b 4096 -m 0 -L "$(basename "$dst" .img)" "$dst"
    mount -o loop,rw "$dst" "$M/rw_tmp"
    cp -a "$mnt/." "$M/rw_tmp/"
    # label SELinux akar image ikut (tanpa ini / jadi "unlabeled" -> init panic di SetupMountNamespaces, port renoir boot 1)
    local rl; rl=$(getfattr -n security.selinux --only-values "$mnt" 2>/dev/null | tr -d '\0' || true)
    [[ -n "$rl" ]] && setfattr -n security.selinux -v "$rl" "$M/rw_tmp" || true
    chown --reference="$mnt" "$M/rw_tmp"; chmod --reference="$mnt" "$M/rw_tmp"
    umount "$M/rw_tmp"; umount "$mnt"; rm -f "$src"
    log "$(basename "$dst"): erofs dikonversi ke ext4"
  else
    echo "::error::format $(basename "$src") tidak dikenal"; exit 1
  fi
}
shrink_ext4() {
  e2fsck -fy "$1" >/dev/null 2>&1 || true
  resize2fs -M "$1" >/dev/null 2>&1 || true
  e2fsck -fy "$1" >/dev/null 2>&1 || true
  local sz; sz=$(stat -c %s "$1"); truncate -s $(( (sz + 4095) / 4096 * 4096 )) "$1"
}
# susun ulang image ext4 dengan ukuran pas isi (resize2fs -M tidak mengecilkan image ini)
repack_ext4() { # <img>
  local img="$1" n; n="$(basename "$img" .img)"
  local a="$M/pk_old_$n" b="$M/pk_new_$n"; mkdir -p "$a" "$b"
  mount -o loop,ro "$img" "$a"
  local used inodes size
  used=$(du -sxb "$a" | cut -f1); inodes=$(find "$a" -xdev | wc -l)
  size=$(( (used * 108 / 100 + inodes * 512 + 96*1024*1024 + 4095) / 4096 * 4096 ))
  truncate -s "$size" "$img.new"
  mkfs.ext4 -q -F -O ^has_journal,^metadata_csum,^64bit -b 4096 -m 0 -I 256 -N $(( inodes + inodes / 10 + 512 )) -L "$n" "$img.new"
  mount -o loop,rw "$img.new" "$b"
  cp -a "$a/." "$b/"
  local la lb; la=$(getfattr -n security.selinux --only-values "$a" 2>/dev/null | tr -d '\0' || true)
  [[ -n "$la" ]] && setfattr -n security.selinux -v "$la" "$b" || true
  local fa fb; fa=$(find "$a" -xdev ! -path "$a/lost+found*" | wc -l); fb=$(find "$b" -xdev ! -path "$b/lost+found*" | wc -l)
  umount "$b"; umount "$a"
  [[ "$fa" == "$fb" ]] || { echo "::error::repack $n: jumlah file beda ($fa vs $fb)"; exit 1; }
  e2fsck -fy "$img.new" >/dev/null 2>&1 || true
  mv -f "$img.new" "$img"
  log "$n: disusun ulang $((size/1024/1024)) MiB (isi $((used/1024/1024)) MiB, $fa file)"
}
label_of() { getfattr -n security.selinux --only-values "$1" 2>/dev/null | tr -d '\0' || true; }

{
  echo "# Laporan rakit One UI 8 → vayu"
  echo
  echo "- Sumber: Galaxy S21 FE ($(cat "$W/sam/build_id.txt" 2>/dev/null || echo '?'))"
  echo "- Base vendor: $(basename "${BASE_URL:-MIUI}") (asli, tidak dioplos)"
  echo "- Mode debug: $DEBUG"
} >> "$REPORT"

# ================= 1. SYSTEM One UI =================
SAM_PARTS=()
for p in system system_ext product; do
  [[ -f "$S_IMG/$p.img" ]] && SAM_PARTS+=("$p")
done
[[ " ${SAM_PARTS[*]} " == *" system "* ]] || { echo "::error::system.img Samsung tidak ada"; exit 1; }
log "partisi dari Samsung: ${SAM_PARTS[*]}"

make_rw_ext4 "$S_IMG/system.img" "$O/system.img" 400
mkdir -p "$M/system"; mount -o loop,rw "$O/system.img" "$M/system"
SR="$M/system"; [[ -d "$M/system/system/etc" ]] && SR="$M/system/system"
SYSLABEL=$(label_of "$SR/build.prop"); SYSLABEL="${SYSLABEL:-u:object_r:system_file:s0}"

echo -e "\n## Versi sumber" >> "$REPORT"
echo '```' >> "$REPORT"
grep -E '^ro\.(system\.)?build\.(version\.(release|sdk|security_patch|oneui)|display\.id)=' "$SR/build.prop" >> "$REPORT" || true
echo '```' >> "$REPORT"

$PY props "$SR/build.prop" "$DEBUG" | tee -a "$REPORT"
echo -e "\n## Debloat" >> "$REPORT"; echo '```' >> "$REPORT"
echo "### 40 folder aplikasi terbesar (sebelum debloat)" >> "$REPORT"
du -sm "$SR"/app/* "$SR"/priv-app/* "$SR"/hidden/* "$SR"/preload/* 2>/dev/null | sort -rn | head -40 | sed "s|$SR/||" >> "$REPORT" || true
$PY debloat "$SR" "$ROOT/scripts/oneui/debloat.txt" | tee -a "$REPORT"
echo '```' >> "$REPORT"

# ---- VNDK v30 (vendor Android 11 butuh ini, Android 15+ sudah tidak membawanya) ----
echo -e "\n## Cek kompatibilitas vendor Android 11" >> "$REPORT"
# PENTING: cek tiap lokasi terpisah. "ls a b" gagal kalau SALAH SATU tidak ada -> dulu VNDK MIUI ikut disalin padahal
# Samsung sudah punya di system_ext -> dua apex com.android.vndk.v30 -> apexd-bootstrap gagal
# -> "reboot,bootloader,bootstrap-apexd-failed" (HP masuk fastboot ~10 dtk setelah init tahap 2).
VNDK_SAM=$(find "$SR/apex" "$SR/system_ext/apex" -maxdepth 1 -name 'com.android.vndk.v30*' 2>/dev/null | head -n1 || true)
if [[ -n "$VNDK_SAM" ]]; then
  log "VNDK v30 sudah ada di system Samsung: ${VNDK_SAM#"$SR"/} — tidak menyalin VNDK MIUI (cegah apex ganda)"
else
  mkdir -p "$M/miui_sys"; to_raw "$B/system.img"
  mount -o loop,ro "$B/system.img" "$M/miui_sys" 2>/dev/null || mount -t erofs -o loop,ro "$B/system.img" "$M/miui_sys"
  MR="$M/miui_sys"; [[ -d "$MR/system/apex" ]] && MR="$MR/system"
  V=$(ls -d "$MR"/apex/com.android.vndk.v30* "$MR"/system_ext/apex/com.android.vndk.v30* 2>/dev/null | head -n1 || true)
  [[ -n "$V" ]] || V=$(ls -d "$MR"/apex/com.android.vndk.* 2>/dev/null | head -n1 || true)
  echo "VNDK di system MIUI: $(ls -d "$MR"/apex/com.android.vndk.* "$MR"/system_ext/apex/com.android.vndk.* 2>/dev/null | xargs -n1 basename | tr '\n' ' ')" >> "$REPORT"
  if [[ -z "$V" ]]; then
    warn "VNDK apex tidak ditemukan di system MIUI — kemungkinan besar BOOTLOOP (library vendor tidak termuat)"
  elif [[ -f "$V" ]]; then
    cp -f "$V" "$SR/apex/com.android.vndk.v30.apex"
    setfattr -n security.selinux -v "$SYSLABEL" "$SR/apex/com.android.vndk.v30.apex" || true
    NAME=$(unzip -p "$V" apex_manifest.pb 2>/dev/null | strings | grep -m1 'com.android.vndk' || echo '?')
    log "VNDK dari MIUI disalin: $(basename "$V") → com.android.vndk.v30.apex (nama di manifest: $NAME)"
  else
    cp -a "$V" "$SR/apex/com.android.vndk.v30"
    warn "VNDK MIUI berbentuk folder (flattened) — disalin sebagai folder, belum tentu dimuat apexd"
  fi
  umount "$M/miui_sys"
fi
rm -f "$B/system.img" "$B/product.img" "$B/system_ext.img"

# ---- SELinux mapping 30.0 ----
MAPD="$SR/etc/selinux/mapping"
if [[ -f "$MAPD/30.0.cil" ]]; then
  log "SELinux mapping 30.0 sudah ada"
else
  ok=0
  for br in android16-release main; do
    base="https://android.googlesource.com/platform/system/sepolicy/+/refs/heads/$br/private/compat/30.0"
    if curl -fsSL "$base/30.0.cil?format=TEXT" | base64 -d > /tmp/30.0.cil 2>/dev/null && [[ -s /tmp/30.0.cil ]]; then
      curl -fsSL "$base/30.0.compat.cil?format=TEXT" | base64 -d > /tmp/30.0.compat.cil || true
      curl -fsSL "$base/30.0.ignore.cil?format=TEXT" | base64 -d > /tmp/30.0.ignore.cil || true
      ML=$(label_of "$(ls "$MAPD"/*.cil 2>/dev/null | head -n1 || true)"); ML="${ML:-$SYSLABEL}"
      for f in 30.0.cil 30.0.compat.cil 30.0.ignore.cil; do
        [[ -s /tmp/$f ]] || continue
        cp /tmp/$f "$MAPD/$f"; chmod 644 "$MAPD/$f"; setfattr -n security.selinux -v "$ML" "$MAPD/$f" || true
      done
      ok=1; log "SELinux mapping 30.0 diambil dari AOSP ($br)"; break
    fi
  done
  [[ "$ok" == 1 ]] || warn "SELinux mapping 30.0 TIDAK ada — init kemungkinan gagal menyusun sepolicy (bootloop)"
fi
echo '```' >> "$REPORT"; ls "$MAPD" >> "$REPORT" 2>&1 || true; echo '```' >> "$REPORT"

# ---- VINTF: level FCM yang didukung framework ----
echo "Level FCM framework One UI:" >> "$REPORT"
echo '```' >> "$REPORT"
grep -ho 'level="[0-9]*"' "$SR"/etc/vintf/compatibility_matrix*.xml 2>/dev/null | sort -u >> "$REPORT" || true
echo '```' >> "$REPORT"

# security.fbe.* -> vold_prop (tanpa ini init Samsung menunggu ~1 dtk per mkdir /data; temuan proyek oneui-poco-x8-pro)
PC="$SR/etc/selinux/plat_property_contexts"
if [[ -f "$PC" ]] && ! grep -q '^security\.fbe\.' "$PC"; then
  printf 'security.fbe. u:object_r:vold_prop:s0\n' >> "$PC"; log "property security.fbe. → vold_prop"
fi
grep -hE '^\s*import ' "$SR"/etc/ueventd.rc "$M"/system/ueventd.rc 2>/dev/null | awk '{print $2}' | sort -u > "$W/ueventd_imports.txt" || true
# ---- modul jaringan BPF: One UI 8 menolak kernel 4.14 -> pakai milik crDroid 12.x (A16, vayu 4.14) ----
CRD_IMG="$W/crd/img/system.img"
# 2026-11-30: TIDAK lagi dipakai default. Tethering crDroid (A16 QPR2) butuh kelas framework yang tidak ada di
# One UI 8.0 -> ConnectivityService crash. Kernel E404 memalsukan uname 5.15, modul Samsung asli dipakai,
# dan bpfloader Samsung dibungkus bpfwrap (gagal -> bpf.progs_loaded=1, boot lanjut). BPF_CRDROID=1 = cara lama.
if [[ -x "${TOOLS:-}/bpfwrap-arm64" && -f "$SR/bin/bpfloader" && ! -f "$SR/bin/bpfloader.real" ]]; then
  LB=$(getfattr -n security.selinux --only-values "$SR/bin/bpfloader" 2>/dev/null | tr -d '\0'); LB="${LB:-u:object_r:bpfloader_exec:s0}"
  mv "$SR/bin/bpfloader" "$SR/bin/bpfloader.real"; cp "$TOOLS/bpfwrap-arm64" "$SR/bin/bpfloader"
  chmod 755 "$SR/bin/bpfloader"; chown 0:2000 "$SR/bin/bpfloader" "$SR/bin/bpfloader.real"
  setfattr -n security.selinux -v "$LB" "$SR/bin/bpfloader"; log "bpfloader Samsung dibungkus bpfwrap"
fi
if [[ "${BPF_CRDROID:-0}" == 1 && -f "$CRD_IMG" ]]; then
  to_raw "$CRD_IMG"
  bash "$ROOT/scripts/oneui/bpf_fix.sh" "$M/system" "$CRD_IMG" "$PW/system" "$REPORT" || warn "perbaikan BPF gagal (lihat laporan)"
  rm -f "$CRD_IMG"
else
  log "modul jaringan: pakai milik Samsung asli"
fi
# ---- adbd: init.usb.rc Samsung memanggil /system/bin/adbd yang tidak ada ----
SREL="${SR#"$M/system"/}"; [[ "$SR" == "$M/system" ]] && SREL="."
if [[ ! -e "$SR/bin/adbd" && ! -L "$SR/bin/adbd" ]]; then
  ln -s /apex/com.android.adbd/bin/adbd "$SR/bin/adbd"
  setfattr -h -n security.selinux -v "$SYSLABEL" "$SR/bin/adbd" 2>/dev/null || true
  echo "$SREL/bin/adbd|/apex/com.android.adbd/bin/adbd" >> "$PW/system.links"
  log "adbd: symlink /system/bin/adbd → /apex/com.android.adbd/bin/adbd"
fi
echo -e "\n## Perbaikan dari port renoir" >> "$REPORT"
bash "$ROOT/scripts/oneui/renoir_fixes.sh" system "$SR" "$REPORT"
bash "$ROOT/scripts/oneui/mkpatch.sh" stage "$PW" system "$M/system" | tee -a "$REPORT"
umount "$M/system"
repack_ext4 "$O/system.img"

for p in system_ext product; do
  [[ " ${SAM_PARTS[*]} " == *" $p "* ]] || continue
  make_rw_ext4 "$S_IMG/$p.img" "$O/$p.img" 0
  mkdir -p "$M/$p"; mount -o loop,rw "$O/$p.img" "$M/$p"
  echo -e "\n## Debloat $p" >> "$REPORT"; echo '```' >> "$REPORT"
  du -sm "$M/$p"/app/* "$M/$p"/priv-app/* 2>/dev/null | sort -rn | head -25 | sed "s|$M/$p/||" >> "$REPORT" || true
  $PY debloat "$M/$p" "$ROOT/scripts/oneui/debloat.txt" | tee -a "$REPORT"
  echo '```' >> "$REPORT"
  [[ "$p" == product ]] && bash "$ROOT/scripts/oneui/renoir_fixes.sh" product "$M/$p" "$REPORT"
  umount "$M/$p"
  repack_ext4 "$O/$p.img"
done

# ================= 2. VENDOR MIUI (murni, hanya fstab + debug) =================
make_rw_ext4 "$B/vendor.img" "$O/vendor.img" 0
mkdir -p "$M/vendor"; mount -o loop,rw "$O/vendor.img" "$M/vendor"
TL=$(grep -ho 'target-level="[^"]*"' "$M"/vendor/etc/vintf/manifest.xml 2>/dev/null | head -n1 || true)
VNDKV=$(grep -rhs '^ro.vndk.version=' "$M/vendor" --include='*.prop' | head -n1 | cut -d= -f2 || true)
log "vendor MIUI: $TL, ro.vndk.version=${VNDKV:-(tidak ada)}"
if [[ -z "$VNDKV" ]]; then
  printf '\n# port One UI: vendor Android 11 = VNDK 30\nro.vndk.version=30\n' >> "$M/vendor/build.prop"
  log "ro.vndk.version=30 ditambahkan ke vendor/build.prop"
fi
DROP_MNT=(); for p in system_ext product; do [[ -f "$O/$p.img" ]] || DROP_MNT+=("$p"); done
EXTRA_MNT=(); for p in system_ext product; do [[ -f "$O/$p.img" ]] && EXTRA_MNT+=("$p"); done
if [[ ! -e "$M/vendor/etc/ueventd.rc" && -f "$M/vendor/ueventd.rc" ]]; then
  cp -a "$M/vendor/ueventd.rc" "$M/vendor/etc/ueventd.rc"
  log "ueventd: /vendor/ueventd.rc (letak Android 11) disalin ke /vendor/etc/ueventd.rc (dicari Android 16)"
fi
while read -r imp; do
  [[ -z "$imp" ]] && continue
  case "$imp" in
    /vendor/*) [[ -e "$M/vendor/${imp#/vendor/}" ]] && log "ueventd import ada: $imp" || warn "ueventd import TIDAK ada di vendor MIUI: $imp (node device bisa tidak dibuat)";;
    *) log "ueventd import (non-vendor): $imp";;
  esac
done < "$W/ueventd_imports.txt"
for f in "$M"/vendor/etc/fstab.*; do
  [[ -f "$f" ]] || continue
  $PY fstab "$f" "${EXTRA_MNT[@]}" | tee -a "$REPORT"
  if [[ ${#DROP_MNT[@]} -gt 0 ]]; then $PY fstab-drop "$f" "${DROP_MNT[@]}" | tee -a "$REPORT"; fi
done
bash "$ROOT/scripts/oneui/renoir_fixes.sh" vendor "$M/vendor" - "$REPORT"
if [[ "$DEBUG" == "1" ]]; then
  VL=$(label_of "$M/vendor/build.prop"); VL="${VL:-u:object_r:vendor_file:s0}"
  cat >> "$M/vendor/build.prop" <<'EOF'

# --- mode debug port One UI (hapus untuk rilis) ---
ro.adb.secure=0
persist.sys.usb.config=mtp,adb
EOF
  CL=$(label_of "$(ls "$M"/vendor/etc/init/*.rc 2>/dev/null | head -n1 || true)"); CL="${CL:-u:object_r:vendor_configs_file:s0}"
  BL=$(label_of "$(ls "$M"/vendor/bin/* 2>/dev/null | head -n1 || true)"); BL="${BL:-u:object_r:vendor_file:s0}"
  grep -hE '\s/cache\s' "$M"/vendor/etc/fstab.* >> "$REPORT" 2>/dev/null || warn "fstab vendor tidak punya /cache → log jatuh ke /metadata"
  cat > "$M/vendor/bin/vayu_bootlog.sh" <<'EOF'
#!/system/bin/sh
# Log boot port One UI: disalin tiap 2 detik ke /cache (tidak terenkripsi, bisa dibaca TWRP)
D=/cache/oneui_log
mountpoint -q /cache 2>/dev/null || D=/metadata/oneui_log
mkdir -p $D
for f in dmesg logcat; do [ -f $D/$f.txt ] && mv -f $D/$f.txt $D/${f}_sebelumnya.txt; done
echo "boot: $(cat /proc/uptime) kernel: $(uname -r)" > $D/info.txt
n=0
while true; do
  dmesg > $D/dmesg.tmp 2>&1 && mv -f $D/dmesg.tmp $D/dmesg.txt
  logcat -d -b all -v threadtime -t 30000 > $D/logcat.tmp 2>/dev/null && mv -f $D/logcat.tmp $D/logcat.txt
  [ $n -eq 5 ] && getprop > $D/props.txt
  n=$((n+1)); sync; sleep 2
done
EOF
  chmod 755 "$M/vendor/bin/vayu_bootlog.sh"; chown 0:2000 "$M/vendor/bin/vayu_bootlog.sh"
  setfattr -n security.selinux -v "$BL" "$M/vendor/bin/vayu_bootlog.sh" || true
  cat > "$M/vendor/etc/init/vayu_bootlog.rc" <<'EOF'
# Log boot port One UI (mode debug): mulai sedini mungkin, simpan ke /cache/oneui_log
on post-fs
    start vayu_bootlog

service vayu_bootlog /system/bin/sh /vendor/bin/vayu_bootlog.sh
    user root
    group root log system
    seclabel u:r:shell:s0
    disabled
    oneshot
EOF
  cat > "$M/vendor/bin/vayu_rawlog.sh" <<'EOF'
#!/system/bin/sh
# Log SANGAT awal (sejak tahap init): ditulis langsung ke blok partisi cache mulai offset 32 MiB,
# tidak perlu /cache ter-mount. Dibaca lagi oleh zip "ambil_log" di TWRP. Berhenti setelah 120 detik.
B=/dev/block/bootdevice/by-name/cache
i=0
while [ $i -lt 120 ]; do
  {
    echo "=== VAYU-RAWLOG uptime=$(cat /proc/uptime) putaran=$i ==="
    echo "--- getprop (init.svc.*, ro.boot.*, sys.*) ---"
    getprop | grep -E 'init\.svc\.|ro\.boot\.|sys\.|bpf|apexd|vold' 2>/dev/null
    echo "--- dmesg ---"; dmesg 2>&1
    echo "--- logcat ---"; logcat -d -b all -v threadtime -t 4000 2>/dev/null
    echo "=== VAYU-RAWLOG-END ==="
  } > /dev/.vayu_raw 2>&1
  dd if=/dev/.vayu_raw of=$B bs=1048576 seek=32 count=12 conv=notrunc,fsync 2>/dev/null
  i=$((i+1)); sleep 1
done
EOF
  chmod 755 "$M/vendor/bin/vayu_rawlog.sh"; chown 0:2000 "$M/vendor/bin/vayu_rawlog.sh"
  setfattr -n security.selinux -v "$BL" "$M/vendor/bin/vayu_rawlog.sh" || true
  cat >> "$M/vendor/etc/init/vayu_bootlog.rc" <<'EOF'

# (vayu_rawlog tidak distart: perekam pra-init di ramdisk boot lebih awal & lengkap)

service vayu_rawlog /system/bin/sh /vendor/bin/vayu_rawlog.sh
    user root
    group root log system
    seclabel u:r:shell:s0
    disabled
    oneshot
EOF
  setfattr -n security.selinux -v "$CL" "$M/vendor/etc/init/vayu_bootlog.rc" || true
  printf '%s\n' bin/vayu_bootlog.sh bin/vayu_rawlog.sh etc/init/vayu_bootlog.rc > "$PW/vendor.changed"
  bash "$ROOT/scripts/oneui/mkpatch.sh" stage "$PW" vendor "$M/vendor" | tee -a "$REPORT"
  log "mode debug: adb tanpa izin + log boot ke /cache/oneui_log (tiap 2 detik) + log awal ke blok cache (offset 32 MiB)"
fi
umount "$M/vendor"; repack_ext4 "$O/vendor.img"

PARTS=(system "${EXTRA_MNT[@]}" vendor)
if [[ -f "$B/odm.img" ]]; then to_raw "$B/odm.img"; mv -f "$B/odm.img" "$O/odm.img"; PARTS+=(odm); fi

# ================= 3. BOOT MIUI (fstab ramdisk + permissive) =================
BW="$W/boot"; rm -rf "$BW"; mkdir -p "$BW/rd"
cp -f "$B/boot.img" "$BW/boot.img"
( cd "$BW" && magiskboot unpack -h boot.img ) || true
if [[ -s "$BW/ramdisk.cpio" ]]; then
  (cd "$BW/rd" && cpio -idm --quiet < "$BW/ramdisk.cpio")
  while IFS= read -r f; do
    $PY fstab "$f" "${EXTRA_MNT[@]}" | tee -a "$REPORT"
    if [[ ${#DROP_MNT[@]} -gt 0 ]]; then $PY fstab-drop "$f" "${DROP_MNT[@]}" | tee -a "$REPORT"; fi
  done < <(find "$BW/rd" -name 'fstab.*' -type f)
  VLOG="${TOOLS:-$HOME/tools}/vayulog-arm64"
  if [[ "$DEBUG" == "1" && -x "$VLOG" ]]; then
    if [[ -f "$BW/rd/init" && ! -L "$BW/rd/init" ]]; then
      mv "$BW/rd/init" "$BW/rd/init.real"; cp "$VLOG" "$BW/rd/init"; chmod 0750 "$BW/rd/init" "$BW/rd/init.real"
      log "boot: perekam log pra-init dipasang (/init -> perekam, /init.real -> init asli)"
    else warn "boot: /init di ramdisk bukan file biasa (symlink?) — perekam pra-init TIDAK dipasang"; fi
  fi
  (cd "$BW/rd" && find . | LC_ALL=C sort | cpio -o -H newc -R root:root --quiet > "$BW/ramdisk.cpio")
  gzip -9 -n -c "$BW/ramdisk.cpio" > "$O/ramdisk_port.gz"
  log "ramdisk port: $(stat -c %s "$O/ramdisk_port.gz") B (dipasang ke boot terpasang oleh rdswap)"
fi
if [[ "$DEBUG" == "1" && -f "$BW/header" ]]; then
  if grep -q '^cmdline=' "$BW/header"; then
    grep -q 'androidboot.selinux=' "$BW/header" || sed -i 's/^cmdline=\(.*\)$/cmdline=\1 androidboot.selinux=permissive/' "$BW/header"
  else echo "cmdline=androidboot.selinux=permissive" >> "$BW/header"; fi
  # init gagal fatal -> masuk recovery (TWRP), bukan bootloop: jadi ketahuan jenis kegagalannya
  grep -q 'init_fatal_reboot_target' "$BW/header" || sed -i 's/^cmdline=\(.*\)$/cmdline=\1 androidboot.init_fatal_reboot_target=recovery/' "$BW/header"
  grep -q 'printk.devkmsg' "$BW/header" || sed -i 's/^cmdline=\(.*\)$/cmdline=\1 printk.devkmsg=on/' "$BW/header"
  log "boot: SELinux permissive + init gagal fatal -> recovery (debug)"
  echo '```' >> "$REPORT"; grep '^cmdline=' "$BW/header" >> "$REPORT"; echo '```' >> "$REPORT"
fi
( cd "$BW" && magiskboot repack boot.img new-boot.img )
if [[ "$DEBUG" == "1" ]]; then echo "androidboot.selinux=permissive androidboot.init_fatal_reboot_target=recovery printk.devkmsg=on" > "$O/cmdline_port.txt"
else : > "$O/cmdline_port.txt"; fi
cp -f "$BW/new-boot.img" "$O/boot.img"
cp -f "$O/boot.img" "$PW/boot.img"
for f in dtbo vbmeta vbmeta_system; do [[ -f "$B/$f.img" ]] && cp -f "$B/$f.img" "$O/"; done

# ================= 3b. CEK SEPOLICY OFFLINE (tiru init) =================
echo -e "\n## Cek SELinux (secilc, tiru init)" >> "$REPORT"; echo '```' >> "$REPORT"
for p in system product vendor odm; do
  [[ -f "$O/$p.img" ]] || continue
  mkdir -p "$M/chk_$p"
  case $p in system|product) mount -o loop,rw "$O/$p.img" "$M/chk_$p";; *) mount -o loop,ro "$O/$p.img" "$M/chk_$p";; esac
done
CS="$M/chk_system"; [[ -d "$CS/system/etc" ]] && CS="$CS/system"
echo '```' >> "$REPORT"
python3 "$ROOT/scripts/oneui/compat_scan.py" "$CS" "$M/chk_product" "$M/chk_vendor" "$M/chk_odm" "$W" >> "$REPORT" 2>&1 || warn "pemindaian kecocokan gagal"
echo '```' >> "$REPORT"
SVER=$(cat "$M/chk_vendor/etc/selinux/plat_sepolicy_vers.txt" 2>/dev/null | tr -d ' \n')
MAPS=(); for f in "$CS/system_ext/etc/selinux/mapping/$SVER.cil" "$M/chk_product/etc/selinux/mapping/$SVER.cil"; do [[ -f "$f" ]] && MAPS+=("$f"); done
OTHERS=(); for f in "$CS"/etc/selinux/*.cil "$CS/etc/selinux/mapping/$SVER.cil" "$CS/etc/selinux/mapping/$SVER.compat.cil" \
  "$CS/system_ext/etc/selinux/system_ext_sepolicy.cil" "$M/chk_product/etc/selinux/product_sepolicy.cil" \
  "$M"/chk_vendor/etc/selinux/*.cil "$M"/chk_odm/etc/selinux/*.cil; do [[ -f "$f" ]] && OTHERS+=("$f"); done
# mapping system_ext/product Samsung merujuk tipe vendor Samsung -> buang yang tidak dikenal
if [[ ${#MAPS[@]} -gt 0 ]]; then python3 "$ROOT/scripts/oneui/sepol_fix.py" prefilter "${MAPS[@]}" -- "${OTHERS[@]}" >> "$REPORT" 2>&1 || warn "prefilter mapping gagal"; fi
set +e
SEPOL_RC=1
for try in $(seq 1 40); do
  bash "$ROOT/scripts/oneui/sepol_check.sh" "$CS" "$M/chk_product" "$M/chk_vendor" "$M/chk_odm" > "$W/sepol_try.log" 2>&1
  SEPOL_RC=$?
  [[ "$SEPOL_RC" == 0 ]] && break
  LOC=$(grep -oE 'at [^ ]+/mapping/[0-9.]+\.cil:[0-9]+' "$W/sepol_try.log" | head -n1 | sed 's/^at //')
  F="${LOC%:*}"; N="${LOC##*:}"
  case "$F" in
    "$CS/system_ext/etc/selinux/mapping/"*|"$M/chk_product/etc/selinux/mapping/"*)
      python3 "$ROOT/scripts/oneui/sepol_fix.py" dropline "$F" "$N" >> "$REPORT" 2>&1 ;;
    *) break ;;
  esac
done
# --- patch 4: init Samsung (build user) memaksa Enforcing -> tandai semua domain permissive ---
PERM4=0
if [[ "$SEPOL_RC" == 0 && "${PERMISSIVE_ALL:-1}" == 1 ]]; then
  PC="$M/chk_product/etc/selinux/product_sepolicy.cil"
  if [[ -f "$PC" ]] && python3 "$ROOT/scripts/oneui/perm_all.py" /tmp/sepolicy.bin "$W/perm4.cil" >> "$W/sepol_try.log" 2>&1; then
    cp -p "$PC" "$W/product_cil.asli"
    cat "$W/perm4.cil" >> "$PC"
    if bash "$ROOT/scripts/oneui/sepol_check.sh" "$CS" "$M/chk_product" "$M/chk_vendor" "$M/chk_odm" > "$W/sepol_perm.log" 2>&1; then
      PERM4=1; echo "patch 4: policy + semua domain permissive LOLOS secilc" >> "$W/sepol_try.log"
    else
      cat "$W/product_cil.asli" > "$PC"
      { echo "patch 4: GAGAL secilc, dibatalkan:"; tail -n 15 "$W/sepol_perm.log"; } >> "$W/sepol_try.log"
    fi
  else
    echo "patch 4: daftar domain gagal dibuat" >> "$W/sepol_try.log"
  fi
fi
set -e
cat "$W/sepol_try.log" >> "$REPORT"
# --- cek apex ganda (nama sama di dua partisi -> apexd-bootstrap gagal -> reboot ke bootloader) ---
APX="$W/apex_names.txt"; : > "$APX"
for d in "$CS/apex" "$CS/system_ext/apex" "$M/chk_product/apex" "$M/chk_vendor/apex" "$M/chk_odm/apex"; do
  [[ -d "$d" ]] || continue
  for a in "$d"/*.apex "$d"/*.capex; do
    [[ -f "$a" ]] || continue
    n=$(unzip -p "$a" apex_manifest.pb 2>/dev/null | strings -n 6 | grep -m1 -E '^[a-z0-9_]+(\.[a-z0-9_]+)+$' || true)
    [[ -n "$n" ]] || n=$(basename "$a" | sed -E 's/(_compressed|_trimmed)?\.(c)?apex$//')
    echo "$n ${a#"$M"/}" >> "$APX"
  done
done
DUP=$(awk '{print $1}' "$APX" | sort | uniq -d)
echo -e "\n## APEX (nama → file)" >> "$REPORT"; echo '```' >> "$REPORT"; sort "$APX" >> "$REPORT"; echo '```' >> "$REPORT"
if [[ -n "$DUP" ]]; then
  echo "::error::APEX ganda: $DUP"; grep -F "$DUP" "$APX"; exit 1
fi
log "APEX: $(wc -l < "$APX") paket, tidak ada nama ganda"
# --- info (ueventd/apexd/init): kumpulkan file konfigurasi teks, dibaca di luar CI ---
if true; then
  IF="$W/info_v6"; mkdir -p "$IF"
  for spec in "vendor:ueventd.rc" "vendor:etc/ueventd.rc" "vendor:etc/init" "vendor:build.prop" "vendor:etc/vintf/manifest.xml" \
              "odm:etc/ueventd.rc" "odm:etc/init" "odm:etc/build.prop" "product:etc/init" "product:etc/build.prop"; do
    part=${spec%%:*}; rel=${spec#*:}; src="$M/chk_$part/$rel"
    [[ -e "$src" ]] && { mkdir -p "$IF/$part/$(dirname "$rel")"; cp -a "$src" "$IF/$part/$(dirname "$rel")/" 2>/dev/null || true; }
  done
  for rel in etc/ueventd.rc etc/init/hw etc/init/apexd.rc etc/init/ueventd.rc etc/init/init.rc build.prop system_ext/etc/init system_ext/build.prop; do
    [[ -e "$CS/$rel" ]] && { mkdir -p "$IF/system/$(dirname "$rel")"; cp -a "$CS/$rel" "$IF/system/$(dirname "$rel")/" 2>/dev/null || true; }
  done
  { for d in "$CS/apex" "$CS/system_ext/apex" "$M/chk_product/apex" "$M/chk_vendor/apex" "$M/chk_odm/apex"; do
      [[ -d "$d" ]] && { echo "## $d"; ls -la "$d"; }; done
    for a in "$CS"/system_ext/apex/*.apex "$CS"/apex/*.apex; do
      [[ -f "$a" ]] || continue
      echo "## $a"; unzip -l "$a" 2>/dev/null | tail -n +4 | head -20
      unzip -p "$a" apex_manifest.pb 2>/dev/null | strings | head -5
      unzip -p "$a" apex_manifest.json 2>/dev/null | head -5
    done; } > "$IF/apex_daftar.txt" 2>&1 || true
  grep -rn "critical\|reboot_on_failure\|wait_for_coldboot\|ueventd" "$CS/etc/init" 2>/dev/null | head -100 > "$IF/system_critical.txt" || true
  tar -C "$W" -czf "$O/info_v6.tar.gz" info_v6 && ls -lh "$O/info_v6.tar.gz" | tee -a "$REPORT"
fi
for p in system product vendor odm; do mountpoint -q "$M/chk_$p" && umount "$M/chk_$p"; done
for p in system product; do [[ -f "$O/$p.img" ]] && { e2fsck -fy "$O/$p.img" >/dev/null 2>&1 || true; }; done
echo '```' >> "$REPORT"
if [[ "$SEPOL_RC" != 0 ]]; then
  warn "SELinux GAGAL disusun → pasti bootloop. Build dihentikan supaya tidak membuang kuota."
  exit 1
fi
log "SELinux: policy system One UI + vendor MIUI berhasil disusun ✅"

if [[ "${ONLY_PATCH:-0}" == 1 ]]; then
  [[ "$PERM4" == 1 ]] || { echo "::error::patch 4 (semua domain permissive) gagal dibuat"; exit 1; }
  NAME="OneUI8_vayu_$(cat "$W/sam/build_id.txt" 2>/dev/null || echo x)"
  rm -f "$O"/*.img
  bash "$ROOT/scripts/oneui/mkpatch4.sh" "$W/perm4.cil" "$O/${NAME}_patch4_permissive.zip" | tee -a "$REPORT"
  bash "$ROOT/scripts/oneui/mklogzip.sh" "$O/ambil_log_oneui_vayu.zip" | tee -a "$REPORT"
  ls -lh "$O" | tee -a "$REPORT"
  log "Mode patch saja: super tidak dibuat (hemat waktu & kuota)"
  exit 0
fi

# ================= 4. SUPER =================
DEV=9126805504
OPL=$(ls "$W"/base/meta/*dynamic_partitions_op_list 2>/dev/null | head -n1 || true)
GRP=""; [[ -n "$OPL" ]] && GRP=$($PY group "$OPL")
GRP="${GRP:-9122611200}"
# grup harus lebih kecil dari super (ruang metadata)
(( GRP > DEV - 4*1024*1024 )) && GRP=$(( DEV - 4*1024*1024 ))
TOTAL=0; LPARGS=()
echo -e "\n## Ukuran" >> "$REPORT"; echo '```' >> "$REPORT"
for p in "${PARTS[@]}"; do
  s=$(stat -c %s "$O/$p.img"); TOTAL=$((TOTAL + s))
  printf '%-12s %6d MiB\n' "$p" $((s/1024/1024)) >> "$REPORT"
  LPARGS+=(--partition "$p:readonly:$s:qti_dynamic_partitions" --image "$p=$O/$p.img")
done
echo "total $((TOTAL/1024/1024)) MiB / grup $((GRP/1024/1024)) MiB" >> "$REPORT"; echo '```' >> "$REPORT"
if (( TOTAL > GRP )); then echo "::error::Total partisi melebihi super"; exit 1; fi
UB="$W/base/update-binary"
[[ -f "$UB" ]] || { echo "::error::update-binary MIUI tidak ada"; exit 1; }
NAME="OneUI8_vayu_v6_$(cat "$W/sam/build_id.txt" 2>/dev/null || echo x)"
# (zip patch terpisah tidak dibuat lagi: semua perbaikan sudah di dalam super)
bash "$ROOT/scripts/oneui/mklogzip.sh" "$O/ambil_log_oneui_vayu.zip" | tee -a "$REPORT"
ZARM="${TOOLS:-$HOME/tools}/zstd-arm64"
[[ -x "$ZARM" ]] || { echo "::error::zstd arm64 tidak ada"; exit 1; }
echo -e "\n## Paket super.img (untuk TWRP)" >> "$REPORT"; echo '```' >> "$REPORT"
if ! bash "$ROOT/scripts/oneui/mksuper.sh" "$O" "$DEV" "$GRP" "$NAME" "$ZARM" "${TOOLS:-$HOME/tools}/rdswap-arm64" > "$W/mksuper.log" 2>&1; then
  tail -30 "$W/mksuper.log" >> "$REPORT"; echo '```' >> "$REPORT"; echo "::error::paket super.img gagal"; exit 1
fi
grep -v 'Invalid sparse file format' "$W/mksuper.log" | tail -15 >> "$REPORT"
echo '```' >> "$REPORT"
rm -f "$O"/system.img "$O"/product.img "$O"/vendor.img "$O"/odm.img
rm -f "$O"/boot.img "$O"/dtbo.img "$O"/vbmeta*.img "$O"/ramdisk_port.gz "$O"/cmdline_port.txt
ls -lh "$O" | tee -a "$REPORT"
