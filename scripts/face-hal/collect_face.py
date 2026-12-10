#!/usr/bin/env python3
"""Retain a narrow set of Face service inputs from a read-only runner mount."""

import fnmatch
import hashlib
import json
import os
import stat
import sys
from pathlib import Path


mount, role, output = Path(sys.argv[1]), sys.argv[2], Path(sys.argv[3])
patterns = ["libFaceService.so", "libsecfr_*.so", "cdsp_face.so", "libcdsp_face_skel.so",
            "vendor.samsung.hardware.biometrics.face@*.so", "android.hardware.biometrics.face@1.0.so",
            "com.samsung.android.biometrics.face*.apex", "libcamera2ndk_vendor.so", "libQSEEComAPI.so",
            "libadsprpc.so", "vendor.samsung.hardware.biometrics.face*.rc"]
manifest = []
for directory, dirs, files in os.walk(mount, followlinks=False):
    for filename in sorted(files):
        if not any(fnmatch.fnmatchcase(filename, pattern) for pattern in patterns):
            continue
        source = Path(directory) / filename
        metadata = source.lstat()
        if not stat.S_ISREG(metadata.st_mode):
            continue
        relative = source.relative_to(mount)
        if role == "system" and relative.parts[0] == "system":
            relative = Path(*relative.parts[1:])
        destination = output / role / relative
        destination.parent.mkdir(parents=True, exist_ok=True)
        data = source.read_bytes()
        destination.write_bytes(data)
        manifest.append({"path": (Path(role) / relative).as_posix(), "bytes": len(data),
                         "sha256": hashlib.sha256(data).hexdigest(), "mode": oct(stat.S_IMODE(metadata.st_mode))})
(output / f"source-{role}.json").write_text(json.dumps(manifest, indent=2) + "\n")
print(f"{role}: retained {len(manifest)} Face inputs, {sum(item['bytes'] for item in manifest)} bytes")
