#!/usr/bin/env python3
"""Build the enrollment guard with synthetic tokens; no Android service calls."""

import argparse
import hashlib
import json
import os
import shutil
import subprocess
import tempfile
from pathlib import Path


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--build-root", type=Path)
    parser.add_argument("--report", type=Path)
    args = parser.parse_args()
    if args.report and args.report.exists():
        raise SystemExit("Validation report exists; inspect before replacing")
    root = Path(__file__).resolve().parent
    compiler = shutil.which("clang++") or shutil.which("c++")
    if not compiler:
        raise SystemExit("A C++17 compiler with sanitizers is required")
    names = ("enrollment_gate.h", "enrollment_gate.cpp", "test_enrollment_gate.cpp", "run_tests.py")
    hashes = {name: hashlib.sha256((root / name).read_bytes()).hexdigest() for name in names}
    flags = ["-std=c++17", "-Wall", "-Wextra", "-Werror", "-pthread", "-fsanitize=address,undefined",
             "-fno-sanitize-recover=all", "-fno-omit-frame-pointer"]
    with tempfile.TemporaryDirectory(prefix="face-enrollment-", dir=args.build_root) as directory:
        executable = Path(directory) / "test_enrollment_gate"
        environment = os.environ.copy()
        environment["TMPDIR"] = directory
        subprocess.run([compiler, *flags, str(root / "enrollment_gate.cpp"),
                        str(root / "test_enrollment_gate.cpp"), "-o", str(executable)],
                       check=True, env=environment)
        subprocess.run([str(executable)], check=True, env=environment)
    if any(hashlib.sha256((root / name).read_bytes()).hexdigest() != digest
           for name, digest in hashes.items()):
        raise SystemExit("Sources changed during validation")
    report = {"scope": "synthetic-enrollment-guard-tests", "passed": True,
              "compiler": Path(compiler).name, "flags": flags, "sourceSha256": hashes,
              "productionVerifierAvailable": False, "defaultVerifierAlwaysDenies": True,
              "realCredentialTokensUsed": False, "biometricDataUsed": False,
              "phoneServiceOpened": False, "readyToInstall": False, "runtimeTested": False}
    if args.report:
        with args.report.open("x") as stream:
            stream.write(json.dumps(report, indent=2) + "\n")
    print(json.dumps(report, indent=2))


if __name__ == "__main__":
    main()
