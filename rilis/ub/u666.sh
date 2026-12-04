ui_print "6.66 + 6.67 heatmap & SMD-daemon dihentikan"
mnt_sys || abort "gagal mount system"
F1=$S/etc/init/vayu_stabil.rc; F2=$S/etc/init/vayu_stabil2.rc
if [ "$MODE" = batal ]; then rm -f $F1 $F2; ui_print "  - vayu_stabil(2).rc"; selesai; exit 0; fi
[ -f $F1 ] && [ -f $F2 ] && lewat "6.66/6.67 sudah terpasang"
printf '# vayu 6.66: heatmap butuh /efs (tidak ada di vayu)\non property:init.svc.heatmap=running\n    stop heatmap\n' > $F1
printf '# vayu 6.67: SMD-daemon keluar 255 tiap 60 detik\non property:init.svc.SMD-daemon=running\n    stop SMD-daemon\n' > $F2
chmod 0644 $F1 $F2; chown 0:0 $F1 $F2; chcon u:object_r:system_file:s0 $F1 $F2
ui_print "  + vayu_stabil.rc, vayu_stabil2.rc"; selesai; exit 0
