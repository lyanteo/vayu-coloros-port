#!/sbin/sh
# One UI 8 vayu - pasang Kamera MIUI/Leica (com.android.camera) dari crDroid vayu.
#  - APK -> system/priv-app (atau product/priv-app kalau system penuh) + izin privapp/default/hiddenapi
#  - lib JNI & klien campostproc -> system/lib64 (simbol sudah dicek cocok dengan lib Samsung)
#  - product/etc/build.prop: izinkan com.android.camera memakai kamera aux (ultrawide/makro) & vendor tag
OUTFD="/proc/self/fd/$2"; ZIP="$3"
ui_print() { echo "ui_print $1" >> "$OUTFD"; echo "ui_print" >> "$OUTFD"; }
abort() { ui_print "GAGAL: $1"; cd /; umount /tmp/cams 2>/dev/null; umount /tmp/camp 2>/dev/null; rm -rf /tmp/cam; exit 1; }
setf() { chmod $2 "$1"; chown 0:0 "$1"; chcon u:object_r:system_file:s0 "$1"; }
ui_print "One UI 8 vayu - pasang Kamera MIUI (Leica)"
for m in /system_root /system /mnt/system /product; do umount $m 2>/dev/null; done
B=/dev/block/mapper/system; [ -e $B ] || B=/dev/block/bootdevice/by-name/system
P=/dev/block/mapper/product; [ -e $P ] || P=/dev/block/bootdevice/by-name/product
blockdev --setrw $B 2>/dev/null; blockdev --setrw $P 2>/dev/null
M=/tmp/cams; N=/tmp/camp; mkdir -p $M $N
mount -t ext4 -o rw $B $M || abort "gagal mount system (rw)"
mount -t ext4 -o rw $P $N || abort "gagal mount product (rw)"
S=$M/system; [ -d $S/apex ] || S=$M
grep -q 'ro.build.version.oneui' $S/build.prop 2>/dev/null || abort "ini bukan system One UI port"
FS=$(df -k $M | tail -1 | awk '{print $4}'); FP=$(df -k $N | tail -1 | awk '{print $4}')
ui_print "  ruang kosong: system ${FS} KB, product ${FP} KB"
[ "$FS" -gt 2048 ] || abort "system penuh (butuh 2 MB untuk lib)"
# buang pemasangan lama (kalau ada)
rm -rf $S/priv-app/MiuiCamera $N/priv-app/MiuiCamera
FS=$(df -k $M | tail -1 | awk '{print $4}'); FP=$(df -k $N | tail -1 | awk '{print $4}')
if [ "$FS" -gt 180000 ]; then R=$S; RN=system
elif [ "$FP" -gt 180000 ]; then R=$N; RN=product
else abort "ruang tidak cukup (butuh ~170 MB di system atau product)"; fi
T=/tmp/cam; rm -rf $T; mkdir -p $T; cd $T || abort tmp
unzip -o "$ZIP" 'vayu/*' >/dev/null 2>&1 || abort "gagal membuka zip"
mkdir -p $R/priv-app/MiuiCamera $R/etc/permissions $R/etc/default-permissions $R/etc/sysconfig
chmod 0755 $R/priv-app/MiuiCamera; chcon u:object_r:system_file:s0 $R/priv-app/MiuiCamera
cp -f vayu/MiuiCamera/MiuiCamera.apk $R/priv-app/MiuiCamera/ || abort "salin APK gagal (ruang?)"
setf $R/priv-app/MiuiCamera/MiuiCamera.apk 0644
for x in permissions/privapp-permissions-miuicamera.xml default-permissions/miuicamera-permissions.xml sysconfig/miuicamera-hiddenapi-package-whitelist.xml; do
  cp -f vayu/etc/$x $R/etc/$x || abort "salin $x gagal"; setf $R/etc/$x 0644
done
ui_print "  + Kamera MIUI di $RN/priv-app"
for l in vayu/lib64/*.so; do cp -f $l $S/lib64/ || abort "salin lib gagal"; setf $S/lib64/$(basename $l) 0644; done
ui_print "  + 5 lib kamera di system/lib64"
F=$N/etc/build.prop
sed -i '/# vayu-cam-begin/,/# vayu-cam-end/d' $F
cat >> $F <<'PR'
# vayu-cam-begin
camera.disable_zsl_mode=true
vendor.camera.aux.packagelist=org.codeaurora.snapcam,com.android.camera,com.xiaomi.cameratest,com.xiaomi.factory.mmi,com.xiaomi.runin
persist.vendor.camera.privapp.list=org.codeaurora.snapcam,com.android.camera
# vayu-cam-end
PR
ui_print "  + properti kamera (aux/ultrawide)"
sync; cd /; umount $M; umount $N; rm -rf $T
MI=/dev/block/bootdevice/by-name/misc
[ -e $MI ] && dd if=/dev/zero of=$MI bs=832 count=1 conv=notrunc 2>/dev/null
ui_print "Selesai. Reboot System."
exit 0
