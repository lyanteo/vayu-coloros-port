# fungsi bersama zip rilis vayu (disisipkan ke tiap update-binary)
OUTFD="/proc/self/fd/$2"; ZIP="$3"
ui_print() { echo "ui_print $1" >> "$OUTFD"; echo "ui_print" >> "$OUTFD"; }
KB=/data/vayu_rilis
mnt_sys() { M=/tmp/vr_sys; B=/dev/block/mapper/system; [ -e $B ] || B=/dev/block/bootdevice/by-name/system
  for m in /system_root /system /mnt/system; do umount $m 2>/dev/null; done
  blockdev --setrw $B 2>/dev/null; mkdir -p $M; umount $M 2>/dev/null
  mount -t ext4 -o rw $B $M || return 1; S=$M/system; [ -d $S/apex ] || S=$M
  grep -q 'ro.build.version.oneui' $S/build.prop 2>/dev/null; }
mnt_ven() { V=/tmp/vr_ven; B2=/dev/block/mapper/vendor; [ -e $B2 ] || B2=/dev/block/bootdevice/by-name/vendor
  umount /vendor 2>/dev/null; blockdev --setrw $B2 2>/dev/null; mkdir -p $V; umount $V 2>/dev/null
  mount -t ext4 -o rw $B2 $V; }
data_ok() { [ -d /data/media ] || mount /data 2>/dev/null; [ -d /data/media ]; }
selesai() { sync; umount /tmp/vr_sys 2>/dev/null; umount /tmp/vr_ven 2>/dev/null; rm -rf /tmp/vr_x
  MI=/dev/block/bootdevice/by-name/misc; [ -e $MI ] && dd if=/dev/zero of=$MI bs=832 count=1 conv=notrunc 2>/dev/null; }
abort() { ui_print "GAGAL: $1"; selesai; exit 1; }
lewat() { ui_print "  = $1 (dilewati)"; selesai; exit 0; }
x() { rm -rf /tmp/vr_x; mkdir -p /tmp/vr_x; unzip -o "$ZIP" "$@" -d /tmp/vr_x >/dev/null 2>&1; }
