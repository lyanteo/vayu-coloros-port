#!/usr/bin/env bash
# Flash ColorOS port - POCO X3 Pro (vayu). HP harus dalam mode FASTBOOT.
set -e
cd "$(dirname "$0")"
fastboot devices
fastboot getvar product 2>&1 | grep -qi vayu || { echo "HP bukan vayu / tidak terdeteksi"; exit 1; }
echo "PERINGATAN: semua data di HP akan DIHAPUS. Ketik YA untuk lanjut:"; read -r ok; [ "$ok" = "YA" ] || exit 1
fastboot flash boot boot.img
[ -f dtbo.img ] && fastboot flash dtbo dtbo.img
fastboot --disable-verity --disable-verification flash vbmeta vbmeta.img
[ -f vbmeta_system.img ] && fastboot --disable-verity --disable-verification flash vbmeta_system vbmeta_system.img
for f in $(ls super_*.img | sort -V); do echo "Flash $f"; fastboot flash super "$f"; done
fastboot erase metadata || true
fastboot -w
fastboot reboot
echo "Selesai. Booting pertama bisa 5-10 menit."
