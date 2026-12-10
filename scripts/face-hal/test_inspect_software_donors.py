import base64
import hashlib
import unittest

from inspect_software_donors import decode_blob, parse_symbols, summarize_calls


class SoftwareDonorTests(unittest.TestCase):
    def fixture(self):
        data = b"\x7fELFoffline fixture"
        digest = hashlib.sha1(b"blob " + str(len(data)).encode() + b"\0" + data).hexdigest()
        source = {"repository": "example/native", "gitBlobSha": digest, "id": "example", "bytes": len(data)}
        document = {"sha": digest, "encoding": "base64", "content": base64.b64encode(data).decode()}
        return data, source, document

    def test_verified_git_blob(self):
        data, source, document = self.fixture()
        self.assertEqual(decode_blob(document, source), data)

    def test_rejects_changed_native_bytes(self):
        _, source, document = self.fixture()
        document["content"] = base64.b64encode(b"\x7fELFchanged fixture").decode()
        with self.assertRaisesRegex(ValueError, "integrity"):
            decode_blob(document, source)

    def test_rejects_mutable_reference_and_oversize(self):
        _, source, document = self.fixture()
        for change in ({"gitBlobSha": "main"}, {"bytes": 17 * 1024 * 1024}, {"id": "../unsafe"}):
            with self.subTest(change=change), self.assertRaises(ValueError):
                decode_blob(document, {**source, **change})

    def test_distinguishes_undefined_weak_and_defined_symbols(self):
        result = parse_symbols("""
  1: 0000000000000000 0 FUNC GLOBAL DEFAULT UND QSEECom_send_cmd
  2: 0000000000000000 0 NOTYPE WEAK DEFAULT UND optional
  3: 0000000000005014 512 FUNC GLOBAL DEFAULT 12 sec_fr_engine_init
  4: 0000000000005020 4 FUNC LOCAL DEFAULT 12 hidden
""")
        self.assertEqual([s["name"] for s in result["imports"]], ["QSEECom_send_cmd", "optional"])
        self.assertEqual([s["name"] for s in result["exports"]], ["sec_fr_engine_init"])

    def test_call_summary_handles_offsets_tail_calls_and_plt(self):
        result = summarize_calls("""0000000000005014 <sec_fr_engine_init>:
 53a4: bl 0xccb0 <QSEECom_start_app@plt>
 53a8: cbz w0, 0x55d8 <sec_fr_engine_init+0x5c4>
 53ac: b 0x7000 <FaceAuth::match()>
000000000000ccb0 <QSEECom_start_app@plt>:
 ccb0: b 0x1000 <QSEECom_start_app>
""".splitlines())
        self.assertEqual(result["matchedCalls"], 2)
        self.assertEqual(result["calls"][0]["address"], "0x53a4")
        self.assertFalse(result["callsTruncated"])

    def test_reports_call_truncation(self):
        lines = ["0000000000001000 <caller>:", " 1000: bl 0x2000 <TEEC_OpenSession>", " 1004: bl 0x2010 <TEEC_InvokeCommand>"]
        result = summarize_calls(lines, limit=1)
        self.assertEqual(result["matchedCalls"], 2)
        self.assertTrue(result["callsTruncated"])


if __name__ == "__main__":
    unittest.main()
