#!/usr/bin/env python3
"""Run the complete immutable algorithm initializer only on an isolated runner."""

import argparse
import hashlib
import http.client
import json
import os
import platform
import shutil
import struct
import subprocess
import urllib.request
from pathlib import Path


BLOB = "692b2161b469c5f55d5c050c6c6a6d745de1663f"
SIZE = 9054688
SHA256 = "6a1a7ead4c38544ba7fd9c9043e6189f149fea472ee07a367e6405e297e5796c"
SOURCE_COMMIT = "ad0c8b31e6fc99b8dca7d42b3e0c5b5d1c34acf1"
URL = ("https://raw.githubusercontent.com/AndroidBlobs/vendor_samsung_r5q/" +
       SOURCE_COMMIT + "/proprietary/vendor/lib64/libsecFR.so")


def validate_source(data):
    if len(data) != SIZE or hashlib.sha256(data).hexdigest() != SHA256:
        raise ValueError("Complete source size or SHA-256 mismatch")
    if hashlib.sha1(b"blob " + str(len(data)).encode() + b"\0" + data).hexdigest() != BLOB:
        raise ValueError("Immutable Git blob hash mismatch")
    if data[:6] != b"\x7fELF\x02\x01" or struct.unpack_from("<HH", data, 16) != (3, 183):
        raise ValueError("Expected complete AArch64 ELF64 shared object")


def fetch_source(open_url=urllib.request.urlopen):
    request = urllib.request.Request(URL, headers={"User-Agent": "face-cpu-initializer-probe"})
    with open_url(request, timeout=45) as response:
        if response.status != 200:
            raise ValueError("Expected a complete source response, not a partial body")
        length = response.headers.get("Content-Length")
        if length is not None and int(length) != SIZE:
            raise ValueError("Complete source Content-Length mismatch")
        data = response.read(SIZE + 1)
    validate_source(data)
    return data


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--workspace", type=Path, required=True)
    args = parser.parse_args()
    if os.environ.get("GITHUB_ACTIONS") != "true" or platform.system() != "Linux" or platform.machine() != "x86_64":
        raise SystemExit("This probe is restricted to the Linux x86_64 Actions runner; never run on the phone")
    workspace = args.workspace.resolve()
    workspace.mkdir(parents=True, exist_ok=False)
    report = {"scope": "runner-only-emulated-native-initialization-not-recognition",
              "gitBlobSha": BLOB, "sourceSha256": SHA256, "sourceBytes": SIZE,
              "sourceCommit": SOURCE_COMMIT, "sourceUrl": URL,
              "sourceTransport": "public-raw-https-immutable-commit-no-credentials",
              "fullSourceVerified": False, "algorithmBytesModified": False,
              "environment": "qemu-aarch64 with explicit glibc LIBC-version forwarding shims",
              "probeStage": "source-download", "nativeExecutionAttempted": False,
              "nativeExecutionCompleted": False,
              "libraryLoaded": False, "initializerSucceeded": False,
              "faceMatchingTested": False, "livenessTested": False,
              "faceImagesOrTemplatesUsed": False, "phoneMutated": False,
              "readyToInstall": False, "runtimeTested": False}
    root = Path(__file__).resolve().parent
    environment = {"PATH": os.defpath, "LC_ALL": "C", "TMPDIR": str(workspace)}

    def run(command):
        return subprocess.run(command, cwd=workspace, env=environment, check=True,
                              capture_output=True, text=True, timeout=60)

    try:
        source = workspace / "libsecFR.complete.so"
        source.write_bytes(fetch_source())
        report["fullSourceVerified"] = True
        report["sourceSha256BeforeExecution"] = hashlib.sha256(source.read_bytes()).hexdigest()
        report["probeStage"] = "compatibility-build"
        shim = workspace / "shim"
        shim.mkdir()
        flags = ["aarch64-linux-gnu-gcc", "-std=c11", "-D_GNU_SOURCE", "-fPIC", "-fno-builtin",
                 "-Wall", "-Wextra", "-Werror", "-shared", str(root / "compat.c"),
                 "-Wl,--version-script=" + str(root / "compat.map"), "-Wl,-soname,libc.so",
                 "-Wl,-z,defs", "-lm", "-o", str(shim / "libc.so")]
        run(flags)
        for name in ("libm.so", "libdl.so", "liblog.so"):
            shutil.copyfile(shim / "libc.so", shim / name)
        executable = workspace / "initializer-probe"
        run(["aarch64-linux-gnu-gcc", "-std=c11", "-Wall", "-Wextra", "-Werror",
              str(root / "probe.c"), "-ldl", "-o", str(executable)])
        report["probeStage"] = "emulated-initialization"
        report["nativeExecutionAttempted"] = True
        result = run(["qemu-aarch64", "-L", "/usr/aarch64-linux-gnu", "-E",
                      "LD_LIBRARY_PATH=" + str(shim), str(executable), str(source)])
        report["nativeExecutionCompleted"] = True
        payload = json.loads(result.stdout)
        if payload != {"createReturn": 0, "destroyCalled": True}:
            raise ValueError("Initializer result did not match the observed success contract")
        report.update(libraryLoaded=True, initializerSucceeded=True, initializerResult=payload,
                      probeStage="completed")
    except (OSError, ValueError, http.client.HTTPException, subprocess.SubprocessError) as error:
        report["errorType"] = type(error).__name__
        report["error"] = str(error)[:2000]
        if isinstance(error, subprocess.CalledProcessError):
            report["childReturnCode"] = error.returncode
            report["childStderr"] = (error.stderr or "")[-4000:]
            report["childStdout"] = (error.stdout or "")[-2000:]
    finally:
        source = workspace / "libsecFR.complete.so"
        if source.exists():
            report["sourceSha256AfterExecution"] = hashlib.sha256(source.read_bytes()).hexdigest()
            if report["sourceSha256AfterExecution"] != SHA256:
                report["initializerSucceeded"] = False
                report["error"] = "Source bytes changed; initializer evidence rejected"
        report["sourceSha256"] = SHA256
        (workspace / "face-cpu-init-probe.json").write_text(json.dumps(report, indent=2) + "\n")
    print(json.dumps({key: report[key] for key in ("fullSourceVerified", "initializerSucceeded",
                                                  "faceMatchingTested", "readyToInstall", "runtimeTested")}))
    return 0 if report["initializerSucceeded"] else 1


if __name__ == "__main__":
    raise SystemExit(main())
