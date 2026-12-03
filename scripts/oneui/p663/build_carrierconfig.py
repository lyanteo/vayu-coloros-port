import struct, zlib, zipfile, sys
src, dst = sys.argv[1], sys.argv[2]
d = bytearray(open(src,'rb').read())
e = d.rfind(b'PK\x05\x06'); cd_size, cd_off = struct.unpack('<II', d[e+12:e+20]); n_ent = struct.unpack('<H', d[e+10:e+12])[0]
# signing block: [size u64][pairs][size u64]["APK Sig Block 42"] ending at cd_off
assert d[cd_off-16:cd_off] == b'APK Sig Block 42'
bsz = struct.unpack('<Q', d[cd_off-24:cd_off-16])[0]; sig_start = cd_off - (bsz + 8)
assert struct.unpack('<Q', d[sig_start:sig_start+8])[0] == bsz
body, sig, cd = d[:sig_start], d[sig_start:cd_off], d[cd_off:cd_off+cd_size]
VOLTE = ('    <boolean name="carrier_volte_available_bool" value="true"/>\n'
         '    <boolean name="editable_enhanced_4g_lte_bool" value="true"/>\n'
         '    <boolean name="hide_enhanced_4g_lte_bool" value="false"/>\n'
         '    <boolean name="carrier_vt_available_bool" value="true"/>\n')
WFC = '    <boolean name="carrier_wfc_ims_available_bool" value="true"/>\n'
targets = {'787_Telkomsel': VOLTE+WFC, '1537_Indosat': VOLTE, '789_Indosat-M3': VOLTE, '788_XLAXIS': VOLTE, '1978_Smartfren': VOLTE}
z = zipfile.ZipFile(src)
newent = {}
for k, add in targets.items():
    name = f'assets/carrier_config_carrierid_{k}.xml'
    x = z.read(name).decode()
    assert '</carrier_config>' in x and 'carrier_volte_available_bool' not in x
    x = x.replace('</carrier_config>', add + '</carrier_config>').encode()
    c = zlib.compressobj(9, zlib.DEFLATED, -15); comp = c.compress(x) + c.flush()
    crc = zlib.crc32(x) & 0xffffffff
    nb = name.encode()
    lh = struct.pack('<IHHHHHIIIHH', 0x04034b50, 20, 0x0800, 8, 0, 0x21, crc, len(comp), len(x), len(nb), 0) + nb + comp
    newent[nb] = (len(body), crc, len(comp), len(x)); body += lh
pad = (-len(body)) % 4096       # jaga signing block tetap rata 4096
if pad:
    # padding via entry dummy tidak perlu: isi nol di antara entri & signing block diizinkan? -> pakai extra field entri terakhir
    nb = list(newent)[-1]; off, crc, cs, us = newent[nb]
    # sisipkan padding di extra field local header entri terakhir
    hdr_len = 30 + len(nb)
    body[off+28:off+30] = struct.pack('<H', pad if pad >= 4 else pad + 4096)
    p = pad if pad >= 4 else pad + 4096
    body[off+hdr_len:off+hdr_len] = b'\0' * p
newcd = bytearray(); p = 0; cnt = 0
while p < len(cd):
    assert cd[p:p+4] == b'PK\x01\x02'
    fl, xl, cl = struct.unpack('<HHH', cd[p+28:p+34]); ent = bytearray(cd[p:p+46+fl+xl+cl]); nm = bytes(ent[46:46+fl])
    if nm in newent:
        off, crc, cs, us = newent[nm]
        ent[8:10] = struct.pack('<H', 0x0800); ent[10:12] = struct.pack('<H', 8); ent[16:28] = struct.pack('<III', crc, cs, us); ent[42:46] = struct.pack('<I', off)
    newcd += ent; p += 46+fl+xl+cl; cnt += 1
assert cnt == n_ent
new_cd_off = len(body) + len(sig)
eocd = bytearray(d[e:]); eocd[16:20] = struct.pack('<I', new_cd_off)
open(dst, 'wb').write(bytes(body) + bytes(sig) + bytes(newcd) + bytes(eocd))
print('sig_start', len(body), 'mod4096', len(body) % 4096)
