# Ganti/tambah entri di APK tanpa menyentuh entri lain; signing block dipertahankan (rata 4096). Pakai: src dst name=file ...
import struct, zlib, sys
src, dst = sys.argv[1], sys.argv[2]
repl = {a.split('=',1)[0].encode(): open(a.split('=',1)[1],'rb').read() for a in sys.argv[3:]}
d = bytearray(open(src,'rb').read())
e = d.rfind(b'PK\x05\x06'); cd_size, cd_off = struct.unpack('<II', d[e+12:e+20]); n_ent = struct.unpack('<H', d[e+10:e+12])[0]
assert d[cd_off-16:cd_off] == b'APK Sig Block 42'
bsz = struct.unpack('<Q', d[cd_off-24:cd_off-16])[0]; sig_start = cd_off - (bsz + 8)
body, sig, cd = d[:sig_start], d[sig_start:cd_off], d[cd_off:cd_off+cd_size]
newent = {}
for nb, data in repl.items():
    c = zlib.compressobj(9, zlib.DEFLATED, -15); comp = c.compress(data) + c.flush()
    crc = zlib.crc32(data) & 0xffffffff
    lh = struct.pack('<IHHHHHIIIHH', 0x04034b50, 20, 0x0800, 8, 0, 0x21, crc, len(comp), len(data), len(nb), 0) + nb + comp
    newent[nb] = [len(body), crc, len(comp), len(data)]; body += lh
pad = (-len(body)) % 4096
if pad:
    if pad < 4: pad += 4096
    nb = list(newent)[-1]; off = newent[nb][0]; hl = 30 + len(nb)
    body[off+28:off+30] = struct.pack('<H', pad); body[off+hl:off+hl] = b'\0' * pad
newcd = bytearray(); p = 0; cnt = 0; seen = set()
while p < len(cd):
    fl, xl, cl = struct.unpack('<HHH', cd[p+28:p+34]); ent = bytearray(cd[p:p+46+fl+xl+cl]); nm = bytes(ent[46:46+fl])
    if nm in newent:
        off, crc, cs, us = newent[nm]; seen.add(nm)
        ent[8:10] = struct.pack('<H', 0x0800); ent[10:12] = struct.pack('<H', 8); ent[16:28] = struct.pack('<III', crc, cs, us); ent[42:46] = struct.pack('<I', off)
    newcd += ent; p += 46+fl+xl+cl; cnt += 1
assert cnt == n_ent, cnt
for nm in newent:
    if nm in seen: continue
    off, crc, cs, us = newent[nm]
    newcd += struct.pack('<IHHHHHHIIIHHHHHII', 0x02014b50, 20, 20, 0x0800, 8, 0, 0x21, crc, cs, us, len(nm), 0, 0, 0, 0, 0, off) + nm
    cnt += 1
eocd = bytearray(d[e:]); eocd[16:20] = struct.pack('<I', len(body) + len(sig))
eocd[8:10] = struct.pack('<H', cnt); eocd[10:12] = struct.pack('<H', cnt); eocd[12:16] = struct.pack('<I', len(newcd))
open(dst, 'wb').write(bytes(body) + bytes(sig) + bytes(newcd) + bytes(eocd))
print('ok', len(body) % 4096)
