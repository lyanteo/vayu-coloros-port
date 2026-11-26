#!/usr/bin/env python3
"""Pindai kecocokan system One UI vs vendor/odm MIUI (laporan markdown ke stdout).

  compat_scan.py <system_root> <product_root> <vendor_root> <odm_root> <workdir>

1. VINTF: HAL di manifest vendor/odm vs compatibility matrix framework (level vendor)
2. Rujukan vendor.samsung.hardware.* di system (jar/so/rc/xml) dan apakah ada di vendor
3. Servis init system: binary ada?
4. Library: NEEDED tiap ELF vendor/odm terpenuhi oleh vendor/odm + VNDK v30 + system?
"""
import os
import re
import subprocess
import sys
import zipfile
import xml.etree.ElementTree as ET
from collections import defaultdict

SYS, PROD, VEN, ODM, WORK = sys.argv[1:6]


def walk(root):
    for d, _, fs in os.walk(root):
        for f in fs:
            yield os.path.join(d, f)


def is_elf(p):
    try:
        with open(p, "rb") as fh:
            return fh.read(4) == b"\x7fELF"
    except OSError:
        return False


# ---------------- 1. VINTF ----------------
def manifest_hals(roots):
    hals = {}
    for r in roots:
        for f in walk(os.path.join(r, "etc/vintf")):
            if not f.endswith(".xml") or "compatibility_matrix" in f:
                continue
            try:
                t = ET.parse(f).getroot()
            except ET.ParseError:
                continue
            if t.tag != "manifest":
                continue
            for h in t.findall("hal"):
                n = (h.findtext("name") or "").strip()
                if n:
                    hals.setdefault(n, set()).add(os.path.relpath(f, r))
    return hals


def target_level(roots):
    for r in roots:
        f = os.path.join(r, "etc/vintf/manifest.xml")
        if os.path.isfile(f):
            m = re.search(r'target-level="(\d+)"', open(f, errors="replace").read())
            if m:
                return m.group(1)
    return None


def matrix_hals(level):
    out = {}
    for f in walk(os.path.join(SYS, "etc/vintf")):
        if "compatibility_matrix" not in f:
            continue
        try:
            t = ET.parse(f).getroot()
        except ET.ParseError:
            continue
        lv = t.get("level")
        if level and lv and lv != level:
            continue
        for h in t.findall("hal"):
            n = (h.findtext("name") or "").strip()
            if n:
                out[n] = h.get("optional", "true") == "true" or out.get(n, False)
    return out


print("## Pemindaian kecocokan system One UI ↔ vendor MIUI\n")
lvl = target_level([VEN, ODM])
vh = manifest_hals([VEN, ODM])
mh = matrix_hals(lvl)
print(f"### 1. VINTF (target-level vendor = {lvl})")
print(f"- HAL di manifest vendor/odm: {len(vh)}; HAL di matrix framework level {lvl}: {len(mh)}")
not_in_matrix = sorted(n for n in vh if n not in mh)
required_missing = sorted(n for n, opt in mh.items() if not opt and n not in vh)
print(f"- HAL vendor yang tidak ada di matrix framework One UI ({len(not_in_matrix)}). HAL khusus vendor (vendor.xiaomi.*, vendor.qti.*) wajar di sini; yang perlu dilihat android.hardware.* :")
print("```"); print("\n".join(not_in_matrix[:80]) or "(tidak ada)"); print("```")
print(f"- HAL WAJIB (optional=false) di matrix yang tidak ada di vendor ({len(required_missing)}):")
print("```"); print("\n".join(required_missing) or "(tidak ada)"); print("```")

# ---------------- 2. HAL Samsung ----------------
pat = re.compile(rb"vendor\.samsung\.hardware\.[A-Za-z0-9_.]+(?:@[0-9.]+)?(?:::I[A-Za-z0-9_]+)?")
refs = defaultdict(set)
for root in (SYS, PROD):
    for f in walk(root):
        if os.path.islink(f):
            continue
        low = f.lower()
        try:
            if low.endswith((".jar", ".apk")):
                with zipfile.ZipFile(f) as z:
                    for n in z.namelist():
                        if n.endswith(".dex"):
                            for m in set(pat.findall(z.read(n))):
                                refs[m.decode()].add(os.path.relpath(f, root))
            elif low.endswith((".so", ".rc", ".xml")) or "/bin/" in f:
                if os.path.getsize(f) > 64 * 1024 * 1024:
                    continue
                data = open(f, "rb").read()
                for m in set(pat.findall(data)):
                    refs[m.decode()].add(os.path.relpath(f, root))
        except (zipfile.BadZipFile, OSError, KeyError):
            continue
