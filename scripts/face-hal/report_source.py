#!/usr/bin/env python3
"""Summarize donor path evidence without interpreting it as device readiness."""

import json
import sys
from pathlib import Path


def summarize(source, output):
    roles = [json.loads(path.read_text()) for path in sorted(source.glob("source-*.json"))]
    if not roles or any(role.get("schema") != 3 or role.get("complete") is not True for role in roles):
        raise ValueError("Expected complete source path reports")
    report = {"roles": roles, "readyToInstall": False, "runtimeTested": False,
              "serviceTargets": [], "faceSymlinks": [], "errors": []}
    for role in roles:
        report["errors"].extend(role["errors"])
        report["faceSymlinks"].extend(link for link in role["symlinks"] if link["faceRelated"])
        for service in role["serviceTargets"]:
            target = service["executable"].lstrip("/")
            regular = next((entry for candidate in roles for entry in candidate["files"] if entry["path"] == target), None)
            link = next((entry for candidate in roles for entry in candidate["symlinks"] if entry["path"] == target), None)
            report["serviceTargets"].append({**service, "retainedRegularFile": regular, "symlink": link})
    (output / "face-source-audit.json").write_text(json.dumps(report, indent=2) + "\n")
    print(f"Source: {len(report['serviceTargets'])} init targets; {len(report['faceSymlinks'])} Face-related links")
    if report["errors"]:
        raise ValueError("Source inspection incomplete")
    return report


if __name__ == "__main__":
    summarize(Path(sys.argv[1]), Path(sys.argv[2]))
