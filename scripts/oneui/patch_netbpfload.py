#!/usr/bin/env python3
# Tambal netbpfload Tethering 370549420 (One UI 8 G990BXXSLIZH2) untuk kernel 4.19 vayu:
#  - versi kernel dipaku 4.19.404 (abaikan uname palsu 5.15 kernel E404) -> program BPF varian 4.19
#  - lewati "Android 25Q2 requires kernel 5.4." dan cek device file .o
#  - api loader dipaku 35 (varian program Android 15 + kernel 4.19)
# Offset khusus build ini; dicek terhadap instruksi asli sebelum ditulis.
import struct,sys
src,dst=sys.argv[1],sys.argv[2]
d=bytearray(open(src,'rb').read())
P=[(0x98b8,0x54002141,0xd503201f),(0x11e98,0x71338e7f,0x5281b593),(0x1104c,0xb940f744,0x5281c204),(0xf4c0,0xb940f788,0x5281c208),(0x11ea0,0x1a9fd7e9,0x52800029),(0xa4d0,0x54000168,0x1400000b),(0x11a70,0x2b090108,0x52803288),(0x11a74,0x54002862,0x72a08268)]
for a,old,new in P:
    cur=struct.unpack('<I',d[a:a+4])[0]
    if cur!=old: sys.exit(f"netbpfload beda versi di {a:#x}: {cur:#x}")
    d[a:a+4]=struct.pack('<I',new)
open(dst,'wb').write(d)
