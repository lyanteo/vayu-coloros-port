import struct
import unittest
from unittest.mock import patch

from fetch_elf_fragments import MAX_TRANSFER, Reader, http_range, select


SOURCE = {"repository": "example/native", "gitBlobSha": "a" * 40, "bytes": 1024 * 1024}


class FragmentTests(unittest.TestCase):
    def test_bounds_checked_before_network(self):
        calls = []
        reader = Reader(SOURCE, lambda *a: calls.append(a))
        for offset, size in ((-1, 4), (0, 0), (0, 100000), (SOURCE["bytes"] - 2, 4)):
            with self.subTest(offset=offset, size=size), self.assertRaises(ValueError):
                reader.read(offset, size)
        self.assertFalse(calls)

    def test_total_transfer_budget_and_contained_range_cache(self):
        calls = []

        def fetch(url, start, size, total):
            calls.append(start)
            return b"x" * size

        reader = Reader(SOURCE, fetch)
        reader.read(0, 64000)
        self.assertEqual(reader.read(5, 4), b"xxxx")
        self.assertEqual(len(calls), 1)
        reader.transferred = MAX_TRANSFER - 1
        with self.assertRaisesRegex(ValueError, "transfer budget"):
            reader.read(70000, 2)

    def test_rejects_changed_overlapping_source_bytes(self):
        reader = Reader(SOURCE, lambda url, start, size, total: (b"a" if start == 0 else b"b") * size)
        reader.read(0, 8)
        with self.assertRaisesRegex(ValueError, "changed"):
            reader.read(4, 8)

    def test_ignored_range_refused_before_read(self):
        class Response:
            status = 200
            headers = {}

            def __enter__(self):
                return self

            def __exit__(self, *args):
                pass

            def read(self, size):
                raise AssertionError("A full native response must not be consumed")

        with patch("fetch_elf_fragments.urllib.request.urlopen", return_value=Response()):
            with self.assertRaisesRegex(ValueError, "ignored"):
                http_range("https://example.invalid/native", 0, 64, 1000)

    def test_truncated_response_rejected(self):
        reader = Reader(SOURCE, lambda *args: b"short")
        with self.assertRaisesRegex(ValueError, "size mismatch"):
            reader.read(0, 64)

    def test_wrong_architecture_rejected(self):
        reader = Reader(SOURCE, lambda url, start, size, total: b"\0" * size)
        with self.assertRaisesRegex(ValueError, "AArch64"):
            select(reader, ["sec_face_verify"])

    def test_selects_defined_function_using_independent_elf_fixture(self):
        data = bytearray(4096)
        data[:6] = b"\x7fELF\x02\x01"
        struct.pack_into("<H", data, 18, 183)
        struct.pack_into("<Q", data, 40, 0x500)
        struct.pack_into("<HHHHH", data, 54, 56, 0, 64, 5, 1)
        section_names = b"\0.shstrtab\0.text\0.dynstr\0.dynsym\0"
        data[0x100:0x100 + len(section_names)] = section_names
        symbol_names = b"\0sec_face_verify\0"
        data[0x200:0x200 + len(symbol_names)] = symbol_names
        code = bytes.fromhex("00008052c0035fd6")
        data[0x400:0x408] = code
        struct.pack_into("<IBBHQQ", data, 0x318, 1, 0x12, 0, 2, 0x1100, len(code))

        def section(index, name, kind, address, offset, size, link=0, entry_size=0):
            struct.pack_into("<IIQQQQIIQQ", data, 0x500 + index * 64, section_names.index(name), kind, 0, address,
                             offset, size, link, 0, 1, entry_size)

        section(1, b".shstrtab", 3, 0, 0x100, len(section_names))
        section(2, b".text", 1, 0x1100, 0x400, len(code))
        section(3, b".dynstr", 3, 0, 0x200, len(symbol_names))
        section(4, b".dynsym", 11, 0, 0x300, 48, link=3, entry_size=24)
        reader = Reader({**SOURCE, "bytes": len(data)}, lambda url, start, size, total: bytes(data[start:start + size]))
        result = select(reader, ["sec_face_verify"])
        self.assertEqual(result[0]["fileOffset"], 0x400)
        self.assertEqual(result[0]["address"], "0x1100")
        self.assertEqual(result[0]["bytes"], 8)
        self.assertLess(reader.transferred, len(data))


if __name__ == "__main__":
    unittest.main()
