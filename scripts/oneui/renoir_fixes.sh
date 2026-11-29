#!/usr/bin/env bash
# Perbaikan yang terbukti di port One UI 8 renoir (github.com/janhurn9400/oneui-renoir, Apache-2.0):
# One UI 8.0 resmi di atas vendor MIUI asli (API 30). Diterapkan ulang di sini untuk vayu, dengan cek
# keberadaan file (vayu berbeda), tidak ada yang wajib. File diubah di tempat (inode & label SELinux tetap).
# Pakai: renoir_fixes.sh system <root /system> <laporan>
#        renoir_fixes.sh product <root product> <laporan>
#        renoir_fixes.sh vendor <root vendor> <root odm|-> <laporan>
set -uo pipefail
MODE=$1
say() { echo "== renoir-fix: $*"; echo "- renoir-fix: $*" >> "$REPORT"; }
lab() { getfattr --only-values -n security.selinux "$1" 2>/dev/null || true; }
setlab() { [[ -n "$1" ]] && setfattr -n security.selinux -v "$1" "${@:2}" 2>/dev/null || true; }
inplace() { # inplace <file> <python-code using s>  -> s diubah, ditulis ke inode yang sama
  python3 -I - "$1" "$2" <<'PY'
import sys
p, code = sys.argv[1], sys.argv[2]
s = open(p, encoding='utf-8', errors='surrogateescape').read()
env = {'s': s, 're': __import__('re')}
exec(code, env)
if env['s'] != s:
    with open(p, 'r+', encoding='utf-8', errors='surrogateescape') as f:
        f.write(env['s']); f.truncate()
    print('diubah')
else:
    print('tidak berubah')
PY
}

