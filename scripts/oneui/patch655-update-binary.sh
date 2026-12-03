#!/sbin/sh
# One UI 8 vayu - patch 6.55: Bluetooth berhenti mati sendiri.
#  BluetoothManagerService (APEX com.android.bt) memanggil ServiceManager.waitForService(
#  "vendor.samsung.hardware.bluetooth.ISehBluetooth/default"). HAL Samsung itu tidak ada di vendor MIUI,
#  jadi pemanggil (getProperty/readFile/setProperty/writeFile, dipakai saat BT menyala/menyambung)
#  menunggu SELAMANYA -> BT macet -> dimatikan.
#  Dipasang: layanan pengganti kecil (app_process) yang mendaftar dengan nama itu dan menjawab
#  seperti "HAL tidak tersedia" (String null, boolean false).
#   - /system/framework/vayu-sehbt.jar
#   - /system/etc/init/vayu_sehbt.rc
OUTFD="/proc/self/fd/$2"; ZIP="$3"
ui_print() { echo "ui_print $1" >> "$OUTFD"; echo "ui_print" >> "$OUTFD"; }
N=/tmp/p655; T=/tmp/p655z
abort() { ui_print "GAGAL: $1"; rm -rf $T; umount $N 2>/dev/null; exit 1; }
ui_print "One UI 8 vayu - patch 6.55: Bluetooth (layanan ISehBluetooth)"
rm -rf $T; mkdir -p $T
unzip -o "$ZIP" 'vayu/*' -d $T >/dev/null 2>&1 || abort "gagal buka zip"
for m in /system /mnt/system /system_root; do umount $m 2>/dev/null; done
B=/dev/block/mapper/system; [ -e $B ] || B=/dev/block/bootdevice/by-name/system
[ -e $B ] || abort "partisi system tidak ada"
blockdev --setrw $B 2>/dev/null
mkdir -p $N; umount $N 2>/dev/null
mount -t ext4 -o rw $B $N || abort "gagal mount system (rw)"
S=$N/system; [ -d $S/apex ] || S=$N
grep -q 'ro.build.version.oneui' $S/build.prop 2>/dev/null || abort "bukan system One UI port"
[ -x $S/bin/app_process64 ] || abort "app_process64 tidak ada"
FREE=$(df -k $N | tail -1 | awk '{print $4}')
[ "$FREE" -gt 64 ] || abort "system penuh"
cp -f $T/vayu/vayu-sehbt.jar $S/framework/vayu-sehbt.jar || abort "salin jar gagal"
chmod 0644 $S/framework/vayu-sehbt.jar; chown 0:0 $S/framework/vayu-sehbt.jar
chcon u:object_r:system_file:s0 $S/framework/vayu-sehbt.jar
cp -f $T/vayu/vayu_sehbt.rc $S/etc/init/vayu_sehbt.rc || abort "salin rc gagal"
chmod 0644 $S/etc/init/vayu_sehbt.rc; chown 0:0 $S/etc/init/vayu_sehbt.rc
chcon u:object_r:system_file:s0 $S/etc/init/vayu_sehbt.rc
ui_print "  + vayu-sehbt.jar + vayu_sehbt.rc"
sync; umount $N; rm -rf $T
MI=/dev/block/bootdevice/by-name/misc
[ -e $MI ] && dd if=/dev/zero of=$MI bs=832 count=1 conv=notrunc 2>/dev/null
ui_print "Selesai. Reboot System, lalu tes TWS."
exit 0
