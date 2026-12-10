#!/usr/bin/env python3
"""Stage verified Face 2.0 donor inputs on a runner, without installing them."""

import argparse
import hashlib
import json
import os
import re
import struct
import subprocess
import tempfile
import urllib.request
from pathlib import Path, PurePosixPath

REPOSITORY = "BasGame1/vendor_samsung_gta8wifi"
COMMIT = "692729b71beb5868fa6c54f6dba9314c103dc39e"
RAW_ROOT = f"https://raw.githubusercontent.com/{REPOSITORY}/{COMMIT}/"

FILES = (
    ("proprietary/vendor/bin/hw/vendor.samsung.hardware.biometrics.face@2.0-service",
     "bin/hw/vendor.samsung.hardware.biometrics.face@2.0-service", 40760,
     "068cfa8f94cae231582054bdf57d666120e6a0c0", True),
    ("proprietary/vendor/etc/init/vendor.samsung.hardware.biometrics.face@2.0-service.rc",
     "etc/init/vendor.samsung.hardware.biometrics.face@2.0-service.rc", 334,
     "d0090d764cfd738c79aa9ce0c46e5e651d775c91", False),
    ("proprietary/vendor/bin/tee_rpc", "bin/tee_rpc", 11776,
     "987df9862ecf7fd7e188babd2e4f6d8b3aa01058", True),
    ("proprietary/vendor/lib64/libFaceAuth.so", "lib64/libFaceAuth.so", 476072,
     "43632e174ffae7d5c96ffff75f3034cc88b81e5b", True),
    ("proprietary/vendor/lib64/libarcsoft_faceid.so", "lib64/libarcsoft_faceid.so", 43349344,
     "c58617a182f95023f289ac75a2cdd1db0204e1ce", True),
    ("proprietary/vendor/lib64/libmpbase.so", "lib64/libmpbase.so", 5184,
     "2d9ea238fcd7fe67c74c08814c203bc687925ddf", True),
    ("proprietary/vendor/lib64/libteec.so", "lib64/libteec.so", 19816,
     "d2127bc44629c84ca8a4a79bca9dc4745b4186f8", True),
    ("proprietary/vendor/lib64/vendor.samsung.hardware.biometrics.face@2.0.so",
     "lib64/vendor.samsung.hardware.biometrics.face@2.0.so", 234936,
     "7ac7fbe1bba9d7d0afa66b2a1e1d7a5ec5d950a7", True),
    ("proprietary/vendor/firmware/facebeauty_cadence.bin", "firmware/facebeauty_cadence.bin",
     409568, "c79d00e5e883717bd824cfa216d136e68f588523", False),
    ("proprietary/vendor/firmware/faceid_fw.bin", "firmware/faceid_fw.bin", 2742868,
     "9db5e47dcdb57e8d6e5ccfc53e2240d0d1c0d62c", False),
)

MANIFEST = """<?xml version="1.0" encoding="UTF-8"?>
<manifest version="1.0" type="device">
    <hal format="hidl">
        <name>android.hardware.biometrics.face</name>
        <transport>hwbinder</transport>
        <version>1.0</version>
        <interface><name>IBiometricsFace</name><instance>default</instance></interface>
    </hal>
    <hal format="hidl">
        <name>vendor.samsung.hardware.biometrics.face</name>
        <transport>hwbinder</transport>
        <version>2.0</version>
        <interface><name>ISehBiometricsFace</name><instance>default</instance></interface>
    </hal>
</manifest>
"""


def git_blob_sha1(data: bytes) -> str:
    return hashlib.sha1(b"blob " + str(len(data)).encode() + b"\0" + data).hexdigest()


def validate_elf_header(data: bytes) -> None:
    if (len(data) < 64 or data[:7] != b"\x7fELF\x02\x01\x01"
            or struct.unpack_from("<H", data, 16)[0] not in (2, 3)
            or struct.unpack_from("<H", data, 18)[0] != 183
            or struct.unpack_from("<H", data, 52)[0] != 64):
        raise ValueError("expected AArch64 ELF64 donor header")


def validate_init(data: bytes) -> None:
    expected = ("service vendor.face_hal /vendor/bin/hw/"
                "vendor.samsung.hardware.biometrics.face@2.0-service")
    lines = [line.strip() for line in data.decode("utf-8").splitlines()
             if line.strip() and not line.lstrip().startswith("#")]
    if (not lines or lines[0] != expected
            or sum(line.startswith("service ") for line in lines) != 1):
        raise ValueError("unexpected donor init rc")


def inspect_needed(path: Path) -> list[str]:
    """Read dynamic metadata; never load the donor or run ldd."""
    result = subprocess.run(["readelf", "-dW", str(path)], capture_output=True,
                            text=True, timeout=30, check=True,
                            env={**os.environ, "LC_ALL": "C"})
    return sorted(set(re.findall(r"\(NEEDED\).*?\[([^\]]+)\]", result.stdout)))


def checked_entries(entries) -> tuple:
    entries = tuple(entries)
    if not entries:
        raise ValueError("empty donor entry list")
    destinations = set()
    for source, destination, size, blob, elf in entries:
        path = PurePosixPath(destination)
        if (path.is_absolute() or ".." in path.parts or str(path) != destination
                or not path.parts or path.parts[0] not in ("bin", "etc", "lib64", "firmware")
                or source != "proprietary/vendor/" + destination
                or destination in destinations
                or destination == "etc/vintf/manifest/face-vendor20.xml"
                or type(size) is not int or not 0 < size <= 64 * 1024 * 1024
                or re.fullmatch(r"[0-9a-f]{40}", blob) is None
                or type(elf) is not bool):
            raise ValueError("invalid or duplicate donor entry")
        destinations.add(destination)
    return entries


