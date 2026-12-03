#!/sbin/sh
# Pembatal 6.56: kembalikan baris rc vendor yang ditandai "# vayu-656" + hapus vayu_bt_a2dp.rc.
OUTFD="/proc/self/fd/$2"
ui_print() { echo "ui_print $1" >> "$OUTFD"; echo "ui_print" >> "$OUTFD"; }
N=/tmp/p656b
abort() { ui_print "GAGAL: $1"; umount $N 2>/dev/null; exit 1; }
pasang() {
  for m in /$1 /mnt/$1 /system_root; do umount $m 2>/dev/null; done
  B=/dev/block/mapper/$1; [ -e $B ] || B=/dev/block/bootdevice/by-name/$1
  blockdev --setrw $B 2>/dev/null; mkdir -p $N; umount $N 2>/dev/null
  mount -t ext4 -o rw $B $N || abort "gagal mount $1"
}
ui_print "Pembatal 6.56"
pasang vendor
for f in $(grep -rl 'vayu-656' $N/etc/init 2>/dev/null); do
  awk '/# vayu-656 asli: disabled false/{d=1; next} /# vayu-656 asli: enable true/{e=1; next}
       d==1{sub(/disabled[ \t]+true/,"disabled false"); d=0} e==1{sub(/enable[ \t]+false/,"enable true"); e=0} {print}' $f > /tmp/rc.b || abort "awk gagal"
  cat /tmp/rc.b > $f; rm -f /tmp/rc.b; ui_print "  rc dipulihkan: ${f#$N}"
done
sync; umount $N
pasang system; S=$N/system; [ -d $S/apex ] || S=$N
rm -f $S/etc/init/vayu_bt_a2dp.rc; ui_print "  vayu_bt_a2dp.rc dihapus"
sync; umount $N
MI=/dev/block/bootdevice/by-name/misc
[ -e $MI ] && dd if=/dev/zero of=$MI bs=832 count=1 conv=notrunc 2>/dev/null
ui_print "Selesai. Reboot System."
exit 0
