#!/usr/bin/env python3
import hashlib
import importlib.util
import io
import json
import os
from pathlib import Path
import struct
import subprocess
import tempfile
import unittest
from unittest import mock
import xml.etree.ElementTree as ET

SPEC = importlib.util.spec_from_file_location(
    "package_face20_donor", Path(__file__).with_name("package_face20_donor.py"))
MODULE = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(MODULE)


def elf_fixture(machine=183):
    data = bytearray(64)
    data[:7] = b"\x7fELF\x02\x01\x01"
    struct.pack_into("<HH", data, 16, 3, machine)
    struct.pack_into("<H", data, 52, 64)
    return bytes(data)


SERVICE = "bin/hw/vendor.samsung.hardware.biometrics.face@2.0-service"
INIT = "etc/init/vendor.samsung.hardware.biometrics.face@2.0-service.rc"
LIBRARY = "lib64/libFaceAuth.so"
INIT_DATA = ("service vendor.face_hal /vendor/" + SERVICE + "\n"
             "    class late_start\n    user system\n    group system input uhid\n").encode()


class Response(io.BytesIO):
    def __init__(self, data, status=200, length=None):
        super().__init__(data)
        self.status = status
        self.headers = {} if length is None else {"Content-Length": str(length)}


class Face20PackageTest(unittest.TestCase):
    def setUp(self):
        self.temporary = tempfile.TemporaryDirectory(prefix="face20-synthetic-test-")
        self.addCleanup(self.temporary.cleanup)
        self.root = Path(self.temporary.name)
        self.output = self.root / "bundle"
        self.data = {SERVICE: elf_fixture(), INIT: INIT_DATA,
                     LIBRARY: elf_fixture() + b"synthetic library fixture"}
        self.requests = []

    def entries(self):
        return tuple(("proprietary/vendor/" + path, path, len(data),
                      hashlib.sha1(b"blob " + str(len(data)).encode() + b"\0" + data).hexdigest(),
                      not path.endswith(".rc")) for path, data in self.data.items())

    def opener(self, request, timeout):
        self.requests.append(request)
        path = request.full_url.removeprefix(MODULE.RAW_ROOT + "proprietary/vendor/")
        data = self.data[path]
        self.assertEqual(timeout, 120)
        self.assertNotIn("authorization", {key.lower() for key, _ in request.header_items()})
        return Response(data, length=len(data))

    @staticmethod
    def inspector(path):
        return ["libFaceAuth.so", "libc.so"] if path.name.endswith("-service") else ["libc.so"]

    def stage(self, **kwargs):
        return MODULE.stage_bundle(self.output, opener=kwargs.pop("opener", self.opener),
                                   entries=kwargs.pop("entries", self.entries()),
                                   inspector=kwargs.pop("inspector", self.inspector), **kwargs)

    def assert_no_partial_output(self):
        self.assertFalse(self.output.exists())
        self.assertEqual(list(self.root.glob(".face20-stage-*")), [])

    def test_git_blob_hash(self):
        self.assertEqual(MODULE.git_blob_sha1(b"fixture"),
                         hashlib.sha1(b"blob 7\0fixture").hexdigest())

    def test_stages_unchanged_files_with_modes_and_dependency_inventory(self):
        report = self.stage()
        self.assertEqual(len(self.requests), len(self.data))
        self.assertEqual(report, json.loads((self.output / "package-report.json").read_text()))
        self.assertEqual(report["downloadedBytes"], sum(map(len, self.data.values())))
        self.assertEqual(report["externalNeededLibraries"], ["libc.so"])
        for path, data in self.data.items():
            target = self.output / "vendor" / path
            self.assertEqual(target.read_bytes(), data)
            expected_mode = 0o755 if path.startswith("bin/") else 0o644
            self.assertEqual(target.stat().st_mode & 0o777, expected_mode)
            item = next(item for item in report["files"] if item["destination"] == "vendor/" + path)
            self.assertEqual(item["sha256"], hashlib.sha256(data).hexdigest())
            self.assertTrue(item["gitBlobVerified"])
        self.assertFalse(report["serviceRenamed"])
        self.assertTrue(report["donorBytesPreserved"])
        for key in ("externalDependenciesResolved", "teeCompatibilityVerified",
                    "cameraCompatibilityVerified", "matchingValidated", "halInstalledToImage",
                    "selinuxChanged", "nativeDonorExecuted", "readyToInstall", "runtimeTested"):
            self.assertIs(report[key], False)
        self.assertFalse(any("example" in str(path) for path in self.output.rglob("*")))

    def test_late_hash_failure_leaves_no_partial_bundle(self):
        entries = list(self.entries())
        source, destination, size, _, elf = entries[-1]
        entries[-1] = (source, destination, size, "0" * 40, elf)
        with self.assertRaisesRegex(ValueError, "Git blob mismatch"):
            self.stage(entries=entries)
        self.assertEqual(len(self.requests), len(entries))
        self.assert_no_partial_output()

    def test_streams_multiple_bounded_reads_including_short_chunks(self):
        self.data = {SERVICE: elf_fixture() + b"synthetic" * 20000}
        sizes = []

        class ChunkedResponse(Response):
            def read(self, size=-1):
                sizes.append(size)
                return super().read(min(size, 31))

        self.stage(opener=lambda request, timeout: ChunkedResponse(self.data[SERVICE]))
        self.assertEqual((self.output / "vendor" / SERVICE).read_bytes(), self.data[SERVICE])
        self.assertGreater(len(sizes), 3)
        self.assertTrue(all(0 < size <= 65536 for size in sizes))

    def test_truncated_response_rejected(self):
        def truncated(request, timeout):
            return Response(self.data[SERVICE][:-1], length=len(self.data[SERVICE]))
        with self.assertRaisesRegex(ValueError, "truncated"):
            self.stage(opener=truncated)
        self.assert_no_partial_output()

    def test_oversized_response_rejected_without_content_length(self):
        with self.assertRaisesRegex(ValueError, "exceeds pinned size"):
            self.stage(opener=lambda request, timeout: Response(self.data[SERVICE] + b"extra"))
        self.assert_no_partial_output()

    def test_wrong_content_length_rejected(self):
        with self.assertRaisesRegex(ValueError, "Content-Length mismatch"):
            self.stage(opener=lambda request, timeout: Response(self.data[SERVICE], length=1))
        self.assert_no_partial_output()

    def test_partial_http_response_rejected(self):
        with self.assertRaisesRegex(ValueError, "HTTP 200"):
            self.stage(opener=lambda request, timeout: Response(self.data[SERVICE], status=206))
        self.assert_no_partial_output()

    def test_transport_failure_leaves_no_partial_bundle(self):
        def failing(request, timeout):
            raise OSError("synthetic transport failure")
        with self.assertRaisesRegex(OSError, "synthetic transport"):
            self.stage(opener=failing)
        self.assert_no_partial_output()

    def test_rejects_wrong_architecture_and_short_elf_with_valid_hash(self):
        for data in (elf_fixture(machine=62), b"\x7fELF\x02\x01\x01"):
            with self.subTest(bytes=len(data)):
                self.data[SERVICE] = data
                with self.assertRaisesRegex(ValueError, "AArch64 ELF64"):
                    self.stage()
                self.assert_no_partial_output()

    def test_rejects_changed_init_target_even_when_hash_matches(self):
        self.data[INIT] = INIT_DATA.replace(b"/vendor/bin/hw/", b"/vendor/bin/other/")
        with self.assertRaisesRegex(ValueError, "unexpected donor init"):
            self.stage()
        self.assert_no_partial_output()

    def test_inspection_failure_does_not_publish_bundle(self):
        def failing(path):
            raise subprocess.CalledProcessError(1, ["readelf", "-dW", str(path)])
        with self.assertRaises(subprocess.CalledProcessError):
            self.stage(inspector=failing)
        self.assert_no_partial_output()

    def test_existing_output_is_never_overwritten(self):
        self.output.mkdir()
        marker = self.output / "existing-user-file"
        marker.write_bytes(b"preserve")
        with self.assertRaisesRegex(ValueError, "already exists"):
            self.stage()
        self.assertEqual(marker.read_bytes(), b"preserve")
        self.assertEqual(self.requests, [])

    def test_output_symlink_is_rejected(self):
        target = self.root / "elsewhere"
        self.output.symlink_to(target)
        with self.assertRaisesRegex(ValueError, "already exists"):
            self.stage()
        self.assertTrue(self.output.is_symlink())
        self.assertFalse(target.exists())
        self.assertEqual(self.requests, [])

    def test_path_escape_and_duplicate_destinations_rejected_before_download(self):
        base = self.entries()[0]
        for entries in ((base, base), (),
                        (("proprietary/vendor/../escape", "../escape", 1, "0" * 40, False),),
                        (("proprietary/vendor//escape", "/escape", 1, "0" * 40, False),)):
            with self.subTest(entries=entries):
                with self.assertRaises(ValueError):
                    self.stage(entries=entries)
                self.assert_no_partial_output()
                self.assertEqual(self.requests, [])

    def test_cli_rejects_local_download_before_staging(self):
        with mock.patch.dict(os.environ, {}, clear=True), \
                mock.patch("sys.argv", ["package", "--output", str(self.output)]), \
                mock.patch.object(MODULE, "stage_bundle") as stage, \
                mock.patch("sys.stderr", new_callable=io.StringIO):
            with self.assertRaises(SystemExit) as error:
                MODULE.main()
            self.assertEqual(error.exception.code, 1)
            stage.assert_not_called()
        self.assert_no_partial_output()

    def test_runner_output_cannot_target_mounted_vendor(self):
        workspace = self.root / "workspace"
        environment = {"GITHUB_ACTIONS": "true", "RUNNER_OS": "Linux",
                       "GITHUB_WORKSPACE": str(workspace)}
        with mock.patch.dict(os.environ, environment, clear=True), \
                mock.patch.object(MODULE.os, "geteuid", return_value=1001):
            MODULE.require_runner(workspace / "work/face20-donor")
            with self.assertRaisesRegex(ValueError, "separate GITHUB_WORKSPACE"):
                MODULE.require_runner(workspace / "work/mnt/vendor")
            external = self.root / "external"
            external.mkdir()
            workspace.mkdir()
            (workspace / "work").symlink_to(external)
            with self.assertRaisesRegex(ValueError, "separate GITHUB_WORKSPACE"):
                MODULE.require_runner(workspace / "work/face20-donor")

    def test_readelf_inventory_is_static(self):
        result = subprocess.CompletedProcess([], 0, stdout=(
            " 0x0000000000000001 (NEEDED) Shared library: [libc.so]\n"
            " 0x0000000000000001 (NEEDED) Shared library: [libFaceAuth.so]\n"), stderr="")
        with mock.patch.object(MODULE.subprocess, "run", return_value=result) as run:
            self.assertEqual(MODULE.inspect_needed(Path("fixture.elf")), ["libFaceAuth.so", "libc.so"])
            self.assertEqual(run.call_args.args[0], ["readelf", "-dW", "fixture.elf"])
            self.assertTrue(run.call_args.kwargs["check"])

    def test_manifest_declares_both_hal_interfaces(self):
        manifest = ET.fromstring(MODULE.MANIFEST)
        self.assertEqual(manifest.attrib, {"version": "1.0", "type": "device"})
        interfaces = {(hal.findtext("name"), hal.findtext("version"),
                       hal.findtext("interface/name"), hal.findtext("interface/instance"))
                      for hal in manifest.findall("hal")}
        self.assertEqual(interfaces, {
            ("android.hardware.biometrics.face", "1.0", "IBiometricsFace", "default"),
            ("vendor.samsung.hardware.biometrics.face", "2.0", "ISehBiometricsFace", "default")})


if __name__ == "__main__":
    unittest.main()
