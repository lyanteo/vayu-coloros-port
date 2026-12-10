#!/usr/bin/env python3
"""Exercise only flat synthetic frames through the real detector on a runner."""

import argparse
import hashlib
import http.client
import importlib.util
import json
import os
from pathlib import Path
import platform
import shutil
import subprocess

ROOT = Path(__file__).resolve().parent
READER_ROOT = ROOT.parent / "face-cpu-probe"
FRAME_ROOT = ROOT.parent / "face-cpu-frame"
if not READER_ROOT.is_dir():
    READER_ROOT = ROOT.parent / "cpu-probe"
if not FRAME_ROOT.is_dir():
    FRAME_ROOT = ROOT.parent / "cpu-frame"
SPEC = importlib.util.spec_from_file_location("initializer_source_reader", READER_ROOT / "run_probe.py")
SOURCE = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(SOURCE)


def require_runner():
    if (os.environ.get("GITHUB_ACTIONS") != "true" or platform.system() != "Linux"
            or platform.machine() != "x86_64"):
        raise ValueError("Only the Linux x86_64 Actions runner may download or execute the donor")


def validate_payload(payload, luma):
    expected_keys = {"frameNormalized", "createReturn", "detectorCallCompleted", "detectorReturn",
                     "rectangleNonzero", "canariesIntact", "destroyCalled", "width", "height",
                     "pixelBytes", "luma"}
    if set(payload) != expected_keys:
        raise ValueError("Unexpected flat-frame evidence fields")
    for key in ("frameNormalized", "detectorCallCompleted", "canariesIntact", "destroyCalled"):
        if payload[key] is not True:
            raise ValueError("Incomplete frame evidence: " + key)
    for key in ("createReturn", "detectorReturn", "width", "height", "pixelBytes", "luma"):
        if type(payload[key]) is not int:
            raise ValueError("Non-integer frame evidence: " + key)
    if (type(payload["createReturn"]) is not int or payload["createReturn"] != 0
            or type(payload["detectorReturn"]) is not int or payload["rectangleNonzero"] is not False
            or payload["width"] != 160 or payload["height"] != 120
            or payload["pixelBytes"] != 28800 or payload["luma"] != luma):
        raise ValueError("Flat-frame result requires inspection; never treat it as authentication")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--workspace", type=Path, required=True)
    args = parser.parse_args()
    require_runner()
    workspace = args.workspace.resolve()
    workspace.mkdir(parents=True, exist_ok=False)
    report = {"scope": "runner-only-experimental-flat-frame-detector-not-recognition",
              "gitBlobSha": SOURCE.BLOB, "sourceSha256": SOURCE.SHA256, "sourceBytes": SOURCE.SIZE,
              "sourceCommit": SOURCE.SOURCE_COMMIT, "fullSourceVerified": False,
              "algorithmBytesModified": False, "probeStage": "source-download",
              "detectorExecutionAttempted": False, "detectorExecutionCompleted": False,
              "syntheticFlatFramesOnly": True, "experimentalCallContract": True,
              "supportedEngineApiVerified": False, "flatFrameChecksPassed": False,
              "frames": [], "faceMatchingTested": False, "livenessTested": False,
              "enrollmentTested": False, "faceImagesOrTemplatesUsed": False,
              "syntheticZeroDatabasePlaceholderOnly": True, "cameraOpened": False,
              "phoneMutated": False, "readyToInstall": False, "runtimeTested": False}
    environment = {"PATH": os.defpath, "LC_ALL": "C", "TMPDIR": str(workspace)}

    def run(command):
        return subprocess.run(command, cwd=workspace, env=environment, check=True,
                              capture_output=True, text=True, timeout=60)

    source = workspace / "libsecFR.complete.so"
    try:
        source.write_bytes(SOURCE.fetch_source())
        report["fullSourceVerified"] = True
        report["sourceSha256BeforeExecution"] = hashlib.sha256(source.read_bytes()).hexdigest()
        report["probeStage"] = "compatibility-build"
        shim = workspace / "shim"
        shim.mkdir()
        run(["aarch64-linux-gnu-gcc", "-std=c11", "-D_GNU_SOURCE", "-fPIC", "-fno-builtin",
             "-Wall", "-Wextra", "-Werror", "-shared", str(READER_ROOT / "compat.c"),
             "-Wl,--version-script=" + str(READER_ROOT / "compat.map"), "-Wl,-soname,libc.so",
             "-Wl,-z,defs", "-lm", "-o", str(shim / "libc.so")])
        for name in ("libm.so", "libdl.so", "liblog.so"):
            shutil.copyfile(shim / "libc.so", shim / name)
        executable = workspace / "frame-probe"
        run(["aarch64-linux-gnu-g++", "-std=c++17", "-Wall", "-Wextra", "-Werror",
             "-I", str(FRAME_ROOT), str(ROOT / "frame_probe.cpp"),
             str(FRAME_ROOT / "nv21_frame.cpp"), str(FRAME_ROOT / "secfr_image_input.cpp"),
             "-ldl", "-o", str(executable)])
        emulation = ["qemu-aarch64", "-L", "/usr/aarch64-linux-gnu", "-E",
                     "LD_LIBRARY_PATH=" + str(shim), "-E", "GITHUB_ACTIONS=true", str(executable)]
        report["probeStage"] = "synthetic-helper-self-test"
        run(emulation + ["--self-test"])
        report["probeStage"] = "flat-frame-detector"
        for luma in (16, 128):
            report["detectorExecutionAttempted"] = True
            result = run(emulation + [str(source), str(luma)])
            payload = json.loads(result.stdout)
            validate_payload(payload, luma)
            report["frames"].append(payload)
        report.update(detectorExecutionCompleted=True, flatFrameChecksPassed=True,
                      probeStage="completed")
    except (OSError, ValueError, http.client.HTTPException, subprocess.SubprocessError) as error:
        report["errorType"] = type(error).__name__
        report["error"] = str(error)[:2000]
        if isinstance(error, subprocess.CalledProcessError):
            report["childReturnCode"] = error.returncode
            report["childStderr"] = (error.stderr or "")[-4000:]
            report["childStdout"] = (error.stdout or "")[-2000:]
    finally:
        if source.exists():
            report["sourceSha256AfterExecution"] = hashlib.sha256(source.read_bytes()).hexdigest()
            if report["sourceSha256AfterExecution"] != SOURCE.SHA256:
                report["flatFrameChecksPassed"] = False
                report["error"] = "Source bytes changed; frame evidence rejected"
        (workspace / "face-cpu-frame-probe.json").write_text(json.dumps(report, indent=2) + "\n")
    print(json.dumps({key: report[key] for key in ("fullSourceVerified", "probeStage",
                     "flatFrameChecksPassed", "faceMatchingTested", "readyToInstall", "runtimeTested")}))
    return 0 if report["flatFrameChecksPassed"] else 1


if __name__ == "__main__":
    raise SystemExit(main())
