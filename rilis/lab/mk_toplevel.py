#!/usr/bin/env python3
"""sec_top_level_settings.xml: tambah 'vayu Lab' tepat di bawah kartu Samsung account."""
import struct, sys, os
sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', 'about'))
from axml import AX
src, dst = sys.argv[1], sys.argv[2]
a = AX(open(src, 'rb').read())
S = a.strings
def nm(n): return S[struct.unpack_from('<I', n[1], 20)[0]]
def attrmap(n): return {S[x[1]]: x for x in a.attrs(n)}
def keyof(n):
    m = attrmap(n); k = m.get('key'); return S[k[2]] if k and k[2] != 0xffffffff else None
def addstr(s):
    if s in S: return S.index(s)
    S.append(s); return len(S) - 1
assert 'top_level_vayu_lab' not in S, 'sudah ada'
idx = {keyof(n): i for i, n in enumerate(a.nodes) if n[0] == 0x102}
acc = idx['top_level_samsung_account']
# akhir elemen Samsung account
depth = 0; end = None
for i in range(acc, len(a.nodes)):
    t = a.nodes[i][0]
    if t == 0x102: depth += 1
    elif t == 0x103:
        depth -= 1
        if depth == 0: end = i; break
intent_st = next(n for n in a.nodes[acc + 1:end] if n[0] == 0x102 and nm(n) == 'intent')
intent_en = next(n for n in a.nodes[acc + 1:end] if n[0] == 0x103 and nm(n) == 'intent')
tmpl = a.nodes[idx['top_level_connections']]
tmpl_en = next(n for n in a.nodes[idx['top_level_connections'] + 1:] if n[0] == 0x103)
inset_key = None
for i, n in enumerate(a.nodes):
    if n[0] == 0x102 and nm(n).endswith('SecInsetCategoryPreference') and keyof(n) is None:
        inset = n; inset_en = a.nodes[i + 1]; break
icon_src = attrmap(a.nodes[idx.get('top_level_advanced_features', idx['top_level_connections'])]).get('icon')
def raw(x, s):
    i = addstr(s); x[2] = i; x[5] = 3; x[6] = i; return x
# preferensi
st = [0x102, bytearray(tmpl[1])]; al = []
for x in a.attrs(tmpl):
    n_ = S[x[1]]
    if n_ == 'icon':
        if icon_src: x = list(icon_src)
        al.append(x)
    elif n_ == 'title': al.append(raw(x, 'vayu Lab'))
    elif n_ == 'key': al.append(raw(x, 'top_level_vayu_lab'))
    elif n_ == 'summary': al.append(raw(x, 'Spoof aplikasi • Downgrade • Mod ROM'))
    elif n_ == 'order': x[2] = 0xffffffff; x[5] = 0x10; x[6] = (-790000) & 0xffffffff; al.append(x)
a.set_attrs(st, al)
# intent
ist = [0x102, bytearray(intent_st[1])]; il = []
for x in a.attrs(intent_st):
    n_ = S[x[1]]
    if n_ == 'targetPackage': il.append(raw(x, 'com.android.settings'))
    elif n_ == 'targetClass': il.append(raw(x, 'com.vayu.lab.LabActivity'))
a.set_attrs(ist, il)
# kategori pemisah (inset) di atasnya
cst = [0x102, bytearray(inset[1])]; cl = []
for x in a.attrs(inset):
    if S[x[1]] == 'order': x[2] = 0xffffffff; x[5] = 0x10; x[6] = (-795000) & 0xffffffff
    cl.append(x)
a.set_attrs(cst, cl)
new = [cst, [0x103, bytearray(inset_en[1])], st, ist, [0x103, bytearray(intent_en[1])], [0x103, bytearray(tmpl_en[1])]]
a.nodes[end + 1:end + 1] = new
open(dst, 'wb').write(a.build()); print('toplevel ok')
