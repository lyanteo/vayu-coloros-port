#!/system/bin/sh
# Patch 6.65 (stabilitas): com.qualcomm.qti.cne tidak crash lagi ("NetworkCallback was not registered").
# Butuh cne_vayu665.apk di /sdcard/Download
# Pasang: su --mount-master -c "sh /sdcard/Download/pasang665.sh"
# Batal:  su --mount-master -c "sh /sdcard/Download/pasang665.sh batal"
N=/sdcard/Download/cne_vayu665.apk
[ "$(id -u)" = 0 ] || { echo "harus root"; exit 1; }
A=$(pm path com.qualcomm.qti.cne | head -1 | cut -d: -f2)
[ -n "$A" ] || { echo "GAGAL: app CNE tidak ditemukan"; exit 1; }
case "$A" in /data/*) echo "GAGAL: CNE versi update di /data ($A), tidak dipatch"; exit 1;; esac
D=${A%/*}; echo "app: $A"
MP=$(df "$A" 2>/dev/null | tail -1 | awk '{print $NF}'); echo "partisi: $MP"
rw() { mount -o rw,remount "$MP" 2>/dev/null; touch $D/.t 2>/dev/null && rm -f $D/.t; }
ro() { sync; mount -o ro,remount "$MP" 2>/dev/null; }
rw || { echo "GAGAL: $MP tidak bisa ditulis dari Termux"; exit 1; }
if [ "$1" = batal ]; then
  [ -f $A.vayu665 ] || { ro; echo "6.65 tidak terpasang"; exit 1; }
  cat $A.vayu665 > $A && rm -f $A.vayu665; [ -d $D/oat.vayu665 ] && mv $D/oat.vayu665 $D/oat
  ro; echo "Dibatalkan. Reboot."; exit 0
fi
[ -f $A.vayu665 ] && { ro; echo "6.65 sudah terpasang"; exit 1; }
[ "$(md5sum $A | cut -c1-32)" = 0fa51ead293190ccb155686b21c6cfa3 ] || { ro; echo "GAGAL: CNE beda versi"; exit 1; }
[ "$(md5sum $N | cut -c1-32)" = e3d8b5e711a84a9b90042194124cbfd4 ] || { ro; echo "GAGAL: cne_vayu665.apk tidak ada / rusak"; exit 1; }
cp -p $A $A.vayu665 || { ro; echo "GAGAL backup"; exit 1; }
cat $N > $A || { cat $A.vayu665 > $A; ro; echo "GAGAL tulis (dikembalikan)"; exit 1; }
[ -d $D/oat ] && mv $D/oat $D/oat.vayu665
ro
echo "OK: 6.65 terpasang. Reboot."
