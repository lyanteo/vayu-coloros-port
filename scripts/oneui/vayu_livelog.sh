#!/system/bin/sh
# vayu (mode debug): logcat ditulis TERUS-MENERUS ke /cache/oneui_log/logcat_live.txt (bukan snapshot 2 detik),
# supaya baris terakhir sebelum crash/panic ikut tersimpan.
D=/cache/oneui_log
# Pencatat pra-init di ramdisk (vayulog) menulis mentah ke blok partisi cache offset 32 MiB selama 240 dtk.
# Selama /cache dipakai file log, tulisan mentah itu merusak isi file (log 2026-11-30 #27 berisi sampah).
# Hentikan anak vayulog: proses "init" selain pid 1 yang biner-nya bukan dari /system.
mkdir -p $D
I=$D/livelog_info.txt; : > $I
for p in /proc/[0-9]*; do
  n=${p#/proc/}; [ "$n" = 1 ] && continue
  c=$(cat $p/comm 2>/dev/null); [ "$c" = init ] || continue
  e=$(readlink $p/exe 2>/dev/null); a=$(tr '\0' ' ' < $p/cmdline 2>/dev/null)
  echo "pid=$n exe=$e cmd=$a" >> $I
  case "$a" in *second_stage*|*subcontext*|*ueventd*|*selinux_setup*) continue;; esac
  case "$e" in /system/bin/init) continue;; esac
  kill -9 $n 2>/dev/null && echo "  -> dihentikan" >> $I || echo "  -> gagal kill" >> $I
done
[ -f $D/logcat_live.txt ] && mv -f $D/logcat_live.txt $D/logcat_live_sebelumnya.txt
[ -f $D/radio_live.txt ] && mv -f $D/radio_live.txt $D/radio_live_sebelumnya.txt
/system/bin/logcat -b radio -v threadtime -f $D/radio_live.txt -r 8192 -n 2 &
# HP sering dimatikan paksa (tombol) -> isi file yang belum di-flush jadi sampah. sync tiap 2 detik.
( while true; do sync; sleep 2; done ) &
exec /system/bin/logcat -b main,system,crash,events -v threadtime -f $D/logcat_live.txt -r 16384 -n 2
