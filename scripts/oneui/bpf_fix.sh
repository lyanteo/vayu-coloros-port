#!/usr/bin/env bash
# Ganti modul jaringan BPF One UI (yang mensyaratkan kernel >= 4.19) dengan milik crDroid 12.x vayu
# (Android 16, terbukti jalan di kernel 4.14). Juga mencatat bukti sebelum/sesudah.
# Pakai: bpf_fix.sh <root_image_system_onui> <crdroid_system.img> <awalan_daftar> <laporan.md>
#   menulis <awalan>.changed (path relatif root image yang diganti/ditambah) dan <awalan>.delete
set -uo pipefail
ROOT="$1"; CRD_IMG="$2"; PATCH="$3"; REP="$4"
SR="$ROOT"; [[ -d "$ROOT/system/etc" ]] && SR="$ROOT/system"
REL="${SR#"$ROOT"/}"; [[ "$SR" == "$ROOT" ]] && REL="."
T=$(mktemp -d)
lab() { getfattr -n security.selinux --only-values "$1" 2>/dev/null | tr -d '\0'; }

apex_bin() { # <apex|capex> <path_di_payload> <keluaran>
  local a="$1" p="$2" o="$3" x="$T/x.apex"
  if [[ "$a" == *.capex ]]; then unzip -p "$a" original_apex > "$x"; else cp "$a" "$x"; fi
  unzip -p "$x" apex_payload.img > "$T/pl.img" 2>/dev/null || return 1
  if [[ "$(od -An -tx1 -j1024 -N4 "$T/pl.img" | tr -d ' \n')" == "e2e1f5e0" ]]; then
    mkdir -p "$T/ex"; fsck.erofs --extract="$T/ex" "$T/pl.img" >/dev/null 2>&1; cp "$T/ex/$p" "$o" 2>/dev/null
    rm -rf "$T/ex"
  else
    debugfs -R "dump /$p $o" "$T/pl.img" >/dev/null 2>&1
  fi
  [[ -s "$o" ]]
}

echo "### Bukti: netbpfload One UI" >> "$REP"; echo '```' >> "$REP"
SAMAPEX=$(ls "$SR"/apex/com*.tethering*.*apex 2>/dev/null | head -n1)
echo "apex tethering One UI: ${SAMAPEX#"$ROOT"/}" >> "$REP"
if [[ -n "$SAMAPEX" ]] && apex_bin "$SAMAPEX" bin/netbpfload "$T/sam_nbl"; then
  strings "$T/sam_nbl" | grep -iE 'requires kernel|requires [0-9]+\.[0-9]+ kernel|Unsupported kernel' | sort -u >> "$REP"
fi
grep -hE 'service (bpfloader|netbpfload)|reboot_on_failure' "$SR"/etc/init/bpfloader.rc "$SR"/etc/init/netbpfload.rc 2>/dev/null >> "$REP"
uname_hint="kernel vayu (boot MIUI): 4.14"; echo "$uname_hint" >> "$REP"
echo '```' >> "$REP"

# ---- buka system crDroid ----
mkdir -p "$T/crd"
if [[ "$(od -An -tx1 -j1024 -N4 "$CRD_IMG" | tr -d ' \n')" == "e2e1f5e0" ]]; then
  mount -t erofs -o loop,ro "$CRD_IMG" "$T/crd"
else
  mount -o loop,ro "$CRD_IMG" "$T/crd"
fi
CR="$T/crd"; [[ -d "$CR/system/etc" ]] && CR="$CR/system"
CRAPEX=$(ls "$CR"/apex/com*.tethering*.*apex 2>/dev/null | head -n1)
echo "### Perbaikan BPF (sumber: crDroid 12.x vayu)" >> "$REP"; echo '```' >> "$REP"
if [[ -z "$CRAPEX" ]]; then
  echo "GAGAL: apex tethering tidak ada di crDroid" >> "$REP"; echo '```' >> "$REP"
  umount "$T/crd"; rm -rf "$T"; exit 1
fi
apex_bin "$CRAPEX" bin/netbpfload "$T/crd_nbl" && \
  { echo "netbpfload crDroid:"; strings "$T/crd_nbl" | grep -iE 'requires kernel|requires [0-9]+\.[0-9]+ kernel' | sort -u; } >> "$REP"

APEX_LABEL=$(lab "$SAMAPEX"); APEX_LABEL="${APEX_LABEL:-u:object_r:system_file:s0}"
: > "$PATCH.delete"; : > "$PATCH.changed"
for f in "$SR"/apex/com*.tethering*.*apex; do
  [[ -e "$f" ]] || continue
  echo "${f#"$ROOT"/}" >> "$PATCH.delete"; rm -f "$f"; echo "dibuang: ${f#"$ROOT"/}" >> "$REP"
done
cp "$CRAPEX" "$SR/apex/"; setfattr -n security.selinux -v "$APEX_LABEL" "$SR/apex/$(basename "$CRAPEX")"
echo "$REL/apex/$(basename "$CRAPEX")" >> "$PATCH.changed"
echo "dipasang: $REL/apex/$(basename "$CRAPEX") ($(du -h "$CRAPEX" | cut -f1))" >> "$REP"

