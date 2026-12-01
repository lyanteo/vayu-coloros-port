#!/system/bin/sh
# Uji lampu layar vayu v2: catat KEDUA node backlight (panel0 & wled) + siapa yang menulisnya.
D=/cache/oneui_log; mkdir -p $D; O=$D/uji_lampu.txt
P=/sys/class/backlight/panel0-backlight/brightness
W=/sys/class/backlight/backlight/brightness
{
echo "== info $(date)"
for f in /sys/class/backlight/*/max_brightness /sys/class/backlight/*/brightness; do echo "$f=$(cat $f 2>/dev/null)"; done
echo "== HAL lampu & layanan layar (path /sys yang dipakai)"
for b in /vendor/bin/hw/*light* /vendor/lib64/hw/*light* /vendor/bin/hw/*displayfeature* /vendor/lib64/libdisplayfeature* /vendor/lib64/hw/displayfeature* /vendor/bin/hw/*citsensor* /vendor/lib64/libsdm-disp-vndapis.so /vendor/lib64/libsdmcore.so; do
  [ -f $b ] || continue; echo "-- $b"; grep -aoE '/sys/[A-Za-z0-9_/.%-]*(backlight|brightness|bl_|wled|hbm|dimming)[A-Za-z0-9_/.%-]*' $b | sort -u | head -20
done
echo "== proses berjalan (light/display/cit)"
ps -A -o PID,NAME 2>/dev/null | grep -iE 'light|display|cit|sensor|composer' 
echo "== sampling (uptime panel0 wled)"
} > $O 2>&1
S=$(cut -d' ' -f1 /proc/uptime); E=${S%.*}; E=$((E+180)); last=""
while :; do
  u=$(cut -d' ' -f1 /proc/uptime); [ ${u%.*} -ge $E ] && break
  v="$(cat $P 2>/dev/null) $(cat $W 2>/dev/null)"
  [ "$v" != "$last" ] && echo "$u $v" >> $O && last="$v"
  sleep 0.01
done
echo "== selesai" >> $O; sync
