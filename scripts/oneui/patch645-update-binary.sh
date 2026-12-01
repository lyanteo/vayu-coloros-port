#!/sbin/sh
# One UI 8 vayu - patch 6.45: matikan log cerewet di build.prop (mode debug TETAP).
#  Baris tidak dihapus, hanya dikomentari dengan awalan "#vayu-off#" -> mudah dikembalikan.
#  system: persist.log.level, persist.log.semlevel, log.tag.*, persist.debug.coresight.config
#  vendor: log.tag.* (mis. APM_AudioPolicyManager=V)
#  File ditulis ulang lewat cat > (inode sama) supaya izin & label SELinux tidak berubah.
OUTFD="/proc/self/fd/$2"
ui_print() { echo "ui_print $1" >> "$OUTFD"; echo "ui_print" >> "$OUTFD"; }
abort() { ui_print "GAGAL: $1"; umount /tmp/p645 2>/dev/null; exit 1; }
PAT='^(persist\.log\.level|persist\.log\.semlevel|log\.tag\.[^=]*|persist\.debug\.coresight\.config)='
matikan() { # $1 = file build.prop
  F=$1; [ -f $F ] || return 0
  n=$(grep -cE "$PAT" $F)
  [ "$n" -gt 0 ] || { ui_print "  $2: tidak ada yang perlu diubah"; return 0; }
  cp -f $F /tmp/bp.bak
  sed -E "s/$PAT/#vayu-off#&/" /tmp/bp.bak > /tmp/bp.new || abort "sed gagal"
  [ "$(wc -l < /tmp/bp.new)" -eq "$(wc -l < /tmp/bp.bak)" ] || abort "hasil aneh, dibatalkan"
  cat /tmp/bp.new > $F; rm -f /tmp/bp.new /tmp/bp.bak
  ui_print "  $2: $n baris log dimatikan"
}
pasang() { # $1 nama partisi
  for m in /$1 /mnt/$1 /system_root; do umount $m 2>/dev/null; done
  B=/dev/block/mapper/$1; [ -e $B ] || B=/dev/block/bootdevice/by-name/$1
  [ -e $B ] || abort "partisi $1 tidak ditemukan"
  blockdev --setrw $B 2>/dev/null
  N=/tmp/p645; mkdir -p $N; umount $N 2>/dev/null
  mount -t ext4 -o rw $B $N || abort "gagal mount $1 (rw)"
}
ui_print "One UI 8 vayu - patch 6.45: bersihkan log cerewet"
pasang system
S=$N/system; [ -d $S/apex ] || S=$N
grep -q 'ro.build.version.oneui' $S/build.prop 2>/dev/null || { umount $N; abort "ini bukan system One UI port"; }
matikan $S/build.prop system
sync; umount $N
pasang vendor
matikan $N/build.prop vendor
sync; umount $N
MI=/dev/block/bootdevice/by-name/misc
[ -e $MI ] && dd if=/dev/zero of=$MI bs=832 count=1 conv=notrunc 2>/dev/null
ui_print "Selesai. Reboot System."
exit 0
