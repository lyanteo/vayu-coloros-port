#!/usr/bin/env python3
"""Buat blok CIL yang menandai SEMUA domain SELinux sebagai permissive.

Init Samsung (build user) mengabaikan androidboot.selinux=permissive dan memaksa Enforcing.
Dengan (typepermissive X) untuk setiap domain, mode tetap Enforcing tapi tidak ada yang diblokir.
Pakai: perm_all.py <sepolicy.bin> <keluaran.cil>
"""
import sys
import setools

pol = setools.SELinuxPolicy(sys.argv[1])
dom = sorted(
    str(t) for t in pol.types()
    if not t.ispermissive and any(str(a) == "domain" for a in t.attributes())
)
sudah = sum(1 for t in pol.types() if t.ispermissive)
with open(sys.argv[2], "w") as f:
    f.write("; VAYU-PERMISSIVE-ALL BEGIN (patch 4 port One UI vayu)\n")
    for d in dom:
        f.write(f"(typepermissive {d})\n")
    f.write("; VAYU-PERMISSIVE-ALL END\n")
print(f"domain dibuat permissive: {len(dom)} (sudah permissive sebelumnya: {sudah})")
if not dom:
    sys.exit("tidak ada domain ditemukan - policy aneh")
