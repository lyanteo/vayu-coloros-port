#!/usr/bin/env python3
# Tambal libnetd_updatable.so Tethering 370549420: versi kernel 4.19.404, lewati "25Q2+ butuh kernel 5.4".
import struct,sys
d=bytearray(open(sys.argv[1],'rb').read())
P=[(0x8218,0x53103d08,0x52803288),(0x821c,0x0b096108,0x72a08268),(0x822c,0x0b090108,0xd503201f),
   (0x8810,0x53103d08,0x52803288),(0x8814,0x0b096108,0x72a08268),(0x881c,0x0b090108,0xd503201f),
   (0x92f4,0x54001ce8,0x140000e7)]
for a,old,new in P:
    cur=struct.unpack('<I',d[a:a+4])[0]
    if cur!=old: sys.exit(f"libnetd_updatable beda versi di {a:#x}: {cur:#x}")
    d[a:a+4]=struct.pack('<I',new)
open(sys.argv[2],'wb').write(d)
