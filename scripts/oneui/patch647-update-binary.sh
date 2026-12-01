#!/sbin/sh
# One UI 8 vayu - patch 6.47: rapikan ro.build.fingerprint supaya konsisten.
#  Masalah: ro.build.fingerprint tidak diset -> dihitung dari ro.product.* yg campur
#           -> "POCO/r9qxxx/vayu:16/...G990B..." (tidak ada di database Google).
#  Perbaikan: set eksplisit ke sidik asli yg SUDAH ada di ROM
#           (sama dgn ro.system.build.fingerprint / ro.product.build.fingerprint):
#           samsung/r9qxxx/qssi:16/BP2A.250605.031.A3/G990BXXSLIZH2:user/release-keys
#  Ini sidik S21 FE (SM-G990B) asli yg tersertifikasi, cocok dgn model yg dipakai
#  fitur audio/kamera Samsung. Tidak menyentuh keybox/atestasi.
#  Dibalik: hapus blok # vayu-fp-begin..end (atau flash pembatal).
OUTFD="/proc/self/fd/$2"
ui_print() { echo "ui_print $1" >> "$OUTFD"; echo "ui_print" >> "$OUTFD"; }
abort() { ui_print "GAGAL: $1"; umount /tmp/p647 2>/dev/null; exit 1; }
FP='samsung/r9qxxx/qssi:16/BP2A.250605.031.A3/G990BXXSLIZH2:user/release-keys'
ui_print "One UI 8 vayu - patch 6.47: rapikan sidik build"
for m in /system /mnt/system /system_root; do umount $m 2>/dev/null; done
B=/dev/block/mapper/system; [ -e $B ] || B=/dev/block/bootdevice/by-name/system
[ -e $B ] || abort "partisi system tidak ditemukan"
blockdev --setrw $B 2>/dev/null
N=/tmp/p647; mkdir -p $N; umount $N 2>/dev/null
mount -t ext4 -o rw $B $N || abort "gagal mount system (rw)"
S=$N/system; [ -d $S/apex ] || S=$N
F=$S/build.prop
grep -q 'ro.build.version.oneui' $F 2>/dev/null || { umount $N; abort "ini bukan system One UI port"; }
# buang baris fingerprint lama + blok lama, lalu tulis ulang (inode sama -> label SELinux tetap)
grep -v '^ro.build.fingerprint=' $F | grep -v '# vayu-fp' > /tmp/bp.tmp || abort "gagal baca build.prop"
printf '# vayu-fp-begin\nro.build.fingerprint=%s\n# vayu-fp-end\n' "$FP" >> /tmp/bp.tmp
grep -q 'ro.build.version.oneui' /tmp/bp.tmp || abort "hasil aneh, dibatalkan"
cat /tmp/bp.tmp > $F; rm -f /tmp/bp.tmp
ui_print "  ro.build.fingerprint = samsung/r9qxxx/.../G990BXXSLIZH2 (asli, konsisten)"
sync; umount $N
MI=/dev/block/bootdevice/by-name/misc
[ -e $MI ] && dd if=/dev/zero of=$MI bs=832 count=1 conv=notrunc 2>/dev/null
ui_print "Selesai. Reboot System, lalu daftar GSF (lihat panduan)."
exit 0