case "$MODE" in
system)
  SR=$2; REPORT=$3
  # (1) Fabric Key crypto Samsung butuh keymaster Samsung: abort, dan manifest VINTF-nya membuat klien
  #     menunggu -> system_server restart ~35x lalu layar hitam (renoir boot 4). cppreopts/recovery-persist
  #     tidak berguna tanpa system_other / recovery Samsung.
  for f in bin/fabric_crypto etc/init/fabric_crypto.rc etc/vintf/manifest/fabric_crypto_manifest.xml \
           etc/init/cppreopts.rc etc/init/recovery-persist.rc; do
    [[ -e "$SR/$f" ]] && { rm -f "$SR/$f"; say "hapus /system/$f"; }
  done
  # (1b) UprobeStats: NetBpfLoad menyerahkan ke uprobestatsbpfload, program uprobe ditolak kernel 4.14/4.19
  #      (EPERM) -> bpfloader gagal -> reboot,bpfloader-failed (log vayu 2026-11-30, kedua kernel).
  for f in "$SR"/apex/*uprobestats* "$SR"/system_ext/apex/*uprobestats*; do
    [[ -e "$f" ]] && { rm -f "$f"; say "hapus ${f#"$SR"/} (bpfloader-failed di kernel 4.x)"; }
  done
  # (2) Framework Samsung hanya menyatakan vendor-ndk 33 -> "Vndk version 30 is not supported",
  #     Build.isBuildConsistent() gagal ("internal problem" tiap boot, renoir boot 10).
  for MD in "$SR/system_ext/etc/vintf/manifest" "$SR/etc/vintf/manifest"; do
    [[ -d "$MD" ]] || continue
    L=$(lab "$(ls "$MD"/*.xml 2>/dev/null | head -n1)")
    cat > "$MD/oneui-vayu-vndk30.xml" <<'XML'
<manifest version="1.0" type="framework">
    <vendor-ndk>
        <version>30</version>
    </vendor-ndk>
</manifest>
XML
    chmod 0644 "$MD/oneui-vayu-vndk30.xml"; setlab "${L:-u:object_r:system_file:s0}" "$MD/oneui-vayu-vndk30.xml"
    say "VINTF: vendor-ndk 30 dinyatakan (${MD#"$SR"/})"; break
  done
  # (3) Sidik jari: layanan Samsung memakai HAL Samsung kecuali tipe manufaktur memuat "jdm"
  #     (FP_FEATURE_USE_AOSP_HAL). Sensor vayu di tombol power -> "side".
  FF="$SR/etc/floating_feature.xml"
  if [[ -f "$FF" ]]; then
    r=$(inplace "$FF" '
import re
s = re.sub(r"(<SEC_FLOATING_FEATURE_COMMON_CONFIG_DEVICE_MANUFACTURING_TYPE>)[^<]*(</)", r"\1jdm\2", s)
s = re.sub(r"(<SEC_FLOATING_FEATURE_BIOAUTH_CONFIG_FINGERPRINT_FEATURES>)[^<]*(</)", r"\1side\2", s)
')
    say "floating_feature: manufaktur=jdm, sidik jari=side ($r)"
  fi
  # (4) Aplikasi Samsung ber-uid OEM (5000-5999) tanpa entri seapp -> zygote abort (renoir boot 10).
  for SC in "$SR/system_ext/etc/selinux/system_ext_seapp_contexts" "$SR/etc/selinux/plat_seapp_contexts"; do
    [[ -f "$SC" ]] || continue
    grep -q '^user=oem_\*' "$SC" || { echo 'user=oem_* seinfo=platform domain=system_app type=system_app_data_file' >> "$SC"; say "seapp: uid OEM -> system_app (${SC#"$SR"/})"; }
    break
  done
  ;;
product)
  PR=$2; REPORT=$3; BP="$PR/etc/build.prop"; [[ -f "$BP" ]] || BP="$PR/build.prop"
  [[ -f "$BP" ]] || { say "build.prop product tidak ada, dilewati"; exit 0; }
  # (5) /dev/block/persistent Samsung tidak ada -> PersistentDataBlockService gagal -> "init timeout" di
  #     boot phase 500 -> system_server crash loop (renoir boot 7). vayu punya partisi frp.
  r=$(inplace "$BP" '
import re
s = re.sub(r"(?m)^ro\.frp\.pst=.*$", "ro.frp.pst=/dev/block/bootdevice/by-name/frp", s)
if "ro.frp.pst=" not in s: s += "\nro.frp.pst=/dev/block/bootdevice/by-name/frp\n"
')
  say "ro.frp.pst -> /dev/block/bootdevice/by-name/frp ($r)"
  # (6) Tanpa Knox/TIMA, tanpa partisi optics (CSC) -> nilai perangkat (renoir boot 12).
  cat >> "$BP" <<'PROPS'

# --- port One UI vayu (dari port renoir) ---
ro.config.knox=false
ro.config.dmverity=false
ro.csc.sales_code=EUX
ro.csc.countryiso_code=DE
ro.csc.country_code=GERMANY
persist.omc.sales_code=EUX
ro.product_ship=true
ro.sf.lcd_density=440
PROPS
  say "props product: knox=false, dmverity=false, CSC EUX, density 440"
  ;;
vendor)
  V=$2; OD=$3; REPORT=$4
  # (7) Init Android 15+ tidak membaca /vendor/default.prop lagi -> gabung ke build.prop.
  if [[ -f "$V/default.prop" ]]; then
    { echo; echo "# --- digabung dari /vendor/default.prop (port One UI vayu)"; cat "$V/default.prop"; } >> "$V/build.prop"
    rm -f "$V/default.prop"; say "vendor/default.prop digabung ke vendor/build.prop"
  fi
  # (8) Policy vendor diubah -> harus dikompilasi saat boot: buang precompiled.
  for d in "$V/etc/selinux" "${OD%/}/etc/selinux"; do
    [[ -d "$d" ]] || continue
    ls "$d"/precompiled_sepolicy* >/dev/null 2>&1 && { rm -f "$d"/precompiled_sepolicy*; say "hapus precompiled_sepolicy di ${d#"$(dirname "$V")"/}"; }
  done
  # (9) Audio: port MULTIROUTE dihapus di Android 16 -> parser membuang seluruh file (cuma speaker).
  #     audioserver Samsung hanya membaca *_sec.xml (tanpa audio_effects_sec.xml audioserver abort, renoir boot 10).
  AP=""
  for c in "$V"/etc/audio/sku_*/audio_policy_configuration.xml "$V/etc/audio_policy_configuration.xml" "$V"/etc/audio/audio_policy_configuration.xml; do
    [[ -f "$c" ]] && { AP=$c; break; }
  done
  FIXMR='
