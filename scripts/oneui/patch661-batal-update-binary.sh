#!/sbin/sh
# PEMBATAL patch 6.61 (tuning Dolby)
OUTFD="/proc/self/fd/$2"
ui_print() { echo "ui_print $1" >> "$OUTFD"; echo "ui_print" >> "$OUTFD"; }
N=/tmp/p661b
abort() { ui_print "GAGAL: $1"; umount $N 2>/dev/null; exit 1; }
for m in /vendor /mnt/vendor /system_root; do umount $m 2>/dev/null; done
B=/dev/block/mapper/vendor; [ -e $B ] || B=/dev/block/bootdevice/by-name/vendor
blockdev --setrw $B 2>/dev/null; mkdir -p $N; mount -t ext4 -o rw $B $N || abort "gagal mount vendor"
ui_print "Pembatal patch 6.61 (tuning Dolby)"
L=$N/etc/vayu661.list; [ -f $L ] || abort "6.61 tidak terpasang"
sed "s#/tmp/p661/#$N/#" $L > /tmp/l661
while read k f; do case $k in
  rep) [ -f $f.vayu661 ] && cat $f.vayu661 > $f && rm -f $f.vayu661 ;;
  new) rm -f $f ;;
esac; done < /tmp/l661
while read k f; do [ "$k" = dir ] && rmdir $f 2>/dev/null; done < /tmp/l661
rm -f $L /tmp/l661; sync; umount $N
ui_print "Selesai. Reboot System."
exit 0
