#!/usr/bin/env python3
"""Retain a narrow set of Face service inputs from a read-only runner mount."""

import fnmatch
import hashlib
import json
import os
import posixpath
import re
import stat
import sys
from pathlib import Path


PATTERNS = ["libFaceService.so", "libsecfr_*.so", "cdsp_face.so", "libcdsp_face_skel.so",
            "vendor.samsung.hardware.biometrics.face*.so", "android.hardware.biometrics.face*.so",
            "com.samsung.android.biometrics.face*.apex", "libcamera2ndk_vendor.so", "libQSEEComAPI.so",
            "libadsprpc.so", "vendor.samsung.hardware.biometrics.face*.rc", "faceta*",
            "sec_fr*", "authhat*", "haventkn*", "qkm*", "skm*", "keymaster*"]
FACE_TEXT = re.compile(rb"biometrics[./]face|vendor[.]face_hal|libFaceService|faceta|secfr", re.I)


def collect(mount, role, output):
    report = {"schema": 3, "role": role, "files": [], "symlinks": [], "serviceTargets": [],
              "hardwareExecutables": [], "scannedEntries": 0, "errors": [],
              "inspectionEuid": os.geteuid(), "directories": []}
    output.mkdir(parents=True, exist_ok=True)
    total = 0

    def logical(source):
        relative = source.relative_to(mount)
        if role == "system" and relative.parts[0] == "system":
            relative = Path(*relative.parts[1:])
        return Path(role) / relative

    def walk_error(error):
        report["errors"].append({"path": str(error.filename), "error": str(error), "stage": "directory-enumeration"})

    for directory, dirs, files in os.walk(mount, followlinks=False, onerror=walk_error):
        current = Path(directory)
        if current.name in ("bin", "hw", "apex", "ta"):
            report["directories"].append({"path": current.relative_to(mount).as_posix(),
                                           "mode": oct(current.lstat().st_mode), "entries": len(dirs) + len(files)})
        for filename in sorted([*files, *(name for name in dirs if (Path(directory) / name).is_symlink())]):
            source = Path(directory) / filename
            relative = logical(source)
            low = "/" + relative.as_posix().lower()
            metadata = source.lstat()
            report["scannedEntries"] += 1
            hardware = "/bin/hw/" in low
            name_match = any(fnmatch.fnmatchcase(filename.lower(), pattern.lower()) for pattern in PATTERNS)
            interesting = name_match or ("/bin/" in low and any(word in low for word in ("face", "biometric")))
            if hardware:
                report["hardwareExecutables"].append({"path": relative.as_posix(), "mode": oct(metadata.st_mode), "bytes": metadata.st_size})
            if stat.S_ISLNK(metadata.st_mode):
                target = os.readlink(source)
                # Record every link, including directory links that hide executables.
                resolved = posixpath.normpath(target if target.startswith("/") else "/" + (relative.parent / target).as_posix())
                report["symlinks"].append({"path": relative.as_posix(), "target": target, "logicalTarget": resolved,
                                           "faceRelated": interesting or bool(FACE_TEXT.search(target.encode()))})
                continue
            if not stat.S_ISREG(metadata.st_mode):
                continue
            is_config = source.suffix in (".rc", ".xml") and any(part in low for part in ("/etc/init/", "/etc/vintf/"))
            content = source.read_bytes() if is_config and metadata.st_size <= 1024 * 1024 else None
            if content is not None and FACE_TEXT.search(content):
                interesting = True
                text = content.decode("utf8", "replace")
                if source.suffix == ".rc":
                    for line in text.splitlines():
                        fields = line.split()
                        if len(fields) >= 3 and fields[0] == "service":
                            report["serviceTargets"].append({"config": relative.as_posix(), "service": fields[1],
                                                              "executable": fields[2], "arguments": fields[3:]})
            if not interesting:
                continue
            if metadata.st_size > 16 * 1024 * 1024 or total + metadata.st_size > 48 * 1024 * 1024:
                report["errors"].append({"path": relative.as_posix(), "error": "Exceeds narrow collection budget"})
                continue
            data = content if content is not None else source.read_bytes()
            total += len(data)
            destination = output / relative
            destination.parent.mkdir(parents=True, exist_ok=True)
            destination.write_bytes(data)
            report["files"].append({"path": relative.as_posix(), "bytes": len(data),
                                    "sha256": hashlib.sha256(data).hexdigest(), "mode": oct(stat.S_IMODE(metadata.st_mode))})
    report["complete"] = not report["errors"]
    (output / f"source-{role}.json").write_text(json.dumps(report, indent=2) + "\n")
    print(f"{role}: retained {len(report['files'])} Face inputs, {total} bytes; {len(report['symlinks'])} links inventoried")
    return report


if __name__ == "__main__":
    result = collect(Path(sys.argv[1]), sys.argv[2], Path(sys.argv[3]))
    if result["errors"]:
        raise SystemExit("Face input collection incomplete; read source report")
