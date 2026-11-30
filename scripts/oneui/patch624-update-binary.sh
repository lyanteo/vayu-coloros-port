#!/sbin/sh
# One UI 8 vayu - patch 6.24 (kumulatif 6.9-6.23 + bar sinyal): modul jaringan KEMBALI ke milik Samsung asli (G990BXXSLIZH2).
# Alasan: ConnectivityService dari Tethering crDroid (Android 16 QPR2) memanggil kelas framework
# NetworkPolicyManager$AllowedTransportsCallback yang tidak ada di framework One UI 8.0 (Android 16 QPR0)
# -> system_server mati. Kernel E404 memalsukan uname 5.15 untuk netbpfload, jadi modul Samsung dipakai lagi.
# Pembungkus bpfloader tetap dipasang (bin/bpfloader -> bpfwrap, asli Samsung -> bpfloader.real).
# TIDAK menghapus data.
OUTFD="/proc/self/fd/$2"; ZIP="$3"
ui_print() { echo "ui_print $1" >> "$OUTFD"; echo "ui_print" >> "$OUTFD"; }
abort() { ui_print "GAGAL: $1"; umount /tmp/p624s 2>/dev/null; exit 1; }
DEVNAME=$(getprop ro.product.device); [ -z "$DEVNAME" ] && DEVNAME=$(getprop ro.build.product)
case "$DEVNAME" in vayu|bhima) ;; *) abort "khusus POCO X3 Pro (vayu), terdeteksi: $DEVNAME";; esac
ui_print "One UI 8 vayu - patch 6.24: jaringan + layar + SIM + sinyal + bar sinyal + netbpfload untuk kernel 4.19"
T=/tmp/p624; rm -rf $T; mkdir -p $T; cd $T || abort tmp
unzip -o "$ZIP" 'sam/*' 'vayu/*' bpfwrap >/dev/null 2>&1 || abort "gagal membuka zip"
[ -s $T/sam/apex/com.google.android.tethering_compressed.apex ] || abort "isi zip tidak lengkap"
B=/dev/block/mapper/system; [ -e $B ] || B=/dev/block/bootdevice/by-name/system
[ -e $B ] || abort "partisi system tidak ditemukan"
for m in /system_root /system /mnt/system; do umount $m 2>/dev/null; done
blockdev --setrw $B 2>/dev/null
M=/tmp/p624s; mkdir -p $M; umount $M 2>/dev/null
mount -t ext4 -o rw $B $M || abort "gagal mount system (rw)"
S=$M/system; [ -d $S/apex ] || S=$M
grep -q 'ro.build.version.oneui' $S/build.prop 2>/dev/null || { umount $M; abort "ini bukan system One UI port"; }
L=u:object_r:system_file:s0
fin() { umount $M; abort "$1"; }
setf() { chown 0:0 "$1"; chmod 0644 "$1"; chcon $L "$1" 2>/dev/null; }
setd() { chown 0:0 "$1"; chmod 0755 "$1"; chcon $L "$1" 2>/dev/null; }
# 0) buang sisa crDroid dan cadangan lama (hemat ruang)
for x in tethering uprobestats resolv cellbroadcast; do rm -f $S/apex/*$x* $S/system_ext/apex/*$x* 2>/dev/null; done
rm -rf $S/apex_samsung $S/app_samsung
rm -rf $S/priv-app/NetworkStack $S/priv-app/NetworkStackGoogle $S/app/CaptivePortalLogin $S/app/CaptivePortalLoginGoogle
rm -f $S/etc/permissions/com.android.networkstack.xml
rm -f $S/bin/netbpfload $S/etc/init/bpfloader.rc
rm -rf $S/etc/bpf $S/etc/bpf_samsung
ui_print "  - modul jaringan crDroid dibuang"
# 1) APEX Samsung
for a in $T/sam/apex/*; do cp -f $a $S/apex/ || fin "salin $(basename $a) gagal (system penuh?)"; setf $S/apex/$(basename $a); done
ui_print "  + apex tethering, uprobestats, resolv, cellbroadcast (Samsung)"
# 2) NetworkStackGoogle + CaptivePortalLoginGoogle
mkdir -p $S/priv-app/NetworkStackGoogle $S/app/CaptivePortalLoginGoogle
cp -f $T/sam/NetworkStackGoogle/* $S/priv-app/NetworkStackGoogle/ || fin "salin NetworkStackGoogle gagal"
cp -f $T/sam/CaptivePortalLoginGoogle/* $S/app/CaptivePortalLoginGoogle/ || fin "salin CaptivePortalLoginGoogle gagal"
setd $S/priv-app/NetworkStackGoogle; setd $S/app/CaptivePortalLoginGoogle
for f in $S/priv-app/NetworkStackGoogle/* $S/app/CaptivePortalLoginGoogle/*; do setf $f; done
ui_print "  + NetworkStackGoogle, CaptivePortalLoginGoogle (Samsung)"
# 3) /system/etc/bpf Samsung
cp -r $T/sam/bpf $S/etc/bpf || fin "salin etc/bpf gagal"
find $S/etc/bpf -type d | while read d; do setd $d; done
find $S/etc/bpf -type f | while read f; do setf $f; done
cp -f $T/sam/init/netbpfload.rc $S/etc/init/netbpfload.rc || fin "salin netbpfload.rc gagal"
setf $S/etc/init/netbpfload.rc
ui_print "  + etc/bpf dan etc/init/netbpfload.rc (Samsung)"
# 4) bpfloader Samsung di balik pembungkus
LB=u:object_r:bpfloader_exec:s0
rm -f $S/bin/bpfloader $S/bin/bpfloader.real
cp -f $T/sam/bin/bpfloader $S/bin/bpfloader.real || fin "salin bpfloader gagal"
cp -f $T/bpfwrap $S/bin/bpfloader || fin "salin pembungkus gagal"
chmod 0755 $S/bin/bpfloader $S/bin/bpfloader.real; chown 0:2000 $S/bin/bpfloader $S/bin/bpfloader.real
chcon $LB $S/bin/bpfloader; chcon $LB $S/bin/bpfloader.real
ui_print "  + bin/bpfloader -> pembungkus, bin/bpfloader.real = Samsung asli"
# 5) netbpfload 4.19: salinan ditambal, di-bind ke /apex/com.android.tethering/bin/netbpfload saat boot
cp -f $T/vayu/netbpfload_vayu $S/bin/netbpfload_vayu || fin "salin netbpfload_vayu gagal"
chmod 0755 $S/bin/netbpfload_vayu; chown 0:2000 $S/bin/netbpfload_vayu; chcon u:object_r:bpfloader_exec:s0 $S/bin/netbpfload_vayu
cp -f $T/vayu/libnetd_updatable_vayu.so $S/lib64/libnetd_updatable_vayu.so || fin "salin libnetd_updatable_vayu gagal"
chmod 0644 $S/lib64/libnetd_updatable_vayu.so; chown 0:0 $S/lib64/libnetd_updatable_vayu.so; chcon u:object_r:system_lib_file:s0 $S/lib64/libnetd_updatable_vayu.so
cp -f $T/vayu/vayu_netbpfload.rc $S/etc/init/vayu_netbpfload.rc || fin "salin rc gagal"
setf $S/etc/init/vayu_netbpfload.rc
ui_print "  + bin/netbpfload_vayu + etc/init/vayu_netbpfload.rc + lib64/libnetd_updatable_vayu.so (BPF kernel 4.19)"
# 6) kepemilikan /data/system/locksettings.db diperbaiki tiap boot
cp -f $T/vayu/vayu_fix.rc $S/etc/init/vayu_fix.rc || fin "salin vayu_fix.rc gagal"
setf $S/etc/init/vayu_fix.rc
ui_print "  + etc/init/vayu_fix.rc (locksettings.db milik system)"
# 7) surfaceflinger: perintah ekstensi QTI 0x800/0x801/0x803/0x804 (composer QTI 3.1 Samsung) tidak dikenal
#    composer MIUI vayu -> seluruh frame ditolak (BAD_PARAMETER) -> layar tetap logo POCO. Dijadikan no-op.
cp -f $T/vayu/surfaceflinger_vayu $S/bin/surfaceflinger || fin "salin surfaceflinger gagal"
chmod 0755 $S/bin/surfaceflinger; chown 0:2000 $S/bin/surfaceflinger; chcon u:object_r:surfaceflinger_exec:s0 $S/bin/surfaceflinger
ui_print "  + bin/surfaceflinger (perintah QTI yang tidak didukung vayu dimatikan)"
# 8) boot gagal -> otomatis recovery (misc/BCB), dihapus saat boot selesai
cp -f $T/vayu/vayu_bcb.sh $S/bin/vayu_bcb.sh || fin "salin vayu_bcb.sh gagal"
chmod 0755 $S/bin/vayu_bcb.sh; chown 0:2000 $S/bin/vayu_bcb.sh; chcon u:object_r:system_file:s0 $S/bin/vayu_bcb.sh
ui_print "  + bin/vayu_bcb.sh (boot gagal -> masuk recovery sendiri)"
cp -f $T/vayu/vayu_livelog.sh $S/bin/vayu_livelog.sh || fin "salin vayu_livelog.sh gagal"
chmod 0755 $S/bin/vayu_livelog.sh; chown 0:2000 $S/bin/vayu_livelog.sh; chcon u:object_r:system_file:s0 $S/bin/vayu_livelog.sh
ui_print "  + bin/vayu_livelog.sh (logcat langsung ke /cache)"
# 9) SIM: RIL.getModemService() Samsung selalu "default" -> UiccController memakai HAL radio Samsung (SEH)
#    yang tidak ada di vayu -> RADIO_NOT_AVAILABLE -> SIM tidak terbaca. Ditambal jadi "qcom" -> jalur AOSP IRadio.
cp -f $T/vayu/telephony-common.jar $S/framework/telephony-common.jar || fin "salin telephony-common.jar gagal"
chmod 0644 $S/framework/telephony-common.jar; chown 0:0 $S/framework/telephony-common.jar; chcon u:object_r:system_file:s0 $S/framework/telephony-common.jar
ui_print "  + framework/telephony-common.jar (SIM lewat HAL radio Qualcomm + polling WLAN dilewati)"
# 14) Bar sinyal: SignalStrength.getVendorLevel() Samsung butuh SignalBarInfo dari RIL Samsung (tidak ada) -> 0 bar.
cp -f $T/vayu/framework.jar $S/framework/framework.jar || fin "salin framework.jar gagal"
chmod 0644 $S/framework/framework.jar; chown 0:0 $S/framework/framework.jar; chcon u:object_r:system_file:s0 $S/framework/framework.jar
ui_print "  + framework/framework.jar (bar sinyal dari level AOSP)"
# 10) KnoxGuard (pengunci kredit Samsung) dibuang: di HP non-Samsung statusnya "Error" -> layar terkunci KNOXGUARD
rm -rf $S/priv-app/KnoxGuard
ui_print "  - priv-app/KnoxGuard dibuang"
# 11) services.jar: KnoxGuardSeService (di system_server) juga mengunci layar saat status KG "Error".
#     Metode pengunci (setRemoteLockToLockscreen*, lockScreen, bindAndSetToLockScreen, shouldBlockCustomRom) jadi no-op.
#     + LockSettingsService.setKnoxGuard tidak mengunci, setRemoteLock mengabaikan lockType 3 (KnoxGuard, kode 8135).
cp -f $T/vayu/services.jar $S/framework/services.jar || fin "salin services.jar gagal"
chmod 0644 $S/framework/services.jar; chown 0:0 $S/framework/services.jar; chcon u:object_r:system_file:s0 $S/framework/services.jar
rm -f $S/framework/oat/arm64/services.odex $S/framework/oat/arm64/services.vdex $S/framework/oat/arm64/services.art
ui_print "  + framework/services.jar (KnoxGuard tidak bisa mengunci; odex lama dihapus)"
# 12) Sinyal seluler: modem sudah terdaftar (Telkomsel LTE HOME) tapi ServiceState tetap "tidak ada layanan".
#     Polling SST menunggu jawaban transport IWLAN (Wi-Fi calling) yang HAL-nya (vendor.qti...iwlan) tidak ada di
#     vendor MIUI -> polling tidak pernah selesai. Mode legacy = hanya transport seluler (WWAN).
grep -v '^ro.telephony.iwlan_operation_mode=' $S/build.prop > $S/build.prop.tmp && mv -f $S/build.prop.tmp $S/build.prop
echo 'ro.telephony.iwlan_operation_mode=legacy' >> $S/build.prop
chmod 0644 $S/build.prop; chown 0:0 $S/build.prop; chcon u:object_r:system_file:s0 $S/build.prop
ui_print "  + build.prop: ro.telephony.iwlan_operation_mode=legacy"
# 13) Layanan IWLAN Samsung (com.sec.epdg: IwlanNetworkService/DataService/QualifiedNetworksService) memakai HAL
#     vendor.qti...IIWlan yang tidak ada di vendor MIUI -> permintaan registrasi WLAN tidak pernah dijawab ->
#     polling ServiceState tidak pernah selesai (log: tidak ada "Poll ServiceState done" saat radio ON).
#     Tanpa aplikasinya, transport WLAN tidak terhubung dan polling langsung lanjut.
rm -rf $S/priv-app/EpdgService $S/priv-app/SmartEpdgTestApp
ui_print "  - priv-app/EpdgService dibuang (Wi-Fi Calling tidak didukung vendor vayu)"
sync; cd /; umount $M; rm -rf $T
# perintah recovery lama di misc dihapus supaya "Reboot System" benar-benar ke One UI
MI=/dev/block/bootdevice/by-name/misc
[ -e $MI ] && dd if=/dev/zero of=$MI bs=832 count=1 conv=notrunc 2>/dev/null && ui_print "  + misc dibersihkan"
ui_print "Selesai. Reboot System (data tidak dihapus)."
ui_print "Kalau gagal lagi: TWRP -> Install ambil_log_oneui_vayu.zip"
exit 0
