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
source_report = json.loads((output / "face-source-audit.json").read_text())
service_files = [source / item["path"] for role in source_report.get("roles", [])
                 for item in role.get("files", [])
                 if role.get("role") in ("vendor", "vendor_dlkm", "odm", "odm_dlkm")]
service_files.extend(source / item["bundlePath"] for item in source_report.get("serviceTargets", [])
                     if item.get("bundlePath"))
bundles = [bundle("face-service-audit.zip", output, [*reports, *(output / "apex-files").rglob("*"), *(output / "ramdisk-files").rglob("*"), *service_files]),
           bundle("face-native-inputs.zip", source, [*source.glob("source-*.json"), *(path for role in ("vendor", "vendor_dlkm", "system", "system_ext", "system_dlkm", "odm", "odm_dlkm", "product") for path in (source / role).rglob("*"))]),
           bundle("face-hal-reports.zip", output, reports)]
checksums = workspace / "face-audit-SHA256SUMS.txt"
checksums.write_text("".join(f"{hashlib.sha256(path.read_bytes()).hexdigest()}  {path.name}\n" for path in bundles))
for path in bundles:
    print(path.name, path.stat().st_size, "bytes")
