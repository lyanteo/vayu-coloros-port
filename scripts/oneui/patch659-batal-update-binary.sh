#!/sbin/sh
# One UI 8 vayu - PEMBATAL patch 6.59 (offload A2DP Samsung). Mengembalikan semua dari /vendor/etc/vayu659.list
OUTFD="/proc/self/fd/$2"; ZIP="$3"
ui_print() { echo "ui_print $1" >> "$OUTFD"; echo "ui_print" >> "$OUTFD"; }
N=/tmp/p659b
abort() { ui_print "GAGAL: $1"; umount $N 2>/dev/null; exit 1; }
pasang() {
  for m in /$1 /mnt/$1 /system_root; do umount $m 2>/dev/null; done
  B=/dev/block/mapper/$1; [ -e $B ] || B=/dev/block/bootdevice/by-name/$1
  [ -e $B ] || abort "partisi $1 tidak ada"
  blockdev --setrw $B 2>/dev/null; mkdir -p $N; umount $N 2>/dev/null
  mount -t ext4 -o rw $B $N || abort "gagal mount $1 (rw)"
}
ui_print "Pembatal patch 6.59 (offload A2DP Samsung)"
pasang vendor
L=$N/etc/vayu659.list
[ -f $L ] || abort "6.59 tidak terpasang (vayu659.list tidak ada)"
# daftar mencatat path saat mount di /tmp/p659 -> ganti ke mount sekarang
sed "s#/tmp/p659/#$N/#" $L > /tmp/l659
while read k f; do
  case $k in
    bin|rep|xml) if [ -f $f.vayu659 ]; then cat $f.vayu659 > $f && rm -f $f.vayu659; ui_print "  pulih: ${f#$N}"; else ui_print "  ! backup hilang: ${f#$N}"; fi ;;
    new) rm -f $f; ui_print "  hapus: ${f#$N}" ;;
    hwc) awk '/^# vayu-659$/{skip=1; next} skip{skip=0; next} {print}' $f > /tmp/hc.n && cat /tmp/hc.n > $f; rm -f /tmp/hc.n; ui_print "  label hwservice dihapus" ;;
  esac
done < /tmp/l659
rm -f $L /tmp/l659
sync; umount $N
MI=/dev/block/bootdevice/by-name/misc
[ -e $MI ] && dd if=/dev/zero of=$MI bs=832 count=1 conv=notrunc 2>/dev/null
ui_print "Selesai. Reboot System."
exit 0
