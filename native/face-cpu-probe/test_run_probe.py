import io
import unittest
from unittest.mock import patch

import run_probe


class Response(io.BytesIO):
    def __enter__(self):
        return self

    def __exit__(self, *args):
        self.close()


class ProbeInputTests(unittest.TestCase):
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


if __name__ == "__main__":
    unittest.main()
