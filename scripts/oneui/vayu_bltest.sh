#!/system/bin/sh
# Uji lampu layar vayu: catat setiap perubahan nilai backlight di kernel selama 150 dtk setelah boot.
D=/cache/oneui_log; mkdir -p $D; O=$D/uji_lampu.txt
B=/sys/class/backlight/panel0-backlight
{
echo "== info $(date)"; ls -l /sys/class/backlight/ $B/
for f in max_brightness brightness actual_brightness brightness_clone bl_power; do echo "$f=$(cat $B/$f 2>/dev/null)"; done
echo "== proses yang membuka node backlight"
for p in /proc/[0-9]*; do ls -l $p/fd 2>/dev/null | grep -q backlight && echo "${p#/proc/} $(cat $p/cmdline | tr '\0' ' ')"; done
echo "== sampling (uptime brightness actual clone)"
} > $O 2>&1
S=$(cut -d' ' -f1 /proc/uptime); E=${S%.*}; E=$((E+150)); last=""
while :; do
  u=$(cut -d' ' -f1 /proc/uptime); [ ${u%.*} -ge $E ] && break
  v="$(cat $B/brightness) $(cat $B/actual_brightness 2>/dev/null) $(cat $B/brightness_clone 2>/dev/null)"
  [ "$v" != "$last" ] && echo "$u $v" >> $O && last="$v"
  sleep 0.01
done
echo "== selesai" >> $O; sync
