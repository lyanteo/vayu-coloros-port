import io
import hashlib
import ssl
import struct
import tarfile
import tempfile
import unittest
import zipfile
from pathlib import Path
from unittest.mock import MagicMock, patch

from inspect_auth_firmware import SplitRanges, certificate_metadata, complete_free_fat_tail, http_range, image_inventory, inspect


class FirmwareTests(unittest.TestCase):
    @staticmethod
    def fat16_fixture(allocated=2):
        # Independent BPB fields for 8192 sectors, two 32-sector FATs and one
        # root-directory sector. Only cluster 2's data is retained initially.
        header = bytearray(512)
        header[54:62] = b"FAT16   "
        struct.pack_into("<H", header, 11, 512)
        header[13] = 1
        struct.pack_into("<H", header, 14, 1)
        header[16] = 2
        struct.pack_into("<H", header, 17, 16)
        struct.pack_into("<H", header, 19, 8192)
        struct.pack_into("<H", header, 22, 32)
        fat = bytearray(32 * 512)
        struct.pack_into("<HH", fat, 0, 0xfff8, 0xffff)
        struct.pack_into("<H", fat, allocated * 2, 0xffff)
        return bytes(header) + bytes(fat) * 2 + b"\0" * 512 + b"D" * 512

    def test_restores_only_free_fat_tail_after_matching_both_allocation_tables(self):
        with tempfile.TemporaryDirectory() as temporary:
            image = Path(temporary) / "NON-HLOS.bin"
            original = self.fat16_fixture()
            image.write_bytes(original)
            normalized, evidence = complete_free_fat_tail(image)
            self.assertEqual(normalized.stat().st_size, 8192 * 512)
            self.assertEqual(normalized.read_bytes()[:len(original)], original)
            self.assertEqual(image.read_bytes(), original)
            self.assertTrue(evidence["missingTailContainsOnlyFreeClusters"])
            self.assertEqual(evidence["allocationTableCopiesChecked"], 2)

    def test_never_pads_missing_allocated_data_or_disagreeing_fat_copies(self):
        with tempfile.TemporaryDirectory() as temporary:
            image = Path(temporary) / "NON-HLOS.bin"
            image.write_bytes(self.fat16_fixture(allocated=3))
            with self.assertRaisesRegex(ValueError, "allocated cluster data"):
                complete_free_fat_tail(image)
            inconsistent = bytearray(self.fat16_fixture())
            inconsistent[512 + 32 * 512 + 4] ^= 1
            image.write_bytes(inconsistent)
            with self.assertRaisesRegex(ValueError, "copies disagree"):
                complete_free_fat_tail(image)
    def test_extracts_embedded_public_ca_certificate_and_rejects_invalid_der(self):
        bundle = ssl.get_default_verify_paths().cafile
        if not bundle:
            self.skipTest("No public CA fixture available")
        text = Path(bundle).read_text()
        start = text.index("-----BEGIN CERTIFICATE-----")
        end = text.index("-----END CERTIFICATE-----", start) + len("-----END CERTIFICATE-----")
        der = ssl.PEM_cert_to_DER_cert(text[start:end])
        prefix = b"firmware fixture\x30\x82\x02\x00" + b"x" * 512
        certificates = certificate_metadata(prefix + der)
        self.assertEqual(len(certificates), 1)
        self.assertEqual(certificates[0]["offset"], len(prefix))
        self.assertEqual(certificates[0]["sha256"], hashlib.sha256(der).hexdigest())
        self.assertTrue(certificates[0]["subject"])
        self.assertEqual(certificate_metadata(b"not a certificate"), [])

    def test_reads_and_seeks_across_split_boundaries(self):
        data = b"0123456789abcdefghij"
        parts = [{"size": 7, "data": data[:7]}, {"size": 13, "data": data[7:]}]
        reader = SplitRanges(parts, lambda p, a, b: p["data"][a:b + 1], block_size=8)
        self.assertEqual(reader.read(12), data[:12])
        self.assertEqual(reader.seek(-4, io.SEEK_END), 16)
        self.assertEqual(reader.read(20), data[16:])
        self.assertEqual(reader.read(1), b"")
        reader.seek(30)
        self.assertEqual(reader.read(), b"")
        reader.seek(6)
        self.assertEqual(reader.read(4), data[6:10])
        with self.assertRaises(ValueError):
            reader.seek(-1)
        with self.assertRaises(ValueError):
            reader.read(9 * 1024 * 1024)

    def test_ignored_ranges_never_read_whole_firmware(self):
        response = MagicMock()
        response.__enter__.return_value = response
        response.status = 200
        with patch("inspect_auth_firmware.urllib.request.urlopen", return_value=response):
            with self.assertRaises(ValueError):
                http_range({"size": 100000, "browser_download_url": "https://example.invalid/part"}, 5, 10)
        response.read.assert_not_called()

    def test_truncated_part_is_rejected(self):
        reader = SplitRanges([{"size": 10}], lambda *args: b"short", block_size=10)
        with self.assertRaises(ValueError):
            reader.read(10)

    def test_fat_listing_hashes_auth_files_and_rejects_empty_inventory(self):
        listing = ("Path = modem.bin\nType = FAT\n\n----------\n"
                   "Path = image\nFolder = +\n\nPath = image/sec_fr.mbn\nFolder = -\nSize = 3\n\n"
                   "Path = image/unrelated.mbn\nFolder = -\nSize = 10\n\n")
        with tempfile.TemporaryDirectory() as temporary:
            image = Path(temporary) / "modem.bin"
            image.write_bytes(b"filesystem fixture")
            with patch("inspect_auth_firmware.subprocess.run") as command:
                command.side_effect = [MagicMock(stdout=listing), MagicMock(stdout=b"TA!")]
                report = image_inventory(image)
                self.assertEqual(report["scannedEntries"], 3)
                self.assertEqual([entry["path"] for entry in report["matches"]], ["image/sec_fr.mbn"])
                self.assertEqual(report["matches"][0]["bytes"], 3)
                self.assertTrue(report["complete"])
            with patch("inspect_auth_firmware.subprocess.run", return_value=MagicMock(stdout="----------\n")):
                with self.assertRaises(ValueError):
                    image_inventory(image)

    def test_android_sparse_image_is_converted_before_filesystem_inspection(self):
        with tempfile.TemporaryDirectory() as temporary:
            image = Path(temporary) / "NON-HLOS.bin"
            image.write_bytes(b"\x3a\xff\x26\xed" + b"sparse fixture")
            def run(command, **kwargs):
                if command[0] == "simg2img":
                    Path(command[-1]).write_bytes(b"raw filesystem fixture")
                    return MagicMock()
                self.assertEqual(command[-1], str(image) + ".raw")
                return MagicMock(stdout="----------\nPath = image\nFolder = +\n\n")
            with patch("inspect_auth_firmware.subprocess.run", side_effect=run):
                report = image_inventory(image)
            self.assertTrue(report["androidSparseConverted"])
            self.assertTrue(report["complete"])

    def test_skips_large_ap_and_verifies_selected_archive_crcs(self):
        def donor(name, payload):
            target = io.BytesIO()
            with tarfile.open(fileobj=target, mode="w") as archive:
                item = tarfile.TarInfo(name)
                item.size = len(payload)
                archive.addfile(item, io.BytesIO(payload))
            return target.getvalue() + b"MD5 trailer"
        target = io.BytesIO()
        with zipfile.ZipFile(target, "w", compression=zipfile.ZIP_STORED) as archive:
            archive.writestr("BL_fixture.tar.md5", donor("tz.mbn", b"trustzone"))
            archive.writestr("AP_fixture.tar.md5", b"A" * (3 * 1024 * 1024))
            archive.writestr("CP_fixture.tar.md5", donor("modem.bin", b"modem filesystem fixture"))
        data = target.getvalue()
        split = len(data) // 2
        parts = [{"size": split, "data": data[:split]}, {"size": len(data) - split, "data": data[split:]}]
        with tempfile.TemporaryDirectory() as temporary, patch("inspect_auth_firmware.image_inventory") as inventory:
            inventory.return_value = {"image": "modem.bin", "complete": True, "matches": []}
            report = inspect(parts, Path(temporary), lambda p, a, b: p["data"][a:b + 1], block_size=65536)
            self.assertEqual(inventory.call_count, 1)
            self.assertEqual((Path(temporary) / "CP/modem.bin").read_bytes(), b"modem filesystem fixture")
        with tempfile.TemporaryDirectory() as temporary, patch("inspect_auth_firmware.image_inventory", side_effect=ValueError("Unsupported format")):
            incomplete = inspect(parts, Path(temporary), lambda p, a, b: p["data"][a:b + 1], block_size=65536)
            self.assertFalse(incomplete["inspectionComplete"])
            self.assertTrue(incomplete["archives"][1]["zipCRCVerified"])
            self.assertIn("headerHex", incomplete["archives"][1]["images"][0])
            self.assertFalse(incomplete["readyToInstall"])
        self.assertEqual([item["role"] for item in report["archives"]], ["BL", "CP"])
        self.assertTrue(all(item["zipCRCVerified"] for item in report["archives"]))
        self.assertLess(report["transferredBytes"], 512 * 1024)
        self.assertFalse(report["fullFirmwareMd5Verified"])
        self.assertFalse(report["readyToInstall"])


if __name__ == "__main__":
    unittest.main()
