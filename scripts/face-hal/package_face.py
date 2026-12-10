#!/usr/bin/env python3
"""Create small, non-installable audit archives and explicit checksums."""

import hashlib
import json
import sys
import zipfile
from pathlib import Path


source, output, workspace = map(Path, sys.argv[1:])
apex_report = json.loads((output / "face-apex-audit.json").read_text())
if apex_report.get("inspectionComplete") is not True:
    raise SystemExit("APEX inspection incomplete")
readme = ("OFFLINE AUDIT ONLY. This is not an installable module.\n"
          "No ROM partition, biometric data, or device setting has been changed.\n"
          "The presence of a service does not establish dependency, TEE, DSP, or camera compatibility.\n")


def bundle(name, root, files):
    destination = workspace / name
    with zipfile.ZipFile(destination, "w", compression=zipfile.ZIP_DEFLATED) as archive:
        archive.writestr("README.txt", readme)
        for path in sorted(set(files)):
            if path.is_file() and not path.is_symlink():
                archive.write(path, path.relative_to(root).as_posix())
    if destination.stat().st_size > 32 * 1024 * 1024:
        raise SystemExit(f"Audit archive exceeds budget: {name}")
    return destination


reports = list(output.glob("face-*-audit.json"))
bundles = [bundle("face-service-audit.zip", output, [*reports, *(output / "apex-files").rglob("*"), *(output / "ramdisk-files").rglob("*")]),
           bundle("face-native-inputs.zip", source, [*source.glob("source-*.json"), *(path for role in ("vendor", "system", "system_ext", "odm", "product") for path in (source / role).rglob("*"))]),
           bundle("face-hal-reports.zip", output, reports)]
checksums = workspace / "face-audit-SHA256SUMS.txt"
checksums.write_text("".join(f"{hashlib.sha256(path.read_bytes()).hexdigest()}  {path.name}\n" for path in bundles))
for path in bundles:
    print(path.name, path.stat().st_size, "bytes")
