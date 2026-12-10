import hashlib
import json
import tempfile
import unittest
import zipfile
from pathlib import Path

from package_face import package


class PackageTests(unittest.TestCase):
    def test_separate_source_and_report_roots_retain_verified_service(self):
        with tempfile.TemporaryDirectory() as temporary:
            root = Path(temporary)
            source, output, workspace = (root / name for name in ("source", "out", "workspace"))
            for directory in (source, output, workspace):
                directory.mkdir()
            target = "vendor/bin/hw/vendor.samsung.hardware.biometrics.face@3.0-service"
            service = source / target
            service.parent.mkdir(parents=True)
            service.write_bytes(b"service fixture")
            apex = source / "vendor/apex/com.samsung.android.biometrics.face.signed.apex"
            apex.parent.mkdir(parents=True)
            apex.write_bytes(b"apex fixture")
            (source / "vendor/bin/hw/face-link").symlink_to(service)
            (output / "face-apex-audit.json").write_text(json.dumps({"inspectionComplete": True}))
            report = {"roles": [{"role": "vendor", "files": [{"path": target},
                       {"path": apex.relative_to(source).as_posix()}]}],
                      "serviceTargets": [{"bundlePath": target}],
                      "readyToInstall": False, "runtimeTested": False}
            (output / "face-source-audit.json").write_text(json.dumps(report))
            (source / "source-vendor.json").write_text(json.dumps(report["roles"][0]))

            bundles = package(source, output, workspace)

            with zipfile.ZipFile(bundles[0]) as archive:
                self.assertEqual(archive.read(target), b"service fixture")
                self.assertEqual(archive.read(apex.relative_to(source).as_posix()), b"apex fixture")
                self.assertEqual(archive.namelist().count(target), 1)
                self.assertNotIn("vendor/bin/hw/face-link", archive.namelist())
                self.assertTrue(all(not name.startswith("/") and ".." not in Path(name).parts
                                    for name in archive.namelist()))
                self.assertFalse(json.loads(archive.read("face-source-audit.json"))["readyToInstall"])
            with zipfile.ZipFile(bundles[1]) as archive:
                self.assertEqual(archive.read(target), b"service fixture")
                self.assertIn("source-vendor.json", archive.namelist())
            with zipfile.ZipFile(bundles[2]) as archive:
                self.assertNotIn(target, archive.namelist())
            expected = "".join(f"{hashlib.sha256(path.read_bytes()).hexdigest()}  {path.name}\n"
                               for path in bundles)
            self.assertEqual((workspace / "face-audit-SHA256SUMS.txt").read_text(), expected)


if __name__ == "__main__":
    unittest.main()
