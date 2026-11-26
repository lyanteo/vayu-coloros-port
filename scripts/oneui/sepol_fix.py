#!/usr/bin/env python3
"""Bersihkan file mapping SELinux system_ext/product One UI dari rujukan ke tipe/atribut
yang hanya ada di vendor Samsung (tidak dideklarasikan oleh system One UI + vendor MIUI).

  sepol_fix.py prefilter <mapping.cil>... -- <semua .cil lain>
      buang statement expandtypeattribute/typeattributeset yang menyebut nama tak dikenal
  sepol_fix.py dropline <file> <nomor_baris>
      komentari satu statement (dipakai berulang saat secilc masih gagal)
Hanya dipakai untuk mapping system_ext/product, TIDAK pernah plat_sepolicy.cil.
"""
import re
import sys

DECL = re.compile(r"\((?:type|typeattribute|attribute|typealias)\s+([^\s()]+)\s*\)")
TOK = re.compile(r"[A-Za-z0-9_.\-]+")
KEYWORDS = {"expandtypeattribute", "typeattributeset", "true", "false", "and", "or", "not", "all", "xor"}


def declared(files):
    names = set()
    for f in files:
        try:
            for m in DECL.finditer(open(f, encoding="utf-8", errors="replace").read()):
                names.add(m.group(1))
        except FileNotFoundError:
            pass
    return names


def prefilter(maps, others):
    known = declared(maps + others)
    for f in maps:
        lines = open(f, encoding="utf-8", errors="replace").read().splitlines()
        out, dropped = [], 0
        for ln in lines:
            s = ln.strip()
            if s.startswith("(expandtypeattribute") or s.startswith("(typeattributeset"):
                names = [t for t in TOK.findall(s) if t not in KEYWORDS]
                complex_ = any(k in s for k in ("(and", "(or", "(not", "(xor", "(all"))
                if s.startswith("(typeattributeset") and not complex_:
                    # nama atribut harus dikenal; anggota yang tak dikenal dibuang dari daftar
                    attr, members = names[0], names[1:]
                    if attr not in known:
                        out.append(";vayu-drop " + ln); dropped += 1; continue
                    bad = [m for m in members if m not in known]
                    if bad:
                        keep = [m for m in members if m in known]
                        if not keep:
                            out.append(";vayu-drop " + ln); dropped += 1; continue
                        out.append(f"(typeattributeset {attr} ({' '.join(keep)}))"); dropped += 1; continue
                elif any(n not in known for n in names):
                    out.append(";vayu-drop " + ln); dropped += 1; continue
            out.append(ln)
        if dropped:
            with open(f, "w", encoding="utf-8") as fh:   # inode sama -> label SELinux tetap
                fh.write("\n".join(out) + "\n")
        print(f"{f}: {dropped} statement dibuang/diringkas")


def dropline(f, n):
    n = int(n)
    lines = open(f, encoding="utf-8", errors="replace").read().splitlines()
    print(f"komentari {f}:{n}: {lines[n-1][:160]}")
    lines[n - 1] = ";vayu-drop " + lines[n - 1]
    with open(f, "w", encoding="utf-8") as fh:
        fh.write("\n".join(lines) + "\n")


if __name__ == "__main__":
    if sys.argv[1] == "prefilter":
        i = sys.argv.index("--")
        prefilter(sys.argv[2:i], sys.argv[i + 1:])
    elif sys.argv[1] == "dropline":
        dropline(sys.argv[2], sys.argv[3])
