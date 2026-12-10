import importlib.util
import json
from pathlib import Path
import tempfile
import unittest
from unittest.mock import patch

SPEC = importlib.util.spec_from_file_location("frame_probe_runner", Path(__file__).with_name("run_frame_probe.py"))
MODULE = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(MODULE)


class FrameProbeEvidenceTests(unittest.TestCase):
    @staticmethod
    def payload():
        return {"frameNormalized": True, "createReturn": 0, "detectorCallCompleted": True,
                "detectorReturn": 7, "rectangleNonzero": False, "canariesIntact": True,
                "destroyCalled": True, "width": 160, "height": 120, "pixelBytes": 28800,
                "luma": 16}

    def test_raw_detector_return_is_preserved_without_match_interpretation(self):
        for status in (0, 1, 10, 11, 100, -1, 123456):
            payload = self.payload()
            payload["detectorReturn"] = status
            MODULE.validate_payload(payload, 16)

    def test_incomplete_or_unexpected_frame_evidence_rejected(self):
        changes = {"frameNormalized": False, "createReturn": True,
                   "detectorCallCompleted": False, "canariesIntact": False,
                   "destroyCalled": False, "detectorReturn": True,
                   "rectangleNonzero": True, "width": 120, "height": 160,
                   "pixelBytes": 1, "luma": 128}
        for field, value in changes.items():
            with self.subTest(field=field):
                payload = self.payload()
                payload[field] = value
                with self.assertRaises(ValueError):
                    MODULE.validate_payload(payload, 16)
        payload = self.payload()
        payload["authenticationSucceeded"] = True
        with self.assertRaises(ValueError):
            MODULE.validate_payload(payload, 16)

    def test_phone_rejected_before_download_or_workspace_creation(self):
        with tempfile.TemporaryDirectory() as directory:
            workspace = Path(directory) / "must-not-exist"
            with patch.dict(MODULE.os.environ, {"GITHUB_ACTIONS": "true"}), \
                    patch.object(MODULE.platform, "system", return_value="Linux"), \
                    patch.object(MODULE.platform, "machine", return_value="aarch64"), \
                    patch.object(MODULE.SOURCE, "fetch_source") as fetch, \
                    patch.object(MODULE.subprocess, "run") as run, \
                    patch("sys.argv", ["frame", "--workspace", str(workspace)]):
                with self.assertRaises(ValueError):
                    MODULE.main()
                fetch.assert_not_called()
                run.assert_not_called()
            self.assertFalse(workspace.exists())

    def test_download_failure_report_cannot_claim_detector_execution(self):
        with tempfile.TemporaryDirectory() as directory:
            workspace = Path(directory) / "download-failure"
            with patch.dict(MODULE.os.environ, {"GITHUB_ACTIONS": "true"}), \
                    patch.object(MODULE.platform, "system", return_value="Linux"), \
                    patch.object(MODULE.platform, "machine", return_value="x86_64"), \
                    patch.object(MODULE.SOURCE, "fetch_source", side_effect=OSError("synthetic failure")), \
                    patch.object(MODULE.subprocess, "run") as run, \
                    patch("builtins.print"), \
                    patch("sys.argv", ["frame", "--workspace", str(workspace)]):
                self.assertEqual(MODULE.main(), 1)
                run.assert_not_called()
            report = json.loads((workspace / "face-cpu-frame-probe.json").read_text())
            for key in ("fullSourceVerified", "detectorExecutionAttempted", "detectorExecutionCompleted",
                        "flatFrameChecksPassed", "faceMatchingTested", "livenessTested",
                        "enrollmentTested", "readyToInstall", "runtimeTested"):
                self.assertIs(report[key], False, key)


if __name__ == "__main__":
    unittest.main()
