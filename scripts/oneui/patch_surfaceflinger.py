#!/usr/bin/env python3
# surfaceflinger G990BXXSLIZH2: perintah ekstensi QTI composer (0x800/0x801/0x803/0x804) dijadikan no-op.
# Composer HIDL 2.4 MIUI vayu menolak perintah itu -> "failed to parse command 0x8000000" -> frame gagal.
import struct,sys
d=bytearray(open(sys.argv[1],'rb').read())
P=[(0x334414,0xa9be7bfd,0x2a1f03e0),(0x334418,0xa9014ff4,0xd50323bf),(0x33441c,0x910003fd,0xd65f03c0),
   (0x334464,0xb40002e9,0x14000017),
   (0x33454c,0xa9bd7bfd,0x2a1f03e0),(0x334550,0xa90157f6,0xd50323bf),(0x334554,0xa9024ff4,0xd65f03c0),
   (0x3345b0,0xb4000348,0x17ffffc4)]
for a,old,new in P:  # vaddr == file offset di biner ini
    cur=struct.unpack('<I',d[a:a+4])[0]
    if cur!=old: sys.exit(f"surfaceflinger beda versi di {a:#x}: {cur:#x}")
    d[a:a+4]=struct.pack('<I',new)
open(sys.argv[2],'wb').write(d)