import re
s = re.sub(r"\n[ \t]*<devicePort tagName=\"[^\"]*\" type=\"AUDIO_DEVICE_OUT_MULTIROUTE\".*?</devicePort>", "", s, flags=re.S)
s = re.sub(r"\n[ \t]*<route type=\"mix\" sink=\"Multiroute\"\s+sources=\"[^\"]*\"\s*/>", "", s)
'
  if [[ -n "$AP" ]]; then
    say "audio policy: ${AP#"$V"/} MULTIROUTE dibuang ($(inplace "$AP" "$FIXMR"))"
    L=$(lab "$AP")
    if [[ ! -e "$V/etc/audio_policy_configuration_sec.xml" ]]; then
      install -m 0644 -o root -g root "$AP" "$V/etc/audio_policy_configuration_sec.xml"; setlab "$L" "$V/etc/audio_policy_configuration_sec.xml"
      say "audio: audio_policy_configuration_sec.xml dibuat dari ${AP#"$V"/}"
    fi
  else say "audio policy vendor tidak ditemukan"; fi
  for e in audio_effects.xml audio_effects.conf; do
    [[ -f "$V/etc/$e" && ! -e "$V/etc/audio_effects_sec.xml" && "$e" == *.xml ]] || continue
    install -m 0644 -o root -g root "$V/etc/$e" "$V/etc/audio_effects_sec.xml"; setlab "$(lab "$V/etc/$e")" "$V/etc/audio_effects_sec.xml"
    say "audio: audio_effects_sec.xml dibuat"
  done
  # (10) Getar: dengan HAL Xiaomi/QTI terdaftar sebagai IVibrator/default, libvibratorservice Samsung meminta
  #      ekstensi ISehVibrator dan dereferensi null -> system_server SIGSEGV loop (renoir boot 5).
  #      Ganti nama instance (biner + manifest, panjang sama) -> tanpa getar dulu, tapi system_server hidup.
  VX=$(python3 -I - "$V"/etc/vintf/manifest/*.xml "$V"/etc/vintf/manifest.xml <<'PY' 2>/dev/null || true
import re, sys
for p in sys.argv[1:]:
    try: s = open(p).read()
    except OSError: continue
    for b in re.findall(r"<hal\b.*?</hal>", s, re.S):
        if 'format="aidl"' in b and "android.hardware.vibrator" in b and ("IVibrator/default" in b or "<instance>default</instance>" in b):
            print(p); sys.exit(0)
PY
)
  if [[ -n "$VX" ]]; then
    BIN=""
    for b in "$V"/bin/hw/*vibrator*; do [[ -f "$b" ]] && BIN=$b && break; done
    if [[ -n "$BIN" ]]; then
      r=$(python3 -I - "$BIN" <<'PY'
import sys
p = sys.argv[1]; d = open(p, 'rb').read()
for old in (b'IVibrator/default\0', b'/default\0'):
    if d.count(old) == 1:
        new = old.replace(b'default', b'vayuvib')
        i = d.index(old)
        with open(p, 'r+b') as f: f.seek(i); f.write(new)
        print('ok', old.decode().strip('\0')); break
else:
    print('lewat')
PY
)
      if [[ $r == ok* ]]; then
        inplace "$VX" '
import re
def fix(m):
    b = m.group(0)
    if "android.hardware.vibrator" not in b: return b
    return b.replace("IVibrator/default", "IVibrator/vayuvib").replace("<instance>default</instance>", "<instance>vayuvib</instance>")
s = re.sub(r"<hal\b.*?</hal>", fix, s, flags=re.S)
' >/dev/null
        say "getar: HAL ${BIN#"$V"/} dipindah ke IVibrator/vayuvib (cegah SIGSEGV system_server; getar mati dulu)"
      else say "getar: string instance di ${BIN#"$V"/} tidak unik, tidak diubah (risiko SIGSEGV system_server)"; fi
    fi
  fi
  # (11) Aplikasi pembayaran/keamanan Xiaomi butuh framework MIUI.
  for a in MipayService SoterService IFAAService CACertService; do
    [[ -d "$V/app/$a" ]] && { rm -rf "$V/app/$a"; say "hapus vendor/app/$a"; }
  done
  # (12) USB: aturan configfs AOSP (init.usb.configfs.rc Samsung semuanya dikomentari).
  RC="$(dirname "$0")/oneui-vayu-usb.rc"
  if grep -rqs 'functions/ffs.adb' "$V"/etc/init/; then
    say "USB: vendor sudah punya aturan configfs adb, aturan AOSP tidak dipasang"
  elif [[ -f "$RC" ]]; then
    install -m 0644 -o root -g root "$RC" "$V/etc/init/oneui-vayu-usb.rc"
    setlab "$(lab "$(ls "$V"/etc/init/*.rc | head -n1)")" "$V/etc/init/oneui-vayu-usb.rc"
    say "USB: aturan configfs AOSP dipasang (adb/mtp)"
  fi
  ;;
esac
exit 0