base = defaultdict(set)
for k, v in refs.items():
    base[k.split("@")[0].split("::")[0].rstrip(".")] |= v
vendor_has = {n for n in vh if n.startswith("vendor.samsung")}
print(f"\n### 2. Rujukan HAL Samsung di system One UI ({len(base)} paket)")
print("Kolom: paket HAL | ada di vendor? | dipakai oleh (maks 4)")
print("```")
for k in sorted(base):
    users = sorted(base[k])
    print(f"{k} | {'ADA' if k in vendor_has else 'tidak'} | {', '.join(users[:4])}{' …' if len(users) > 4 else ''}")
print("```")

# ---------------- 3. Servis init system ----------------
svc_re = re.compile(r"^\s*service\s+(\S+)\s+(\S+)", re.M)
bad = []
total = 0
for f in walk(os.path.join(SYS, "etc/init")):
    if not f.endswith(".rc"):
        continue
    for name, path in svc_re.findall(open(f, errors="replace").read()):
        total += 1
        if path.startswith("/system/"):
            p = os.path.join(SYS, path[len("/system/"):])
        elif path.startswith("/vendor/"):
            p = os.path.join(VEN, path[len("/vendor/"):])
        elif path.startswith("/odm/"):
            p = os.path.join(ODM, path[len("/odm/"):])
        elif path.startswith("/product/"):
            p = os.path.join(PROD, path[len("/product/"):])
        elif path.startswith("/apex/"):
            continue
        else:
            p = None
        if p and not os.path.exists(p) and not os.path.islink(p):
            bad.append(f"{name}: {path}  ({os.path.basename(f)})")
print(f"\n### 3. Servis init system: {total} servis, binary hilang: {len(bad)}")
print("```"); print("\n".join(bad[:80]) or "(semua ada)"); print("```")

# ---------------- 4. Library vendor/odm ----------------
def soname_set(root):
    s = set()
    for f in walk(root):
        if f.endswith(".so"):
            s.add(os.path.basename(f))
    return s


vndk = set()
apex = None
for c in ("apex/com.android.vndk.v30.apex", "system_ext/apex/com.android.vndk.v30.apex"):
    if os.path.isfile(os.path.join(SYS, c)):
        apex = os.path.join(SYS, c)
if apex:
    try:
        with zipfile.ZipFile(apex) as z:
            open(os.path.join(WORK, "vndk_payload.img"), "wb").write(z.read("apex_payload.img"))
        lst = subprocess.run(["debugfs", "-R", "ls -p /lib64", os.path.join(WORK, "vndk_payload.img")],
                             capture_output=True, text=True).stdout
        vndk = {ln.split("/")[5] for ln in lst.splitlines() if ln.count("/") >= 6 and ln.split("/")[5].endswith(".so")}
    except Exception as e:  # noqa: BLE001
        print(f"(gagal membaca VNDK apex: {e})")
# bionic ada di APEX runtime, bukan /system/lib64
BIONIC = {"libc.so", "libm.so", "libdl.so", "libdl_android.so", "ld-android.so"}
sys_libs = soname_set(os.path.join(SYS, "lib64")) | soname_set(os.path.join(SYS, "lib")) | BIONIC
ven_libs = soname_set(VEN) | soname_set(ODM)
missing = defaultdict(set)
checked = 0
for root in (VEN, ODM):
    for f in walk(root):
        if os.path.islink(f) or not is_elf(f):
            continue
        checked += 1
        out = subprocess.run(["readelf", "-d", f], capture_output=True, text=True).stdout
        for lib in re.findall(r"\(NEEDED\).*\[(.+?)\]", out):
            if lib not in ven_libs and lib not in vndk and lib not in sys_libs:
                missing[lib].add(os.path.relpath(f, root))
print(f"\n### 4. Library vendor/odm: {checked} ELF dicek, VNDK v30 berisi {len(vndk)} lib")
print(f"Library yang dibutuhkan vendor tapi TIDAK ada di vendor/odm/VNDK v30/system ({len(missing)}):")
print("```")
for lib in sorted(missing):
    users = sorted(missing[lib])
    print(f"{lib}  ← {', '.join(users[:4])}{' …' if len(users) > 4 else ''}")
if not missing:
    print("(tidak ada)")
print("```")
