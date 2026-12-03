#!/sbin/sh
# One UI 8 vayu - patch 6.61: file tuning Dolby (dax-default.xml dari vendor S21 FE).
#  Mesin Dolby One UI (DAX3, di audioserver) sudah jalan, tapi /vendor/etc/dolby/dax-default.xml
#  tidak ada -> tabel profil kosong -> Dolby menyala tanpa efek. Hanya memasang file itu.
OUTFD="/proc/self/fd/$2"; ZIP="$3"
ui_print() { echo "ui_print $1" >> "$OUTFD"; echo "ui_print" >> "$OUTFD"; }
N=/tmp/p661; T=/tmp/p661z
abort() { ui_print "GAGAL: $1"; rm -rf $T; umount $N 2>/dev/null; exit 1; }
pasang() {
  for m in /$1 /mnt/$1 /system_root; do umount $m 2>/dev/null; done
  B=/dev/block/mapper/$1; [ -e $B ] || B=/dev/block/bootdevice/by-name/$1
  [ -e $B ] || abort "partisi $1 tidak ada"
  blockdev --setrw $B 2>/dev/null; mkdir -p $N; umount $N 2>/dev/null
  mount -t ext4 -o rw $B $N || abort "gagal mount $1 (rw)"
}
ui_print "One UI 8 vayu - patch 6.61: tuning Dolby"
rm -rf $T; mkdir -p $T
unzip -o "$ZIP" 'vayu/*' -d $T >/dev/null 2>&1 || abort "gagal buka zip"
pasang vendor
L=$N/etc/vayu661.list
[ -f $L ] && abort "6.61 sudah terpasang"
LET=$(ls -Z $N/etc/audio_effects.xml 2>/dev/null | awk '{print $1}'); case "$LET" in u:object_r:*) ;; *) LET=u:object_r:vendor_configs_file:s0;; esac
: > $L
if [ ! -d $N/etc/dolby ]; then mkdir -p $N/etc/dolby; chmod 0755 $N/etc/dolby; chown 0:0 $N/etc/dolby; chcon $LET $N/etc/dolby; echo "dir $N/etc/dolby" >> $L; fi
d=$N/etc/dolby/dax-default.xml
if [ -f $d ]; then cp -p $d $d.vayu661; echo "rep $d" >> $L; else echo "new $d" >> $L; fi
cp -f $T/vayu/dax-default.xml $d || abort "salin gagal"
chmod 0644 $d; chown 0:0 $d; chcon $LET $d
chcon u:object_r:vendor_configs_file:s0 $L
ui_print "  + /vendor/etc/dolby/dax-default.xml ($LET)"
sync; umount $N; rm -rf $T
MI=/dev/block/bootdevice/by-name/misc
[ -e $MI ] && dd if=/dev/zero of=$MI bs=832 count=1 conv=notrunc 2>/dev/null
ui_print "Selesai. Reboot, lalu coba Dolby Atmos (profil Musik/Dinamis)."
exit 0
