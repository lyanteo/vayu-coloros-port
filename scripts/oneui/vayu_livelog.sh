#!/system/bin/sh
# vayu (mode debug): logcat ditulis TERUS-MENERUS ke /cache/oneui_log/logcat_live.txt (bukan snapshot 2 detik),
# supaya baris terakhir sebelum crash/panic ikut tersimpan.
D=/cache/oneui_log
# Pencatat pra-init di ramdisk (vayulog) menulis mentah ke blok partisi cache offset 32 MiB selama 240 dtk.
# Selama /cache dipakai file log, tulisan mentah itu merusak isi file (log 2026-11-30 #27 berisi sampah).
# Hentikan anak vayulog: proses "init" selain pid 1 yang biner-nya bukan dari /system.
for p in /proc/[0-9]*; do
  n=${p#/proc/}; [ "$n" = 1 ] && continue
  [ "$(cat $p/comm 2>/dev/null)" = init ] || continue
  e=$(readlink $p/exe 2>/dev/null)
  case "$e" in /system/*|/apex/*|/vendor/*) ;; *) kill -9 $n 2>/dev/null && log -t vayu_livelog "vayulog dihentikan (pid $n, $e)";; esac
done
mkdir -p $D
[ -f $D/logcat_live.txt ] && mv -f $D/logcat_live.txt $D/logcat_live_sebelumnya.txt
[ -f $D/radio_live.txt ] && mv -f $D/radio_live.txt $D/radio_live_sebelumnya.txt
/system/bin/logcat -b radio -v threadtime -f $D/radio_live.txt -r 8192 -n 2 &
exec /system/bin/logcat -b main,system,crash,events -v threadtime -f $D/logcat_live.txt -r 16384 -n 2
