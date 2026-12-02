#!/usr/bin/env python3
"""Buat potongan delta SecSettings.apk (rakit di HP dengan dd), tanda tangan APK asli dipertahankan.

Hasil APK baru =
  ORI[0:c4_hdr]            (dd dari APK asli di HP)
+ c4_entry.bin             (header lokal baru + classes4.dex baru; panjang beda kelipatan 4096)
+ ORI[c4_end:last_end]     (dd; geser kelipatan 4096 -> perataan .so tetap)
+ c5_entry.bin             (classes5.dex baru, stored, rata 4, + nol sampai rata 4096)
+ ORI[sig_start:cd_off]    (APK Signing Block asli, utuh)
+ cd_eocd.bin              (central directory + EOCD baru)

Pakai: build_secsettings_delta.py ORI.apk classes4_new.dex classes5.dex OUTDIR
"""
import hashlib, os, struct, sys, zlib

ori_p, c4_p, c5_p, out = sys.argv[1:5]
d = open(ori_p, 'rb').read()
new4 = open(c4_p, 'rb').read()
new5 = open(c5_p, 'rb').read()
os.makedirs(out, exist_ok=True)

e = d.rfind(b'PK\x05\x06')
(_, _, _, n_this, n_tot, cd_size, cd_off, cmt_len) = struct.unpack('<IHHHHIIH', d[e:e + 22])
assert n_this == n_tot
assert d[cd_off - 16:cd_off] == b'APK Sig Block 42'
blk = struct.unpack('<Q', d[cd_off - 24:cd_off - 16])[0]
sig_start = cd_off - blk - 8
assert struct.unpack('<Q', d[sig_start:sig_start + 8])[0] == blk

# central directory
recs = []
p = cd_off
for _ in range(n_tot):
    assert d[p:p + 4] == b'PK\x01\x02'
    f = list(struct.unpack('<IHHHHHHIIIHHHHHII', d[p:p + 46]))
    nl, xl, cl = f[10], f[11], f[12]
    name = d[p + 46:p + 46 + nl].decode()
    rec = {'f': f, 'name': name, 'nx': d[p + 46:p + 46 + nl + xl + cl]}
    recs.append(rec)
    p += 46 + nl + xl + cl
assert p == cd_off + cd_size

def local_end(rec):
    off = rec['f'][16]
    assert d[off:off + 4] == b'PK\x03\x04'
    lh = struct.unpack('<IHHHHHIIIHH', d[off:off + 30])
    nl, xl = lh[9], lh[10]
    data = off + 30 + nl + xl
    end = data + rec['f'][8]
    if lh[2] & 8:  # data descriptor
        end += 16 if d[end:end + 4] == b'PK\x07\x08' else 12
    return off, data, end, lh

c4 = next(r for r in recs if r['name'] == 'classes4.dex')
assert not any(r['name'] == 'classes5.dex' for r in recs)
c4_hdr, c4_data, c4_end, lh4 = local_end(c4)
assert c4['f'][4] == 0, 'classes4 harus stored'
# semua entri setelah classes4 dan sebelum sig_start
ends = sorted(local_end(r)[2] for r in recs)
last_end = ends[-1]
assert last_end <= sig_start and not d[last_end:sig_start].strip(b'\0'), 'celah sebelum sig block bukan nol'
assert sig_start % 4096 == 0

def mk_local(lh, name, data, extra_len, align):
    nb = name.encode()
    crc = zlib.crc32(data) & 0xffffffff
    assert extra_len >= 6
    extra = struct.pack('<HHH', 0xD935, extra_len - 4, align) + b'\0' * (extra_len - 6)
    hdr = struct.pack('<IHHHHHIIIHH', 0x04034b50, lh[1], lh[2] & ~8, 0, lh[4], lh[5],
                      crc, len(data), len(data), len(nb), len(extra))
    return hdr + nb + extra + data, crc

old_len = c4_end - c4_hdr
nb4 = b'classes4.dex'
base = 30 + len(nb4) + 6 + len(new4)            # panjang minimum entri baru
delta_min = base - old_len
pad = (-delta_min) % 4096                         # bikin selisih kelipatan 4096
ext4 = 6 + pad
# data harus rata 4
while (c4_hdr + 30 + len(nb4) + ext4) % 4:
    ext4 += 4096
c4_entry, crc4 = mk_local(lh4, 'classes4.dex', new4, ext4, 4)
delta = len(c4_entry) - old_len
assert delta % 4096 == 0, delta

# classes5 di ujung entri lokal
c5_off = last_end + delta
nb5 = b'classes5.dex'
ext5 = 6
while (c5_off + 30 + len(nb5) + ext5) % 4:
    ext5 += 1
c5_entry, crc5 = mk_local(lh4, 'classes5.dex', new5, ext5, 4)

gap = (-(c5_off + len(c5_entry))) % 4096
c5_entry += b'\0' * gap          # sig block tetap rata 4096
new_sig_start = c5_off + len(c5_entry)
new_cd_off = new_sig_start + (cd_off - sig_start)

cd = bytearray()
for r in recs:
    f = list(r['f'])
    if r['name'] == 'classes4.dex':
        f[7], f[8], f[9] = crc4, len(new4), len(new4)
    elif f[16] > c4_hdr:
        f[16] += delta
    cd += struct.pack('<IHHHHHHIIIHHHHHII', *f) + r['nx']
f5 = list(c4['f'])
f5[7], f5[8], f5[9] = crc5, len(new5), len(new5)
f5[10], f5[11], f5[12], f5[16] = len(nb5), 0, 0, c5_off
cd += struct.pack('<IHHHHHHIIIHHHHHII', *f5) + nb5
eocd = struct.pack('<IHHHHIIH', 0x06054b50, 0, 0, n_tot + 1, n_tot + 1, len(cd), new_cd_off, 0)
cd_eocd = bytes(cd) + eocd

new = d[:c4_hdr] + c4_entry + d[c4_end:last_end] + c5_entry + d[sig_start:cd_off] + cd_eocd
open(os.path.join(out, 'c4_entry.bin'), 'wb').write(c4_entry)
open(os.path.join(out, 'c5_entry.bin'), 'wb').write(c5_entry)
open(os.path.join(out, 'cd_eocd.bin'), 'wb').write(cd_eocd)
open(os.path.join(out, 'SecSettings_new.apk'), 'wb').write(new)
md5 = lambda b: hashlib.md5(b).hexdigest()
info = {
    'ORI_SIZE': len(d), 'ORI_MD5': md5(d), 'NEW_SIZE': len(new), 'NEW_MD5': md5(new),
    'C4_HDR': c4_hdr, 'C4_END': c4_end, 'LAST_END': last_end, 'SIG_START': sig_start, 'CD_OFF': cd_off,
}
with open(os.path.join(out, 'delta.env'), 'w') as fh:
    for k, v in info.items():
        fh.write(f'{k}={v}\n')
print(info, 'delta', delta)
