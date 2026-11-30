#!/system/bin/sh
# vayu (mode debug): logcat ditulis TERUS-MENERUS ke /cache/oneui_log/logcat_live.txt (bukan snapshot 2 detik),
# supaya baris terakhir sebelum crash/panic ikut tersimpan.
D=/cache/oneui_log
mkdir -p $D
[ -f $D/logcat_live.txt ] && mv -f $D/logcat_live.txt $D/logcat_live_sebelumnya.txt
exec /system/bin/logcat -b all -v threadtime -f $D/logcat_live.txt -r 16384 -n 1
