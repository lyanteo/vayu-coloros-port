import ctypes
import gzip
import io
import json
import stat
import struct
import tempfile
import unittest
import zipfile
from pathlib import Path

import inspect_face as face


class VendorV3(ctypes.LittleEndianStructure):
    _pack_ = 1
    _fields_ = [("magic", ctypes.c_char * 8), ("version", ctypes.c_uint32),
                ("page", ctypes.c_uint32), ("kernel", ctypes.c_uint32),
                ("ramdiskAddr", ctypes.c_uint32), ("ramdiskSize", ctypes.c_uint32),
                ("cmdline", ctypes.c_char * 2048), ("tags", ctypes.c_uint32),
                ("name", ctypes.c_char * 16), ("headerSize", ctypes.c_uint32),
                ("dtbSize", ctypes.c_uint32), ("dtbAddr", ctypes.c_uint64)]


def cpio(files):
    result = bytearray()
    for index, (name, data, mode) in enumerate([*files, ("TRAILER!!!", b"", 0)]):
        fields = [index + 1, mode, 0, 0, 1, 0, len(data), 0, 0, 0, 0, len(name.encode()) + 1, 0]
        result.extend(b"070701" + b"".join(f"{field:08x}".encode() for field in fields))
        result.extend(name.encode() + b"\0")
        result.extend(b"\0" * (-len(result) % 4))
        result.extend(data)
        result.extend(b"\0" * (-len(result) % 4))
    return bytes(result)


def vendor_image(fragments, version=4):
    header = VendorV3()
    header.magic, header.version, header.page = b"VNDRBOOT", version, 4096
    header.kernel, header.ramdiskAddr = 0x10008000, 0x11000000
    header.ramdiskSize = sum(len(data) for _, data in fragments)
    header.headerSize = ctypes.sizeof(header) + (16 if version == 4 else 0)
    header.dtbSize = 17
    result = bytearray(bytes(header))
    if version == 4:
        result.extend(struct.pack("<4I", len(fragments) * 108, len(fragments), 108, 0))
    result.extend(b"\0" * (-len(result) % 4096))
    for _, data in fragments:
        result.extend(data)
    result.extend(b"\0" * (-len(result) % 4096))
    result.extend(b"d" * header.dtbSize)
    result.extend(b"\0" * (-len(result) % 4096))
    if version == 4:
        offset = 0
        for name, data in fragments:
            result.extend(struct.pack("<3I32s16I", len(data), offset, 1, name.encode(), *([0] * 16)))
            offset += len(data)
    return bytes(result)


class InspectionTests(unittest.TestCase):
    def test_layout_matches_published_packed_header(self):
        self.assertEqual(ctypes.sizeof(VendorV3), 2112)
        self.assertEqual(VendorV3.ramdiskSize.offset, 24)
        self.assertEqual(VendorV3.headerSize.offset, 2096)

    def test_v3_uses_size_instead_of_kernel_address(self):
        fragment = gzip.compress(cpio([("vendor/bin/hw/face-service", b"ELF", stat.S_IFREG | 0o755)]))
        report, fragments = face.vendor_fragments(vendor_image([("base", fragment)], 3))
        self.assertEqual(report["ramdiskBytes"], len(fragment))
        self.assertEqual(fragments[0][1], fragment)

    def test_v4_fragments_and_dtb_alignment(self):
        fragments = [("platform", gzip.compress(cpio([]))), ("recovery", gzip.compress(cpio([])))]
        report, actual = face.vendor_fragments(vendor_image(fragments))
        self.assertEqual(report["fragments"], 2)
        self.assertEqual([data for _, data in actual], [data for _, data in fragments])

    def test_truncated_header_and_fragment_table_rejected(self):
        for raw in [b"VNDRBOOT", vendor_image([("base", gzip.compress(cpio([])))])[:-8]]:
            with self.assertRaises(face.AuditError):
                face.vendor_fragments(raw)

    def test_overlapping_fragments_rejected(self):
        raw = bytearray(vendor_image([("a", b"1234"), ("b", b"5678")]))
        table = len(raw) - 216
        struct.pack_into("<I", raw, table + 108 + 4, 0)
        with self.assertRaises(face.AuditError):
            face.vendor_fragments(raw)

    def test_unsafe_fragment_name_rejected(self):
        with self.assertRaises(face.AuditError):
            face.vendor_fragments(vendor_image([("../escape", b"1234")]))

    def test_cpio_concatenated_archives(self):
        first = cpio([("vendor/bin/hw/face", b"one", stat.S_IFREG | 0o755)])
        second = cpio([("vendor/etc/init/face.rc", b"two", stat.S_IFREG | 0o644)])
        entries = list(face.cpio_entries(first + b"\0" * 7 + second))
        self.assertEqual([payload for _, _, payload in entries], [b"one", b"two"])

    def test_cpio_unsafe_or_truncated_names_rejected(self):
        cases = [cpio([("../outside", b"x", stat.S_IFREG)]), cpio([])[:80], cpio([])[:-2]]
        for raw in cases:
            with self.assertRaises(face.AuditError):
                list(face.cpio_entries(raw))

    def test_ramdisk_report_records_decode_failure(self):
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp)
            image = root / "vendor_boot.img"
            image.write_bytes(vendor_image([("bad", b"junk")]))
            result = face.inspect_ramdisk(image, root / "out")
            self.assertFalse(result["complete"])
            self.assertEqual(len(result["errors"]), 1)

    def test_ramdisk_selects_service_and_skips_symlink(self):
        entries = [("vendor/bin/hw/face-service", b"data", stat.S_IFREG | 0o755),
                   ("vendor/bin/hw/face-symlink", b"../somewhere", stat.S_IFLNK | 0o777),
                   ("vendor/bin/hw/unrelated", b"skip", stat.S_IFREG | 0o755)]
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp)
            image = root / "vendor_boot.img"
            image.write_bytes(vendor_image([("base", gzip.compress(cpio(entries)))]))
            result = face.inspect_ramdisk(image, root / "out")
            self.assertTrue(result["complete"])
            self.assertEqual([f["path"] for f in result["files"]], [entries[0][0]])
            selected = list((root / "out").rglob("face-service"))
            self.assertEqual(selected[0].read_bytes(), b"data")

    def test_apex_payload_and_manifest_are_verified(self):
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp)
            path = root / "face.apex"
            with zipfile.ZipFile(path, "w") as archive:
                archive.writestr("apex_payload.img", b"filesystem")
                archive.writestr("apex_manifest.json", json.dumps({"name": "com.samsung.android.biometrics.face"}))
            result = face.extract_apex_zip(path, root)
            self.assertEqual(result["metadata"]["name"], "com.samsung.android.biometrics.face")
            self.assertEqual(result["apex_payload.img"]["sha256"], face.sha(b"filesystem"))

    def test_missing_apex_payload_is_not_a_success(self):
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp)
            path = root / "empty.apex"
            with zipfile.ZipFile(path, "w") as archive:
                archive.writestr("manifest.json", "{}")
            with self.assertRaises(face.AuditError):
                face.extract_apex_zip(path, root)


if __name__ == "__main__":
    unittest.main()
