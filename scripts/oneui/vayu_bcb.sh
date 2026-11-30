#!/system/bin/sh
# vayu (mode debug): kalau boot GAGAL (reboot/crash/panic apa pun sebelum boot selesai), HP otomatis
# masuk recovery, bukan bootloop. Caranya: perintah "boot-recovery" ditulis ke partisi misc di awal boot;
# bootloader Qualcomm membacanya di reboot berikutnya. 90 detik sesudah sys.boot_completed=1, perintah dihapus.
# Matikan: buat file /cache/vayu_tanpa_recovery (boot gagal akan reboot biasa lagi).
M=/dev/block/bootdevice/by-name/misc
[ -e $M ] || exit 0
F=/dev/.vayu_bcb
case "$1" in
arm)
  [ -e /cache/vayu_tanpa_recovery ] && exit 0
  { printf 'boot-recovery'; head -c 51 /dev/zero; printf 'recovery\n'; head -c 759 /dev/zero; } > $F
  ;;
clear)
  # tunggu 90 detik sesudah boot selesai: crash yang terjadi tepat sesudah boot juga tetap ke recovery
  sleep 90
  head -c 832 /dev/zero > $F
  ;;
*) exit 0 ;;
esac
dd if=$F of=$M bs=832 count=1 conv=notrunc,fsync 2>/dev/null
rm -f $F
log -t vayu_bcb "misc: $1"
exit 0
