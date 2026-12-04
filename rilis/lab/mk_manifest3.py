#!/usr/bin/env python3
"""Tambah komponen vayu (activity, service, receiver + intent-filter) ke manifest biner SecSettings."""
import struct, sys, os
sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', 'about'))
from axml import AX
src, dst = sys.argv[1], sys.argv[2]
a = AX(open(src, 'rb').read()); S = a.strings
def el(n): return S[struct.unpack_from('<I', n[1], 20)[0]]
def names(n): return [S[x[1]] for x in a.attrs(n)]
def end_of(tag): return next(n for n in a.nodes if n[0] == 0x103 and el(n) == tag)
def start_with(tag, need):
    for n in a.nodes:
        if n[0] == 0x102 and el(n) == tag and set(need) <= set(names(n)): return n
    raise SystemExit('template %s %s tidak ada' % (tag, need))
def raw(s):
    if s in S: return S.index(s)
    S.append(s); return len(S) - 1
def make(tag, vals):
    t = start_with(tag, list(vals)); n = [0x102, bytearray(t[1])]; al = []
    for x in a.attrs(t):
        k = S[x[1]]
        if k not in vals: continue
        v = vals[k]
        if isinstance(v, bool): x[2] = 0xffffffff; x[5] = 0x12; x[6] = 0xffffffff if v else 0
        else: i = raw(v); x[2] = i; x[5] = 3; x[6] = i
        al.append(x)
    a.set_attrs(n, al); return n
def endn(tag): return [0x103, bytearray(end_of(tag)[1])]
# intent-filter tanpa atribut
def ifstart():
    t = start_with('intent-filter', []); n = [0x102, bytearray(t[1])]; a.set_attrs(n, []); return n
for nm in ['com.vayu.about.BannerEditor', 'com.vayu.lab.LabActivity', 'com.vayu.island.IslandService']:
    assert nm not in S, 'sudah ada ' + nm
new = []
new += [make('activity', {'name': 'com.vayu.about.BannerEditor', 'exported': False}), endn('activity')]
new += [make('activity', {'name': 'com.vayu.lab.LabActivity', 'exported': False}), endn('activity')]
new += [make('service', {'name': 'com.vayu.island.IslandService', 'exported': False, 'process': ':island'}), endn('service')]
new += [make('service', {'name': 'com.vayu.island.IslandNotif', 'exported': True, 'permission': 'android.permission.BIND_NOTIFICATION_LISTENER_SERVICE', 'process': ':island'}),
        ifstart(), make('action', {'name': 'android.service.notification.NotificationListenerService'}), endn('action'), endn('intent-filter'), endn('service')]
new += [make('receiver', {'name': 'com.vayu.island.IslandBoot', 'exported': True, 'process': ':island'}),
        ifstart(), make('action', {'name': 'android.intent.action.BOOT_COMPLETED'}), endn('action'), endn('intent-filter'), endn('receiver')]
app_end = [i for i, n in enumerate(a.nodes) if n[0] == 0x103 and el(n) == 'application'][0]
a.nodes[app_end:app_end] = new
open(dst, 'wb').write(a.build()); print('manifest3 ok', len(S))
