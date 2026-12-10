import hashlib
import io
import struct
import tempfile
import unittest
import urllib.error
from pathlib import Path
from unittest.mock import patch

import run_probe


class Response(io.BytesIO):
    def __init__(self, body, status=200, headers=None):
        super().__init__(body)
        self.status = status
        self.headers = headers or {}
        self.read_sizes = []

    def read(self, size=-1):
        self.read_sizes.append(size)
        return super().read(size)

    def __enter__(self):
        return self

    def __exit__(self, *args):
        self.close()


class ProbeInputTests(unittest.TestCase):
    @staticmethod
    def fixture(machine=183):
        data = bytearray(96)
        data[:6] = b"\x7fELF\x02\x01"
        struct.pack_into("<HH", data, 16, 3, machine)
        return bytes(data)

    @staticmethod
    def expected(data, **overrides):
        values = {"SIZE": len(data), "SHA256": hashlib.sha256(data).hexdigest(),
                  "BLOB": hashlib.sha1(b"blob " + str(len(data)).encode() + b"\0" + data).hexdigest()}
        values.update(overrides)
        return patch.multiple(run_probe, **values)

    def test_sparse_or_truncated_reference_rejected(self):
        for data in (b"", b"\x7fELF\x02\x01" + b"\0" * 64, b"\0" * run_probe.SIZE):
            with self.assertRaises(ValueError):
                run_probe.validate_source(data)

    def test_oversized_body_rejected(self):
        with self.assertRaises(ValueError):
            run_probe.fetch_source(lambda *args, **kwargs: Response(b"x" * (run_probe.SIZE + 1)))

    def test_validation_is_required_after_fetch(self):
        observed = []
        def open_url(request, timeout):
            observed.append((request.full_url, timeout, request.get_header("Authorization")))
            return Response(b"selected source")
        with patch.object(run_probe, "validate_source") as validate:
            self.assertEqual(run_probe.fetch_source(open_url), b"selected source")
            validate.assert_called_once_with(b"selected source")
        self.assertEqual(observed, [(run_probe.URL, 45, None)])

    def test_complete_synthetic_elf_and_bounded_read(self):
        data = self.fixture()
        response = Response(data, headers={"Content-Length": str(len(data))})
        with self.expected(data):
            self.assertEqual(run_probe.fetch_source(lambda *a, **kw: response), data)
        self.assertEqual(response.read_sizes, [len(data) + 1])

    def test_same_size_corruption_rejected(self):
        data = self.fixture()
        corrupt = data[:-1] + b"x"
        with self.expected(data), self.assertRaisesRegex(ValueError, "SHA-256"):
            run_probe.validate_source(corrupt)

    def test_git_blob_hash_is_independently_required(self):
        data = self.fixture()
        with self.expected(data, BLOB="0" * 40), self.assertRaisesRegex(ValueError, "Git blob"):
            run_probe.validate_source(data)

    def test_other_architecture_rejected_even_when_both_hashes_match(self):
        data = self.fixture(machine=62)
        with self.expected(data), self.assertRaisesRegex(ValueError, "AArch64"):
            run_probe.validate_source(data)

    def test_partial_response_rejected_before_read(self):
        response = Response(self.fixture(), status=206)
        with self.assertRaisesRegex(ValueError, "partial body"):
            run_probe.fetch_source(lambda *a, **kw: response)
        self.assertEqual(response.read_sizes, [])

    def test_wrong_content_length_rejected_before_read(self):
        response = Response(b"", headers={"Content-Length": "5"})
        with self.assertRaisesRegex(ValueError, "Content-Length"):
            run_probe.fetch_source(lambda *a, **kw: response)
        self.assertEqual(response.read_sizes, [])

    def test_rate_limit_is_not_hidden_or_retried(self):
        calls = []
        error = urllib.error.HTTPError(run_probe.URL, 403, "rate limit exceeded", {}, io.BytesIO())
        def open_url(request, timeout):
            calls.append(request.get_header("Authorization"))
            raise error
        try:
            with self.assertRaises(urllib.error.HTTPError):
                run_probe.fetch_source(open_url)
        finally:
            error.close()
        self.assertEqual(calls, [None])

    def test_download_failure_report_cannot_claim_native_execution(self):
        with tempfile.TemporaryDirectory() as directory:
            workspace = Path(directory) / "report-only"
            with patch.dict(run_probe.os.environ, {"GITHUB_ACTIONS": "true"}), \
                 patch.object(run_probe.platform, "system", return_value="Linux"), \
                 patch.object(run_probe.platform, "machine", return_value="x86_64"), \
                 patch.object(run_probe, "fetch_source", side_effect=OSError("synthetic download failure")), \
                 patch.object(run_probe.subprocess, "run") as child, \
                 patch("builtins.print"), \
                 patch("sys.argv", ["run_probe.py", "--workspace", str(workspace)]):
                self.assertEqual(run_probe.main(), 1)
                child.assert_not_called()
            report = run_probe.json.loads((workspace / "face-cpu-init-probe.json").read_text())
            self.assertEqual(report["probeStage"], "source-download")
            for key in ("fullSourceVerified", "nativeExecutionAttempted", "nativeExecutionCompleted",
                        "libraryLoaded", "initializerSucceeded", "readyToInstall", "runtimeTested"):
                self.assertIs(report[key], False, key)

    def test_source_transport_uses_pinned_commit(self):
        self.assertEqual(run_probe.SOURCE_COMMIT, "ad0c8b31e6fc99b8dca7d42b3e0c5b5d1c34acf1")
        self.assertEqual(run_probe.URL,
                         "https://raw.githubusercontent.com/AndroidBlobs/vendor_samsung_r5q/"
                         "ad0c8b31e6fc99b8dca7d42b3e0c5b5d1c34acf1/proprietary/vendor/lib64/libsecFR.so")

    def test_phone_platform_rejected_before_workspace_or_native_access(self):
        with tempfile.TemporaryDirectory() as directory:
            workspace = Path(directory) / "must-not-exist"
            with patch.dict(run_probe.os.environ, {"GITHUB_ACTIONS": "true"}), \
                 patch.object(run_probe.platform, "system", return_value="Linux"), \
                 patch.object(run_probe.platform, "machine", return_value="aarch64"), \
                 patch.object(run_probe.subprocess, "run") as child, \
                 patch("sys.argv", ["run_probe.py", "--workspace", str(workspace)]):
                with self.assertRaisesRegex(SystemExit, "never run on the phone"):
                    run_probe.main()
                child.assert_not_called()
            self.assertFalse(workspace.exists())


if __name__ == "__main__":
    unittest.main()
