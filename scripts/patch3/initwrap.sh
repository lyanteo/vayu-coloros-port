#!/vayu/busybox sh
# Pencatat log PRA-INIT (patch 3 port One UI vayu).
# Jalan sebagai /init, merekam log kernel (termasuk pesan init tahap pertama) ke blok
# partisi cache mulai offset 32 MiB tiap 0,5 detik selama ~3 menit, lalu menjalankan init asli.
B=/vayu/busybox
$B mkdir -p /vt
$B mount -t tmpfs -o size=16m tmpfs /vt
$B cp $B /vt/bb
BB=/vt/bb
$BB mkdir -p /vt/proc /vt/sys /vt/dev
$BB mount -t proc proc /vt/proc
$BB mount -t sysfs sysfs /vt/sys
$BB mount -t devtmpfs devtmpfs /vt/dev
D=""
for u in /vt/sys/class/block/*/uevent; do
  if $BB grep -q '^PARTNAME=cache$' "$u"; then D=/vt/dev/$($BB sed -n 's/^DEVNAME=//p' "$u"); break; fi
done
if [ -n "$D" ] && [ -b "$D" ]; then
  (
    exec 3<>"$D"
    i=0
    while [ $i -lt 360 ]; do
      {
        echo "=== VAYU-RAWLOG uptime=$($BB cat /vt/proc/uptime) putaran=$i tahap=PRA-INIT(patch3) ==="
        $BB dmesg
        echo "=== VAYU-RAWLOG-END ==="
      } > /vt/raw.txt 2>&1
      $BB dd if=/vt/raw.txt of=/vt/proc/self/fd/3 bs=1048576 seek=32 conv=notrunc 2>/dev/null
      $BB sync
      $BB usleep 500000
      i=$((i+1))
    done
  ) </dev/null >/dev/null 2>&1 &
fi
exec /init.real "$@"
