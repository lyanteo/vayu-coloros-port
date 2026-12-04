#!/usr/bin/env python3
"""Tambah <activity android:name="com.vayu.about.BannerEditor" android:exported="false"/> ke manifest biner SecSettings."""
import struct, sys, os
sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', 'about'))
from axml import AX
src, dst = sys.argv[1], sys.argv[2]
a = AX(open(src, 'rb').read())
NAMES = sys.argv[3:]
assert not any(n in a.strings for n in NAMES), 'sudah ada'
def elname(n): return a.strings[struct.unpack_from('<I', n[1], 20)[0]]
st = [n for n in a.nodes if n[0] == 0x102 and elname(n) == 'activity']
en = [n for n in a.nodes if n[0] == 0x103 and elname(n) == 'activity']
# contoh activity yang punya name+exported
tmpl = None
for n in st:
    names = [a.strings[x[1]] for x in a.attrs(n)]
    if 'name' in names and 'exported' in names:
        tmpl = n; break
assert tmpl is not None
new = []
for NAME in NAMES:
    a.strings.append(NAME); si = len(a.strings) - 1
    st_ = [0x102, bytearray(tmpl[1])]; al = []
    for x in a.attrs(tmpl):
        nm_ = a.strings[x[1]]
        if nm_ == 'name': x[2] = si; x[5] = 3; x[6] = si; al.append(x)
        elif nm_ == 'exported': x[2] = 0xffffffff; x[5] = 0x12; x[6] = 0; al.append(x)
    a.set_attrs(st_, al)
    new += [st_, [0x103, bytearray(en[0][1])]]
app_end = [i for i, n in enumerate(a.nodes) if n[0] == 0x103 and elname(n) == 'application'][0]
a.nodes[app_end:app_end] = new
open(dst, 'wb').write(a.build())
print('manifest ok', len(a.strings))
