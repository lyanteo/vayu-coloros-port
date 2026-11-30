#!/sbin/sh
# One UI 8 vayu - patch 6.8 (kumulatif: 6.4-6.7 + NetworkStack/CellBroadcast crDroid). TIDAK menghapus data.
# bpfloader Rust crDroid tetap exit 1 tanpa pesan di kernel log. Pembungkus menjalankannya dengan log ke
# /dev/kmsg (alasan gagal terlihat), lalu kalau gagal: set bpf.progs_loaded=1 dan lanjut boot.
OUTFD="/proc/self/fd/$2"; ZIP="$3"
ui_print() { echo "ui_print $1" >> "$OUTFD"; echo "ui_print" >> "$OUTFD"; }
abort() { ui_print "GAGAL: $1"; umount /tmp/p68s 2>/dev/null; exit 1; }
DEVNAME=$(getprop ro.product.device); [ -z "$DEVNAME" ] && DEVNAME=$(getprop ro.build.product)
case "$DEVNAME" in vayu|bhima) ;; *) abort "khusus POCO X3 Pro (vayu), terdeteksi: $DEVNAME";; esac
ui_print "One UI 8 vayu - patch 6.8: modul jaringan crDroid lengkap (BPF + DnsResolver + NetworkStack)"
T=/tmp/p68; rm -rf $T; mkdir -p $T; cd $T || abort tmp
unzip -o "$ZIP" 'bpf/*' com.android.uprobestats.capex com.android.resolv.capex bpfwrap 'ns/*' >/dev/null 2>&1 || abort "gagal membuka zip"
B=/dev/block/mapper/system; [ -e $B ] || B=/dev/block/bootdevice/by-name/system
[ -e $B ] || abort "partisi system tidak ditemukan"
for m in /system_root /system /mnt/system; do umount $m 2>/dev/null; done
blockdev --setrw $B 2>/dev/null
M=/tmp/p68s; mkdir -p $M; umount $M 2>/dev/null
mount -t ext4 -o rw $B $M || abort "gagal mount system (rw)"
S=$M/system; [ -d $S/apex ] || S=$M
grep -q 'ro.build.version.oneui' $S/build.prop 2>/dev/null || { umount $M; abort "ini bukan system One UI port"; }
L=u:object_r:system_file:s0
# 1) UprobeStats crDroid
rm -f $S/apex/*uprobestats* $S/system_ext/apex/*uprobestats* 2>/dev/null
cp -f $T/com.android.uprobestats.capex $S/apex/ || { umount $M; abort "salin uprobestats gagal"; }
chmod 0644 $S/apex/com.android.uprobestats.capex; chown 0:0 $S/apex/com.android.uprobestats.capex; chcon $L $S/apex/com.android.uprobestats.capex 2>/dev/null
ui_print "  + apex/com.android.uprobestats.capex (crDroid)"
# 1b) DnsResolver crDroid: netd butuh libnetd_resolv.so; com.google.android.resolv Samsung (370547060) tidak
#     menyediakannya untuk netd -> "CANNOT LINK EXECUTABLE netd" -> netd mati -> zygote restart -> rescueparty.
for f in $S/apex/*resolv* $S/system_ext/apex/*resolv*; do
  [ -e "$f" ] || continue
  [ -d $S/apex_samsung ] || mkdir -p $S/apex_samsung
  mv "$f" $S/apex_samsung/ 2>/dev/null || rm -f "$f"
done
cp -f $T/com.android.resolv.capex $S/apex/ || { umount $M; abort "salin resolv gagal"; }
chmod 0644 $S/apex/com.android.resolv.capex; chown 0:0 $S/apex/com.android.resolv.capex; chcon $L $S/apex/com.android.resolv.capex 2>/dev/null
ui_print "  + apex/com.android.resolv.capex (crDroid 361099999; Samsung di /system/apex_samsung)"
# 2) /system/etc/bpf crDroid
if [ -d $S/etc/bpf ] && [ ! -d $S/etc/bpf_samsung ]; then mv $S/etc/bpf $S/etc/bpf_samsung; fi
rm -rf $S/etc/bpf; cp -r $T/bpf $S/etc/bpf || { umount $M; abort "salin etc/bpf gagal"; }
chown -R 0:0 $S/etc/bpf; find $S/etc/bpf -type d -exec chmod 0755 {} \; ; find $S/etc/bpf -type f -exec chmod 0644 {} \;
chcon -R $L $S/etc/bpf 2>/dev/null
ui_print "  + etc/bpf (crDroid, Samsung di etc/bpf_samsung)"
# 3) pembungkus bpfloader
BL=$S/bin/bpfloader
[ -f $BL ] || { umount $M; abort "/system/bin/bpfloader tidak ada"; }
LB=$(ls -Z $BL 2>/dev/null | awk '{for(i=1;i<=NF;i++) if ($i ~ /^u:object_r:/) print $i}' | head -n1)
[ -n "$LB" ] || LB=u:object_r:bpfloader_exec:s0
if [ ! -f $S/bin/bpfloader.real ]; then mv $BL $S/bin/bpfloader.real || { umount $M; abort "rename gagal"; }; fi
cp -f $T/bpfwrap $BL || { umount $M; abort "salin pembungkus gagal"; }
chmod 0755 $BL $S/bin/bpfloader.real; chown 0:2000 $BL $S/bin/bpfloader.real
chcon $LB $BL 2>/dev/null; chcon $LB $S/bin/bpfloader.real 2>/dev/null
ui_print "  + bin/bpfloader -> pembungkus (asli: bin/bpfloader.real, label $LB)"
# 4) Shared user android.uid.networkstack: Tethering crDroid (sudah terpasang) beda tanda tangan dengan
#    NetworkStackGoogle + CellBroadcastService Google -> PMS "Signature mismatch" -> system_server mati.
#    Semua anggota shared user diganti versi crDroid (satu sertifikat yang sama, sudah dicek).
BK=$S/apex_samsung; mkdir -p $BK $S/app_samsung
for d in $S/priv-app/NetworkStackGoogle $S/priv-app/NetworkStack $S/app/CaptivePortalLoginGoogle $S/app/CaptivePortalLogin; do
  [ -d "$d" ] || continue
  n=$(basename $d); rm -rf $S/app_samsung/$n; mv "$d" $S/app_samsung/ 2>/dev/null || rm -rf "$d"
done
mkdir -p $S/priv-app/NetworkStack $S/app/CaptivePortalLogin
cp -f $T/ns/NetworkStack.apk $S/priv-app/NetworkStack/ || { umount $M; abort "salin NetworkStack gagal (system penuh?)"; }
cp -f $T/ns/CaptivePortalLogin.apk $S/app/CaptivePortalLogin/ || { umount $M; abort "salin CaptivePortalLogin gagal"; }
cp -f $T/ns/com.android.networkstack.xml $S/etc/permissions/ || { umount $M; abort "salin izin gagal"; }
for f in $S/apex/*cellbroadcast* $S/system_ext/apex/*cellbroadcast*; do
  [ -e "$f" ] || continue; mv "$f" $BK/ 2>/dev/null || rm -f "$f"
done
cp -f $T/ns/com.android.cellbroadcast.capex $S/apex/ || { umount $M; abort "salin cellbroadcast gagal"; }
for x in $S/priv-app/NetworkStack $S/app/CaptivePortalLogin; do chmod 0755 $x; chown 0:0 $x; chcon $L $x 2>/dev/null; done
for x in $S/priv-app/NetworkStack/NetworkStack.apk $S/app/CaptivePortalLogin/CaptivePortalLogin.apk $S/etc/permissions/com.android.networkstack.xml $S/apex/com.android.cellbroadcast.capex; do
  chmod 0644 $x; chown 0:0 $x; chcon $L $x 2>/dev/null
done
ui_print "  + NetworkStack, CaptivePortalLogin, apex cellbroadcast (crDroid; Samsung di app_samsung/apex_samsung)"
sync; cd /; umount $M; rm -rf $T
ui_print "Selesai. Reboot System (data tidak dihapus)."
ui_print "Kalau gagal lagi: TWRP -> Install ambil_log_oneui_vayu.zip"
exit 0
