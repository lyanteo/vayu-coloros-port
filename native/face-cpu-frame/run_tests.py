#!/usr/bin/env python3
"""Build and run only the standalone normalizer's synthetic buffer tests."""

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
    parser.add_argument("--sanitizers", action="store_true")
    parser.add_argument("--build-root", type=Path)
    parser.add_argument("--report", type=Path)
    args = parser.parse_args()
    if args.report and args.report.exists():
        raise SystemExit("Validation report exists; inspect before replacing it")
    root = Path(__file__).resolve().parent
    compiler = shutil.which("clang++") or shutil.which("c++")
    if compiler is None:
        raise SystemExit("A C++17 compiler is required")
    inputs = ("nv21_frame.h", "nv21_frame.cpp", "test_nv21_frame.cpp", "run_tests.py",
              "secfr_image_input.h", "secfr_image_input.cpp", "test_secfr_image_input.cpp")
    hashes = {name: hashlib.sha256((root / name).read_bytes()).hexdigest() for name in inputs}
    flags = ["-std=c++17", "-Wall", "-Wextra", "-Werror"]
    if args.sanitizers:
        flags += ["-fsanitize=address,undefined", "-fno-sanitize-recover=all", "-fno-omit-frame-pointer"]
    with tempfile.TemporaryDirectory(prefix="face-cpu-frame-", dir=args.build_root) as directory:
        environment = os.environ.copy()
        environment["TMPDIR"] = directory
        for name, sources in (
                ("test_nv21_frame", ("nv21_frame.cpp", "test_nv21_frame.cpp")),
                ("test_secfr_image_input", ("nv21_frame.cpp", "secfr_image_input.cpp",
                                             "test_secfr_image_input.cpp"))):
            executable = Path(directory) / name
            subprocess.run([compiler, *flags, *(str(root / source) for source in sources),
                            "-o", str(executable)], env=environment, check=True)
            subprocess.run([str(executable)], env=environment, check=True)
    if any(hashlib.sha256((root / name).read_bytes()).hexdigest() != digest
           for name, digest in hashes.items()):
        raise SystemExit("Sources changed during validation")
    report = {"scope": "synthetic-nv21-normalizer-tests", "passed": True,
              "executablesPassed": ["test_nv21_frame", "test_secfr_image_input"],
              "compiler": Path(compiler).name, "flags": flags, "sourceSha256": hashes,
              "normalizerExecutedWithSyntheticData": True, "nativeDonorExecuted": False,
              "cameraOpened": False, "biometricDataUsed": False,
              "readyToInstall": False, "runtimeTested": False}
    if args.report:
        with args.report.open("x") as stream:
            stream.write(json.dumps(report, indent=2) + "\n")
    print(json.dumps(report, indent=2))


if __name__ == "__main__":
    main()
