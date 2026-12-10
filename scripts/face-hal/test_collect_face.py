import json
import stat
import tempfile
import unittest
from pathlib import Path
from unittest.mock import patch

from collect_face import collect
from inspect_face import AuditError, boot_fragments, inspect_ramdisk
from inspect_face import filesystem_entries
from report_source import summarize
from test_inspect_face import cpio
import gzip
import struct


def boot_image(ramdisk, kernel=b"kernel", version=3):
    # Android boot v3: magic, sizes, os version, header size, reserved[4], version,
    # cmdline[1536]. v4 adds a signature size field after this packed header.
    header_size = 1580 if version == 3 else 1584
    header = struct.pack("<8s9I1536s", b"ANDROID!", len(kernel), len(ramdisk), 0,
                         header_size, 0, 0, 0, 0, version, b"console=test")
    if version == 4:
        header += struct.pack("<I", 0)
    return header.ljust(4096, b"\0") + kernel.ljust((len(kernel) + 4095) // 4096 * 4096, b"\0") + ramdisk


class SourceTests(unittest.TestCase):
    def test_unreadable_directories_make_collection_incomplete(self):
        def unreadable(_root, *, followlinks, onerror):
            onerror(PermissionError(13, "Permission denied", "/image/bin/hw"))
            return iter(())
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp)
            with patch("collect_face.os.walk", unreadable):
                report = collect(root, "vendor", root / "out")
            self.assertFalse(report["complete"])
            self.assertEqual(report["errors"][0]["stage"], "directory-enumeration")
            with self.assertRaises(ValueError):
                summarize(root / "out", root / "out")

    def test_apex_walk_cannot_silently_skip_unreadable_directories(self):
        def unreadable(_root, *, followlinks, onerror):
            onerror(PermissionError(13, "Permission denied", "/apex/bin"))
            return iter(())
        with patch("inspect_face.os.walk", unreadable):
            with self.assertRaises(AuditError):
                list(filesystem_entries(Path("/apex")))

    def test_symlink_service_and_generic_vintf_are_not_skipped(self):
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp)
            mount, output = root / "mount", root / "out"
            (mount / "bin/hw").mkdir(parents=True)
            (mount / "bin/hw/vendor.samsung.hardware.biometrics.face@3.0-service").symlink_to("/apex/face/bin/service")
            (mount / "etc/init").mkdir(parents=True)
            (mount / "etc/init/generic.rc").write_text("service vendor.face_hal /vendor/bin/hw/vendor.samsung.hardware.biometrics.face@3.0-service\n")
            (mount / "etc/vintf").mkdir(parents=True)
            (mount / "etc/vintf/manifest.xml").write_text("<name>vendor.samsung.hardware.biometrics.face</name>")
            report = collect(mount, "vendor", output)
            self.assertEqual(len(report["symlinks"]), 1)
            self.assertEqual(report["symlinks"][0]["logicalTarget"], "/apex/face/bin/service")
            self.assertEqual(len(report["serviceTargets"]), 1)
            self.assertTrue((output / "vendor/etc/vintf/manifest.xml").is_file())
            self.assertFalse((output / "vendor/bin/hw/vendor.samsung.hardware.biometrics.face@3.0-service").exists())
            summary = summarize(output, output)
            self.assertIsNone(summary["serviceTargets"][0]["retainedRegularFile"])
            self.assertEqual(summary["serviceTargets"][0]["symlink"]["target"], "/apex/face/bin/service")
            self.assertFalse(summary["readyToInstall"])

    def test_missing_service_target_is_explicit_in_summary(self):
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp)
            mount, output = root / "mount", root / "out"
            (mount / "etc/init").mkdir(parents=True)
            (mount / "etc/init/face.rc").write_text("service vendor.face_hal /vendor/bin/hw/face-service\n")
            collect(mount, "vendor", output)
            summary = summarize(output, output)
            target = summary["serviceTargets"][0]
            self.assertIsNone(target["retainedRegularFile"])
            self.assertIsNone(target["symlink"])
            self.assertFalse(summary["runtimeTested"])

    def test_directory_links_never_read_host_files(self):
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp)
            mount, output = root / "mount", root / "out"
            mount.mkdir()
            (root / "external").mkdir()
            (root / "external/libFaceService.so").write_bytes(b"host content")
            (mount / "lib64").symlink_to(root / "external", target_is_directory=True)
            report = collect(mount, "vendor", output)
            self.assertEqual(len(report["symlinks"]), 1)
            self.assertEqual(report["files"], [])

    def test_system_root_is_normalized_and_ta_is_retained(self):
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp)
            mount, output = root / "mount", root / "out"
            (mount / "system/etc/ta").mkdir(parents=True)
            (mount / "system/etc/ta/faceta").write_bytes(b"trustlet")
            report = collect(mount, "system", output)
            self.assertEqual(report["files"][0]["path"], "system/etc/ta/faceta")

    def test_boot_v3_v4_kernel_alignment_and_extraction(self):
        payload = gzip.compress(cpio([("vendor/bin/hw/face-service", b"ELF", stat.S_IFREG | 0o755)]))
        for version in (3, 4):
            raw = boot_image(payload, b"k" * 4097, version)
            report, fragments = boot_fragments(raw)
            self.assertEqual(fragments[0][1], payload)
            with tempfile.TemporaryDirectory() as temp:
                root = Path(temp)
                image = root / "boot.img"
                image.write_bytes(raw)
                report = inspect_ramdisk(image, root / "out")
                self.assertTrue(report["complete"])
                self.assertEqual(report["files"][0]["bytes"], 3)

    def test_empty_boot_is_complete_and_truncated_boot_is_rejected(self):
        report, fragments = boot_fragments(boot_image(b""))
        self.assertEqual(fragments, [])
        with self.assertRaises(AuditError):
            boot_fragments(boot_image(b"ramdisk")[:-1])


if __name__ == "__main__":
    unittest.main()
