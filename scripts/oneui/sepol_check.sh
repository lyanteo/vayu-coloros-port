#!/usr/bin/env bash
# Tiru cara init menyusun SELinux (split policy) secara offline: system One UI + vendor/odm MIUI.
# Kalau gagal di sini, HP pasti bootloop di init -> jangan diterbitkan.
# Pakai: sepol_check.sh <system_root> <product_root|-> <vendor_root> <odm_root|->
# (ide dari tools/secil_test.sh proyek emir34-34/oneui-poco-x8-pro)
set -uo pipefail
S="$1"; P="$2"; V="$3"; O="$4"
VER=$(cat "$V/etc/selinux/plat_sepolicy_vers.txt" 2>/dev/null | tr -d ' \n')
echo "versi policy vendor: ${VER:-?}"
A=("$S/etc/selinux/plat_sepolicy.cil" "$S/etc/selinux/mapping/$VER.cil")
for f in "$S/etc/selinux/mapping/$VER.compat.cil" "$S/etc/selinux/plat_sepolicy_genfs_$VER.cil" \
         "$S/system_ext/etc/selinux/system_ext_sepolicy.cil" "$S/system_ext/etc/selinux/mapping/$VER.cil" \
         "$P/etc/selinux/product_sepolicy.cil" "$P/etc/selinux/mapping/$VER.cil" \
         "$V/etc/selinux/plat_pub_versioned.cil" "$V/etc/selinux/vendor_sepolicy.cil" \
         "$O/etc/selinux/odm_sepolicy.cil"; do
  [[ -f "$f" ]] && A+=("$f")
done
printf '  %s\n' "${A[@]}"
secilc -m -M true -G -N -c 30 "${A[@]}" -o /tmp/sepolicy.bin -f /dev/null > /tmp/secilc.log 2>&1
rc=$?
tail -n 40 /tmp/secilc.log
echo "SECILC_EXIT=$rc"
exit $rc