# UprobeStats harus PASANGAN versi tethering: NetBpfLoad crDroid menyerahkan ke uprobestatsbpfload (wajib ada),
# versi Samsung gagal di kernel 4.x -> reboot,bpfloader-failed (log vayu 2026-11-30).
# + DnsResolver: netd Samsung butuh libnetd_resolv.so dari com.android.resolv versi pasangan (log 2026-11-30 #5)
# + CellBroadcast: anggota shared user android.uid.networkstack, harus satu sertifikat dengan Tethering crDroid
for MOD in uprobestats resolv cellbroadcast; do
CRUP=$(ls "$CR"/apex/com*.$MOD*.*apex 2>/dev/null | head -n1 || true)
if [[ -n "$CRUP" ]]; then
  for f in "$SR"/apex/com*.$MOD*.*apex; do
    [[ -e "$f" ]] || continue
    echo "${f#"$ROOT"/}" >> "$PATCH.delete"; rm -f "$f"; echo "dibuang: ${f#"$ROOT"/}" >> "$REP"
  done
  cp "$CRUP" "$SR/apex/"; setfattr -n security.selinux -v "$APEX_LABEL" "$SR/apex/$(basename "$CRUP")"
  echo "$REL/apex/$(basename "$CRUP")" >> "$PATCH.changed"; echo "dipasang: $REL/apex/$(basename "$CRUP")" >> "$REP"
fi
done
# /system/etc/bpf harus pasangan bpfloader crDroid (Rust): dengan file Samsung bpfloader exit 1 (log 2026-11-30 #3)
if [[ -d "$CR/etc/bpf" ]]; then
  L=$(lab "$SR/etc/bpf"); L="${L:-u:object_r:system_file:s0}"
  if [[ -d "$SR/etc/bpf" ]]; then
    (cd "$SR" && find etc/bpf -type f) | sed "s|^|$REL/|" >> "$PATCH.delete"; rm -rf "$SR/etc/bpf"; echo "dibuang: $REL/etc/bpf (Samsung)" >> "$REP"
  fi
  cp -a "$CR/etc/bpf" "$SR/etc/bpf"; chown -R 0:0 "$SR/etc/bpf"
  find "$SR/etc/bpf" -exec setfattr -n security.selinux -v "$L" {} \;
  (cd "$SR" && find etc/bpf -type f) | sed "s|^|$REL/|" >> "$PATCH.changed"; echo "dipasang: $REL/etc/bpf (crDroid)" >> "$REP"
fi
# bpfloader platform + rc-nya ikut crDroid supaya pasangan platform/mainline cocok
for b in bin/bpfloader bin/netbpfload; do
  if [[ -f "$CR/$b" ]]; then
    L=$(lab "$SR/$b"); [[ -z "$L" ]] && L=$(lab "$CR/$b")
    cp -f "$CR/$b" "$SR/$b"; chmod 755 "$SR/$b"; [[ -n "$L" ]] && setfattr -n security.selinux -v "$L" "$SR/$b"
    echo "$REL/$b" >> "$PATCH.changed"; echo "dipasang: $REL/$b" >> "$REP"
  elif [[ -f "$SR/$b" ]]; then
    echo "$REL/$b" >> "$PATCH.delete"; rm -f "$SR/$b"; echo "dibuang: $REL/$b (tidak ada di crDroid)" >> "$REP"
  fi
done
for r in etc/init/bpfloader.rc etc/init/netbpfload.rc; do
  if [[ -f "$CR/$r" ]]; then
    L=$(lab "$SR/etc/init/$(ls "$SR/etc/init" | head -n1)")
    cp -f "$CR/$r" "$SR/$r"; [[ -n "$L" ]] && setfattr -n security.selinux -v "$L" "$SR/$r"
    echo "$REL/$r" >> "$PATCH.changed"; echo "dipasang: $REL/$r" >> "$REP"
  elif [[ -f "$SR/$r" ]]; then
    echo "$REL/$r" >> "$PATCH.delete"; rm -f "$SR/$r"; echo "dibuang: $REL/$r" >> "$REP"
  fi
done
# Shared user android.uid.networkstack: NetworkStackGoogle/CaptivePortalLoginGoogle Samsung beda tanda tangan
# dengan Tethering crDroid -> PMS "Signature mismatch" -> system_server mati (log 2026-11-30 #6)
for pair in priv-app:NetworkStack app:CaptivePortalLogin; do
  dir=${pair%%:*}; n=${pair##*:}
  [[ -f "$CR/$dir/$n/$n.apk" ]] || continue
  for d in "$SR/$dir/${n}Google" "$SR/$dir/$n"; do
    [[ -d "$d" ]] || continue
    (cd "$SR" && find "${d#"$SR"/}" -type f) | sed "s|^|$REL/|" >> "$PATCH.delete"; rm -rf "$d"; echo "dibuang: ${d#"$ROOT"/}" >> "$REP"
  done
  L=$(lab "$SR/$dir"); L="${L:-u:object_r:system_file:s0}"
  mkdir -p "$SR/$dir/$n"; cp -f "$CR/$dir/$n/$n.apk" "$SR/$dir/$n/"
  setfattr -n security.selinux -v "$L" "$SR/$dir/$n"; setfattr -n security.selinux -v "$L" "$SR/$dir/$n/$n.apk"
  echo "$REL/$dir/$n/$n.apk" >> "$PATCH.changed"; echo "dipasang: $REL/$dir/$n (crDroid)" >> "$REP"
done
if [[ -f "$CR/etc/permissions/com.android.networkstack.xml" ]]; then
  cp -f "$CR/etc/permissions/com.android.networkstack.xml" "$SR/etc/permissions/"
  setfattr -n security.selinux -v u:object_r:system_file:s0 "$SR/etc/permissions/com.android.networkstack.xml"
  echo "$REL/etc/permissions/com.android.networkstack.xml" >> "$PATCH.changed"
fi
echo '```' >> "$REP"
umount "$T/crd"; rm -rf "$T"
exit 0