def fetch_file(target: Path, source: str, size: int, blob: str, elf: bool, opener) -> str:
    request = urllib.request.Request(RAW_ROOT + source,
                                    headers={"User-Agent": "vayu-face20-runner-staging"})
    git_hash = hashlib.sha1(b"blob " + str(size).encode() + b"\0")
    sha256 = hashlib.sha256()
    received = 0
    header = b""
    with opener(request, timeout=120) as response, target.open("xb") as stream:
        if response.status != 200:
            raise ValueError("expected complete HTTP 200 donor response")
        length = response.headers.get("Content-Length")
        if length is not None and int(length) != size:
            raise ValueError("donor Content-Length mismatch")
        while True:
            chunk = response.read(min(65536, size + 1 - received))
            if not chunk:
                break
            received += len(chunk)
            if received > size:
                raise ValueError("donor exceeds pinned size")
            header = (header + chunk)[:64] if len(header) < 64 else header
            git_hash.update(chunk)
            sha256.update(chunk)
            stream.write(chunk)
    if received != size:
        raise ValueError("truncated donor response")
    if git_hash.hexdigest() != blob:
        raise ValueError("donor Git blob mismatch")
    if elf:
        validate_elf_header(header)
    return sha256.hexdigest()


def stage_bundle(output: Path, opener=urllib.request.urlopen, entries=FILES,
                 inspector=inspect_needed) -> dict:
    """Create a new staging directory atomically; refuse existing output."""
    entries = checked_entries(entries)
    if output.is_symlink() or output.exists():
        raise ValueError("staging output already exists")
    output = output.resolve()
    output.parent.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory(prefix=".face20-stage-", dir=output.parent) as temporary:
        staging = Path(temporary) / "bundle"
        staging.mkdir()
        files = []
        for source, destination, size, blob, elf in entries:
            target = staging / "vendor" / destination
            target.parent.mkdir(parents=True, exist_ok=True)
            sha256 = fetch_file(target, source, size, blob, elf, opener)
            if destination.endswith(".rc"):
                validate_init(target.read_bytes())
            mode = 0o755 if destination.startswith("bin/") else 0o644
            target.chmod(mode)
            files.append({"source": source, "destination": "vendor/" + destination,
                          "bytes": size, "gitBlobSha1": blob, "gitBlobVerified": True,
                          "sha256": sha256, "mode": format(mode, "04o"),
                          "neededLibraries": inspector(target) if elf else []})
        manifest_path = "vendor/etc/vintf/manifest/face-vendor20.xml"
        manifest = staging / manifest_path
        manifest.parent.mkdir(parents=True, exist_ok=True)
        manifest.write_bytes(MANIFEST.encode("utf-8"))
        manifest.chmod(0o644)
        provided = {Path(item["destination"]).name for item in files
                    if item["destination"].startswith("vendor/lib64/")}
        needed = {name for item in files for name in item["neededLibraries"]}
        report = {"schema": 1, "scope": "runner-staging-only-no-image-installation",
                  "repository": REPOSITORY, "commit": COMMIT, "files": files,
                  "downloadedBytes": sum(item["bytes"] for item in files),
                  "manifest": manifest_path,
                  "manifestSha256": hashlib.sha256(manifest.read_bytes()).hexdigest(),
                  "externalNeededLibraries": sorted(needed - provided),
                  "dependencyInventoryScope": "DT_NEEDED only; excludes dlopen, symbols and namespaces",
                  "externalDependenciesResolved": False,
                  "donorBytesPreserved": True, "serviceRenamed": False,
                  "teeDependent": True, "teeCompatibilityVerified": False,
                  "cameraCompatibilityVerified": False, "matchingValidated": False,
                  "halInstalledToImage": False, "selinuxChanged": False,
                  "nativeDonorExecuted": False, "readyToInstall": False,
                  "runtimeTested": False}
        (staging / "package-report.json").write_text(json.dumps(report, indent=2) + "\n")
        if output.is_symlink() or output.exists():
            raise ValueError("staging output appeared during download")
        staging.rename(output)
    return report


def require_runner(output: Path) -> None:
    workspace = os.environ.get("GITHUB_WORKSPACE")
    if (os.environ.get("GITHUB_ACTIONS") != "true"
            or os.environ.get("RUNNER_OS") != "Linux" or not workspace
            or os.geteuid() == 0):
        raise ValueError("full donor staging requires an unprivileged Linux GitHub Actions runner")
    expected = Path(workspace).resolve() / "work" / "face20-donor"
    if output.resolve() != expected or expected.parent.resolve() != expected.parent:
        raise ValueError("use the separate GITHUB_WORKSPACE/work/face20-donor staging directory")


def main() -> None:
    parser = argparse.ArgumentParser()
    parser.add_argument("--output", type=Path, required=True)
    args = parser.parse_args()
    try:
        require_runner(args.output)
        report = stage_bundle(args.output)
    except (ValueError, OSError, subprocess.SubprocessError) as error:
        parser.exit(1, str(error) + "\n")
    print(json.dumps({"stagedFiles": len(report["files"]),
                      "downloadedBytes": report["downloadedBytes"],
                      "halInstalledToImage": False, "readyToInstall": False,
                      "runtimeTested": False}, indent=2))


if __name__ == "__main__":
    main()
