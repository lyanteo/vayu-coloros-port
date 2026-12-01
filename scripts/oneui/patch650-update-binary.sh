#!/sbin/sh
# One UI 8 vayu - patch 6.50: pasang Dolby (DAP software, libswdap DAX3 3.10) dari vendor S21 FE.
#  Vendor MIUI tidak punya efek Dolby -> DolbyAtmosWrapper "instance is null".
#  Dipasang: libswdap (soundfx 32+64), libprofileparamstorage, libspatializerparamstorage,
#  libsecaudiocoreutils (32+64), /vendor/etc/dolby/dax-default.xml,
#  + daftarkan efek "dap" (uuid 6ab06da4..., tipe 46d279d9...) di audio_effects*.xml.
#  Baris tambahan diberi tanda <!-- vayu-dap --> supaya mudah dibatalkan.
OUTFD="/proc/self/fd/$2"; ZIP="$3"
ui_print() { echo "ui_print $1" >> "$OUTFD"; echo "ui_print" >> "$OUTFD"; }
abort() { ui_print "GAGAL: $1"; umount /tmp/p650 2>/dev/null; exit 1; }
lbl() { ls -Zd "$1" 2>/dev/null | awk '{print $1}'; }
ui_print "One UI 8 vayu - patch 6.50: Dolby (DAP)"
T=/tmp/p650z; rm -rf $T; mkdir -p $T
unzip -o "$ZIP" 'vayu/*' -d $T >/dev/null 2>&1 || abort "gagal buka zip"
D=$T/vayu/dolby
for m in /vendor /mnt/vendor; do umount $m 2>/dev/null; done
B=/dev/block/mapper/vendor; [ -e $B ] || B=/dev/block/bootdevice/by-name/vendor
[ -e $B ] || abort "partisi vendor tidak ada"
blockdev --setrw $B 2>/dev/null
N=/tmp/p650; mkdir -p $N; umount $N 2>/dev/null
mount -t ext4 -o rw $B $N || abort "gagal mount vendor (rw)"
[ -f $N/etc/audio_effects.xml ] || { umount $N; abort "audio_effects.xml tidak ada"; }
# cek ruang (butuh ~7 MB)
FREE=$(df -k $N | tail -1 | awk '{print $4}')
ui_print "  ruang kosong vendor: ${FREE} KB"
[ "$FREE" -gt 7500 ] || { umount $N; abort "vendor penuh (butuh ~7500 KB)"; }
LSO=$(lbl $N/lib64/soundfx/libbundlewrapper.so); LSO=${LSO:-u:object_r:vendor_file:s0}
LLB=$(lbl $N/lib64/libaudioutils.so); [ -n "$LLB" ] || LLB=$(lbl $N/lib64/libqcomvoiceprocessing.so); LLB=${LLB:-u:object_r:vendor_file:s0}
LET=$(lbl $N/etc/audio_effects.xml); LET=${LET:-u:object_r:vendor_configs_file:s0}
put() { # src dst label
  cp -f "$1" "$2" || abort "salin $2 gagal"; chmod 0644 "$2"; chown 0:0 "$2"; chcon "$3" "$2" 2>/dev/null
}
put $D/lib64/soundfx/libswdap.so $N/lib64/soundfx/libswdap.so $LSO
put $D/lib/soundfx/libswdap.so   $N/lib/soundfx/libswdap.so   $LSO
for f in libprofileparamstorage.so libspatializerparamstorage.so libsecaudiocoreutils.so; do
  [ -f $N/lib64/$f ] && ui_print "  (lib64/$f sudah ada, dibiarkan)" || put $D/lib64/$f $N/lib64/$f $LLB
  [ -f $N/lib/$f ]   && ui_print "  (lib/$f sudah ada, dibiarkan)"   || put $D/lib/$f   $N/lib/$f   $LLB
done
mkdir -p $N/etc/dolby; chmod 0755 $N/etc/dolby; chcon $LET $N/etc/dolby 2>/dev/null
put $D/etc/dolby/dax-default.xml $N/etc/dolby/dax-default.xml $LET
ui_print "  + library Dolby terpasang"
# daftarkan efek di xml (inode tetap)
for X in $N/etc/audio_effects.xml $N/etc/audio_effects_sec.xml; do
  [ -f $X ] || continue
  if grep -q 'vayu-dap' $X; then ui_print "  $(basename $X): sudah terdaftar"; continue; fi
  awk '{print}
    /<libraries>/{print "        <library name=\"dap\" path=\"libswdap.so\"/><!-- vayu-dap -->"}
    /<effects>/{print "        <effect name=\"dap\" library=\"dap\" uuid=\"6ab06da4-c516-4611-8166-452799218539\"/><!-- vayu-dap -->"}' $X > /tmp/ae.n || abort "awk gagal"
  [ "$(grep -c vayu-dap /tmp/ae.n)" = "2" ] || abort "xml tidak sesuai, dibatalkan"
  cat /tmp/ae.n > $X; rm -f /tmp/ae.n
  ui_print "  + efek dap didaftarkan di $(basename $X)"
done
sync; umount $N; rm -rf $T
MI=/dev/block/bootdevice/by-name/misc
[ -e $MI ] && dd if=/dev/zero of=$MI bs=832 count=1 conv=notrunc 2>/dev/null
ui_print "Selesai. Reboot System, lalu tes toggle Dolby Atmos sambil putar musik."
exit 0
