#!/usr/bin/env python3
"""Buat 'ekor' jar baru: jar_baru = jar_lama[:NCUT] + ekor.  NCUT = offset central directory lama.
Entri lama tidak disentuh; entri pengganti/tambahan ditulis setelah NCUT (stored, rata 4 byte), lalu CD baru + EOCD.
Pakai: jartail.py <sumber_cd> <keluar_ekor> name=file ...   (sumber_cd: jar utuh ATAU potongan ekor jar yang memuat CD+EOCD)
Cetak: NCUT dan md5 ekor."""
import struct, sys, zlib, hashlib
src, out = sys.argv[1], sys.argv[2]
rep = [(a.split('=', 1)[0].encode(), open(a.split('=', 1)[1], 'rb').read()) for a in sys.argv[3:]]
t = open(src, 'rb').read()
e = t.rfind(b'PK\x05\x06'); n, cs, co = struct.unpack('<HII', t[e + 10:e + 20])
cd = t[e - cs:e]
assert cd[:4] == b'PK\x01\x02'
NCUT = co
body = bytearray(); newent = {}
for nm, data in rep:
    crc = zlib.crc32(data) & 0xffffffff
    off = NCUT + len(body)
    pad = (-(off + 30 + len(nm))) % 4
    lh = struct.pack('<IHHHHHIIIHH', 0x04034b50, 10, 0, 0, 0, 0x21, crc, len(data), len(data), len(nm), pad) + nm + b'\0' * pad
    body += lh + data; newent[nm] = (off, crc, len(data))
newcd = bytearray(); p = 0; cnt = 0; seen = set()
while p < len(cd):
    fl, xl, cl = struct.unpack('<HHH', cd[p + 28:p + 34]); ent = bytearray(cd[p:p + 46 + fl + xl + cl]); nm = bytes(ent[46:46 + fl])
    if nm in newent:
        off, crc, sz = newent[nm]; seen.add(nm)
        ent[8:10] = b'\0\0'; ent[10:12] = b'\0\0'; ent[16:28] = struct.pack('<III', crc, sz, sz); ent[42:46] = struct.pack('<I', off)
    newcd += ent; p += 46 + fl + xl + cl; cnt += 1
assert cnt == n
for nm, (off, crc, sz) in newent.items():
    if nm in seen: continue
    newcd += struct.pack('<IHHHHHHIIIHHHHHII', 0x02014b50, 10, 10, 0, 0, 0, 0x21, crc, sz, sz, len(nm), 0, 0, 0, 0, 0, off) + nm
    cnt += 1
eocd = struct.pack('<IHHHHIIH', 0x06054b50, 0, 0, cnt, cnt, len(newcd), NCUT + len(body), 0)
tail = bytes(body) + bytes(newcd) + eocd
open(out, 'wb').write(tail)
print(NCUT, hashlib.md5(tail).hexdigest(), len(tail))
