#!/usr/bin/env python3
"""Run the fail-closed CPU Face authorization policy tests."""

import argparse
import hashlib
import json
import os
import shutil
import subprocess
import tempfile
from pathlib import Path


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--sanitizers", action="store_true")
    parser.add_argument("--report", type=Path)
    args = parser.parse_args()
    if args.report and args.report.exists():
        raise SystemExit("Validation report exists; inspect before replacing it")
    root = Path(__file__).resolve().parent
    compiler = shutil.which("clang++") or shutil.which("c++")
    if compiler is None:
        raise SystemExit("A C++17 compiler is required")
    inputs = ("face_cpu_policy.h", "face_cpu_policy.cpp", "test_face_cpu_policy.cpp", "run_tests.py")
    hashes = {name: hashlib.sha256((root / name).read_bytes()).hexdigest() for name in inputs}
    flags = ["-std=c++17", "-Wall", "-Wextra", "-Werror"]
    if args.sanitizers:
        flags += ["-fsanitize=address,undefined", "-fno-sanitize-recover=all", "-fno-omit-frame-pointer"]
    with tempfile.TemporaryDirectory(prefix="face-cpu-policy-") as directory:
        executable = Path(directory) / "test_face_cpu_policy"
        subprocess.run([compiler, *flags, *(str(root / source) for source in inputs[1:3]),
                        "-o", str(executable)], check=True, env={**os.environ, "TMPDIR": directory})
        subprocess.run([str(executable)], check=True, env={**os.environ, "TMPDIR": directory})
    if any(hashlib.sha256((root / name).read_bytes()).hexdigest() != digest
           for name, digest in hashes.items()):
        raise SystemExit("Sources changed during validation")
    report = {
        "scope": "fail-closed-face-cpu-authorization-policy",
        "passed": True,
        "compiler": Path(compiler).name,
        "flags": flags,
        "sourceSha256": hashes,
        "syntheticFaceImagesUsed": False,
        "nativeDonorLoaded": False,
        "cameraOpened": False,
        "biometricTemplatesUsed": False,
        "readyToInstall": False,
        "runtimeTested": False,
    }
    if args.report:
        args.report.write_text(json.dumps(report, indent=2) + "\n")
    print(json.dumps(report, indent=2))


if __name__ == "__main__":
    main()
