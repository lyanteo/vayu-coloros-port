#!/usr/bin/env python3
"""Alat bantu port One UI 8 -> vayu (vendor MIUI 12.5 / Android 11 murni).

  patch.py props <build.prop> <debug 0|1>      ubah/ tambah prop One UI agar jalan di HP non-Samsung
  patch.py fstab <fstab> <mount...>            pastikan ada baris ext4 untuk tiap partisi logis (salin pola /system)
  patch.py group <dynamic_partitions_op_list>  cetak ukuran grup qti_dynamic_partitions
  patch.py debloat <root_system> <list>        hapus aplikasi sesuai pola di list, cetak yang dihapus
"""
import fnmatch
import os
import re
import shutil
import sys

# prop -> nilai. Kunci yang sudah ada diganti, yang belum ada ditambahkan.
PROPS = {
    # Knox / keamanan khas Samsung (tidak ada TrustZone app Samsung di vayu)
    "ro.config.knox": "0",
    "ro.config.tima": "0",
    "ro.config.timaversion": "0",
    "ro.config.iccc_version": "iccc_disabled",
    "ro.security.vaultkeeper.feature": "0",
    "ro.security.mdf.release": "0",
    "ro.security.mdf.ux": "Disabled",
    "security.mdf": "None",
    "ro.securestorage.support": "false",
    "ro.config.dmverity": "false",
    "ro.config.rkp": "false",
    "ro.config.kap_default_on": "false",
    "ro.config.kap": "false",
    "ro.frp.pst": "",
    # jangan tunggu partisi khusus Samsung
    "persist.sys.storage_preload": "0",
}
DEBUG_PROPS = {
    "ro.adb.secure": "0",
    "ro.debuggable": "1",
    "ro.secure": "0",
    "persist.sys.usb.config": "mtp,adb",
    "persist.service.adb.enable": "1",
    "persist.service.debuggable": "1",
}


def props(path, debug):
    want = dict(PROPS)
    if debug == "1":
        want.update(DEBUG_PROPS)
    lines = open(path, encoding="utf-8", errors="replace").read().splitlines()
    done, out = set(), []
    for ln in lines:
        k = ln.split("=", 1)[0].strip() if "=" in ln and not ln.lstrip().startswith("#") else None
        if k in want:
            out.append(f"{k}={want[k]}")
            done.add(k)
        else:
            out.append(ln)
    added = [k for k in want if k not in done]
    if added:
        out.append("")
        out.append("# --- port One UI -> vayu ---")
        out += [f"{k}={want[k]}" for k in added]
    with open(path, "w", encoding="utf-8") as fh:  # inode sama -> label SELinux tetap
        fh.write("\n".join(out) + "\n")
    print(f"{path}: {len(done)} prop diganti, {len(added)} ditambah")


def fstab(path, mounts):
    lines = open(path, encoding="utf-8", errors="replace").read().splitlines()
    have, tmpl, idx = set(), None, None
    for i, ln in enumerate(lines):
        f = ln.split()
        if len(f) >= 5 and not ln.lstrip().startswith("#"):
            have.add(f[1])
            if f[1] == "/system" and "logical" in f[4]:
                tmpl, idx = f, i
    if tmpl is None:
        print(f"{path}: tidak ada baris /system logical, dilewati")
        return
    added = []
    for m in mounts:
        mp = "/" + m
        if mp in have:
            continue
        new = list(tmpl)
        new[0], new[1] = m, mp
        new[2] = "ext4"
        # flag: hapus avb_keys / first_stage_mount tetap
        new[4] = ",".join(x for x in tmpl[4].split(",") if not x.startswith("avb_keys"))
        lines.insert(idx + 1, " ".join(new))
        added.append(mp)
    if added:
        with open(path, "w", encoding="utf-8") as fh:
            fh.write("\n".join(lines) + "\n")
    print(f"{path}: baris ditambah untuk {added or 'tidak ada'}")


def fstab_drop(path, mounts):
    lines = open(path, encoding="utf-8", errors="replace").read().splitlines()
    out, dropped = [], []
    for ln in lines:
        f = ln.split()
        if len(f) >= 2 and not ln.lstrip().startswith("#") and f[1] in ["/" + m for m in mounts]:
            dropped.append(f[1])
            continue
        out.append(ln)
    if dropped:
        with open(path, "w", encoding="utf-8") as fh:
            fh.write("\n".join(out) + "\n")
    print(f"{path}: baris dibuang untuk {dropped or 'tidak ada'}")


def group(path):
    for ln in open(path, encoding="utf-8", errors="replace"):
        f = ln.split()
        if len(f) == 3 and f[0] in ("add_group", "resize_group") and f[1] == "qti_dynamic_partitions":
            print(f[2])
            return
    print("")


def debloat(root, listfile):
    pats = [p.strip() for p in open(listfile, encoding="utf-8") if p.strip() and not p.startswith("#")]
    removed = 0
    # pola berisi "/" = path relatif terhadap root (folder/file utuh)
    import glob
    for p in [x for x in pats if "/" in x]:
        for t in glob.glob(os.path.join(root, p)):
            if os.path.isdir(t) and not os.path.islink(t):
                shutil.rmtree(t, ignore_errors=True)
            else:
                os.remove(t)
            print(f"  - {os.path.relpath(t, root)}")
            removed += 1
    pats = [x for x in pats if "/" not in x]
    for base in ("app", "priv-app"):
        d = os.path.join(root, base)
        if not os.path.isdir(d):
            continue
        for name in sorted(os.listdir(d)):
            if any(fnmatch.fnmatch(name, p) for p in pats):
                shutil.rmtree(os.path.join(d, name), ignore_errors=True)
                print(f"  - {base}/{name}")
                removed += 1
    print(f"debloat: {removed} aplikasi dihapus dari {root}")


if __name__ == "__main__":
    cmd, args = sys.argv[1], sys.argv[2:]
    {"props": lambda: props(*args), "fstab": lambda: fstab(args[0], args[1:]),
     "group": lambda: group(*args), "fstab-drop": lambda: fstab_drop(args[0], args[1:]), "debloat": lambda: debloat(*args)}[cmd]()
