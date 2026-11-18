#!/usr/bin/env python3
"""Alat bantu perakitan port vayu.

  tools.py fstab <file>                    tambahkan baris erofs sebelum baris ext4 (system/system_ext/product)
  tools.py merge-manifest <dst.xml> <src.xml>   gabungkan <hal> dari src ke dst (yang belum ada)
  tools.py merge-prop <dst.prop> <src.prop>     ambil prop ro.oplus.* / persist.* dari src ke dst
  tools.py check <vendor_dir> <odm_dir> [system_lib_list]   laporan cek (markdown ke stdout)
"""
import os
import re
import subprocess
import sys
import xml.etree.ElementTree as ET

EROFS_MNT = {"/system", "/system_ext", "/product"}


def fstab(path):
    lines = open(path, encoding="utf-8", errors="replace").read().splitlines()
    have_erofs = set()
    for ln in lines:
        f = ln.split()
        if len(f) >= 3 and not ln.lstrip().startswith("#") and f[2] == "erofs":
            have_erofs.add(f[1])
    out, added = [], []
    for ln in lines:
        f = ln.split()
        if (len(f) >= 5 and not ln.lstrip().startswith("#") and f[2] == "ext4"
                and f[1] in EROFS_MNT and f[1] not in have_erofs):
            out.append(f"{f[0]} {f[1]} erofs ro {' '.join(f[4:])}")
            added.append(f[1])
            have_erofs.add(f[1])
        out.append(ln)
    if added:
        with open(path, "w", encoding="utf-8") as fh:  # tulis ke inode yang sama -> label SELinux tetap
            fh.write("\n".join(out) + "\n")
    print(f"{path}: erofs ditambahkan untuk {added or 'tidak ada'}")


def _hal_key(h):
    name = (h.findtext("name") or "").strip()
    fq = [x.text.strip() for x in h.findall("fqname") if x.text]
    inst = []
    for itf in h.findall("interface"):
        inst += [f"{itf.findtext('name')}/{i.text}" for i in itf.findall("instance") if i.text]
    return (h.get("format", "hidl"), name, tuple(sorted(fq + inst)))


def merge_manifest(dst, src):
    dt, st = ET.parse(dst), ET.parse(src)
    have = {_hal_key(h) for h in dt.getroot().findall("hal")}
    n = 0
    for h in st.getroot().findall("hal"):
        if _hal_key(h) not in have:
            dt.getroot().append(h)
            n += 1
    dt.write(dst + ".tmp", encoding="utf-8", xml_declaration=False)
    with open(dst + ".tmp", encoding="utf-8") as a, open(dst, "w", encoding="utf-8") as b:
        b.write(a.read())
    os.remove(dst + ".tmp")
    print(f"{dst}: {n} HAL ditambahkan dari {src}")


SKIP_PROP = re.compile(r"^ro\.(product\.|build\.|odm\.build|.*fingerprint|.*device|.*model|.*brand)")


def merge_prop(dst, src):
    have = {}
    for ln in open(dst, encoding="utf-8", errors="replace"):
        if "=" in ln and not ln.startswith("#"):
            have[ln.split("=", 1)[0].strip()] = 1
    add = []
    for ln in open(src, encoding="utf-8", errors="replace"):
        ln = ln.rstrip("\n")
        if "=" not in ln or ln.startswith("#"):
            continue
        k = ln.split("=", 1)[0].strip()
        if k in have or SKIP_PROP.match(k):
            continue
        add.append(ln)
    with open(dst, "a", encoding="utf-8") as fh:
        fh.write("\n# --- dari odm ColorOS (port sweet) ---\n" + "\n".join(add) + "\n")
    print(f"{dst}: {len(add)} prop ditambahkan")


def _manifests(root):
    res = []
    for d in ("etc/vintf",):
        base = os.path.join(root, d)
        if not os.path.isdir(base):
            continue
        for dp, _, fs in os.walk(base):
            res += [os.path.join(dp, f) for f in fs if f.endswith(".xml") and "manifest" in os.path.join(dp, f)]
    return res


def _hals(root):
    out = {}
    for m in _manifests(root):
        try:
            for h in ET.parse(m).getroot().findall("hal"):
                k = _hal_key(h)
                if k[1]:
                    out.setdefault((k[0], k[1]), []).append(os.path.relpath(m, root))
        except ET.ParseError as e:
            print(f"- XML rusak: {m}: {e}")
    return out


def _elf_needed(path):
    try:
        r = subprocess.run(["readelf", "-d", path], capture_output=True, text=True, timeout=20)
    except Exception:
        return []
    return re.findall(r"\(NEEDED\).*\[(.+?)\]", r.stdout)


def check(vendor, odm, syslist=None):
    print("## Cek otomatis\n")
    vh, oh = _hals(vendor), _hals(odm)
    dup = sorted(set(vh) & set(oh))
    print(f"### HAL dideklarasikan ganda di vendor & odm: {len(dup)}")
    for k in dup:
        print(f"- `{k[1]}` ({k[0]}) vendor:{vh[k]} odm:{oh[k]}")
    print("\n### HAL OPLUS di odm")
    for k in sorted(oh):
        if "oplus" in k[1] or "dolby" in k[1]:
            print(f"- `{k[1]}` ({k[0]})")

    have = set()
    for root in (vendor, odm):
        for sub in ("lib", "lib64"):
            for dp, _, fs in os.walk(os.path.join(root, sub)):
                have.update(fs)
    if syslist and os.path.exists(syslist):
        have.update(x.strip() for x in open(syslist))
    print("\n### Library yang dibutuhkan binary odm tapi tidak ditemukan")
    miss = {}
    for sub in ("bin", "bin/hw", "lib64", "lib64/hw"):
        d = os.path.join(odm, sub)
        if not os.path.isdir(d):
            continue
        for f in os.listdir(d):
            p = os.path.join(d, f)
            if os.path.isfile(p) and not os.path.islink(p):
                for lib in _elf_needed(p):
                    if lib not in have:
                        miss.setdefault(lib, []).append(f"{sub}/{f}")
    if not miss:
        print("- tidak ada (atau daftar library system tidak tersedia)")
    for lib, users in sorted(miss.items()):
        print(f"- `{lib}` ← {', '.join(users[:5])}{' …' if len(users) > 5 else ''}")

    print("\n### Sisa prop 'sweet' di vendor/odm")
    for root in (vendor, odm):
        for dp, _, fs in os.walk(os.path.join(root, "etc")):
            for f in fs:
                if f.endswith(".prop"):
                    p = os.path.join(dp, f)
                    for ln in open(p, encoding="utf-8", errors="replace"):
                        if "sweet" in ln and not ln.startswith("#"):
                            print(f"- {os.path.relpath(p, root)}: `{ln.strip()}`")
        bp = os.path.join(root, "build.prop")
        if os.path.exists(bp):
            for ln in open(bp, encoding="utf-8", errors="replace"):
                if "sweet" in ln and not ln.startswith("#"):
                    print(f"- build.prop: `{ln.strip()}`")


if __name__ == "__main__":
    cmd, args = sys.argv[1], sys.argv[2:]
    {"fstab": fstab, "merge-manifest": merge_manifest, "merge-prop": merge_prop, "check": check}[cmd](*args)
