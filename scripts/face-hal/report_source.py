#!/usr/bin/env python3
"""Summarize donor path evidence without interpreting it as device readiness."""

import json
import os
import re
import sys
from pathlib import Path

from inspect_face import inspect_elf


def summarize(source, output):
    roles = [json.loads(path.read_text()) for path in sorted(source.glob("source-*.json"))]
    if not roles or any(role.get("schema") != 3 or role.get("complete") is not True for role in roles):
        raise ValueError("Expected complete source path reports")
    report = {"roles": roles, "readyToInstall": False, "runtimeTested": False,
              "serviceTargets": [], "faceSymlinks": [], "authAssets": [], "errors": [],
              "inspectionEuid": os.geteuid()}
    retained_files = {entry["path"]: source / entry["path"]
                      for role in roles for entry in role["files"]}
    retained_links = {entry["path"]: entry
                      for role in roles for entry in role["symlinks"]}
    for role in roles:
        report["errors"].extend(role["errors"])
        report["faceSymlinks"].extend(link for link in role["symlinks"] if link["faceRelated"])
        if role["role"] in ("vendor", "vendor_dlkm", "odm", "odm_dlkm") and role["inspectionEuid"] != 0:
            report["errors"].append({"role": role["role"], "error": "Partition inspection did not run as root"})
        for service in role["serviceTargets"]:
            target = service["executable"].lstrip("/")
            regular = next((entry for candidate in roles for entry in candidate["files"] if entry["path"] == target), None)
            link = retained_links.get(target)
            record = {**service, "retainedRegularFile": regular, "symlink": link,
                      "elf": None, "strings": [], "dependencies": []}
            path = retained_files.get(target)
            if path and regular:
                elf = inspect_elf(path)
                if not elf:
                    raise ValueError(f"Init target is not an ELF executable: {target}")
                record["elf"] = elf
                data = path.read_bytes()
                record["strings"] = sorted({match.group().decode("ascii", "replace")
                    for match in re.finditer(rb"[ -~]{5,}", data)
                    if re.search(rb"face|biometr|qsee|trustlet|faceta|bta|sec_fr|cdsp|firmware_mnt", match.group(), re.I)})[:400]
                record["bundlePath"] = target
                for needed in elf["needed"]:
                    candidates = [entry["path"] for candidate in roles for entry in candidate["files"]
                                  if Path(entry["path"]).name == needed]
                    record["dependencies"].append({"name": needed, "donorFilesByName": candidates})
            report["serviceTargets"].append(record)
        if role["role"] in ("vendor", "vendor_dlkm", "odm", "odm_dlkm"):
            report["authAssets"].extend(entry for entry in role["files"]
                if any(term in Path(entry["path"]).name.lower() for term in
                       ("faceta", "bta", "sec_fr", "authhat", "haventkn", "qkm", "skm", "keymaster", "cdsp_face")))
    if report["inspectionEuid"] != 0:
        report["errors"].append({"error": "Report generator did not run as root"})
    (output / "face-source-audit.json").write_text(json.dumps(report, indent=2) + "\n")
    print(f"Source: {len(report['serviceTargets'])} init targets; {len(report['faceSymlinks'])} Face-related links")
    print("Service executables:", sum(bool(item["elf"]) for item in report["serviceTargets"]))
    if report["errors"]:
        raise ValueError("Source inspection incomplete")
    return report


if __name__ == "__main__":
    summarize(Path(sys.argv[1]), Path(sys.argv[2]))
