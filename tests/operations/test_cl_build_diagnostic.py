"""Declared build diagnostics test schema/dispatch, never model authority."""
import contextlib
import copy
import datetime as dt
import io
import json
from pathlib import Path
import sys
import tempfile
import unittest

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / "scripts"))
import competition_refresh as refresh


class BuildDiagnosticTests(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory()
        self.addCleanup(self.temp.cleanup)
        self.root = Path(self.temp.name)
        self.now = dt.datetime.now(dt.timezone.utc).replace(microsecond=0)
        self.path = self.root / "outputs/competition/ucl_2026_27/refresh_build_status.json"
        self.path.parent.mkdir(parents=True)
        self.report = dict(schema_version="ucl-refresh-build-report-v1", edition_id="ucl_2026_27",
            diagnostic_only=True, status="blocked", reason_codes=["declared_model_gate"],
            requested_simulations=10000, seed=20260921,
            requested_cutoff_utc=self.utc(self.now), completed_at_utc=self.utc(self.now),
            publication_manifest_sha256=None, source_bundle_sha256=None, model_release_id=None,
            forecast_authority_granted=False)

    @staticmethod
    def utc(value):
        return value.isoformat().replace("+00:00", "Z")

    def read(self, report=None):
        self.path.write_text(json.dumps(self.report if report is None else report))
        return refresh.read_cl_build_diagnostic(self.root, 10000, self.now, self.now)

    def test_blocked_diagnostic_retains_original_reason_without_authority(self):
        result = self.read()
        self.assertEqual(result, self.report)
        self.assertFalse(result["forecast_authority_granted"])
        self.assertEqual(result["reason_codes"], ["declared_model_gate"])

    def test_available_diagnostic_has_exact_identity_but_remains_only_diagnostic(self):
        p = dict(self.report, status="available", reason_codes=[], publication_manifest_sha256="a"*64,
                 source_bundle_sha256="b"*64, model_release_id="declared-fixture-release")
        result = self.read(p)
        self.assertTrue(result["diagnostic_only"])
        self.assertFalse(result["forecast_authority_granted"])
        for field, value in (("publication_manifest_sha256", "bad"), ("reason_codes", ["contradictory"]),
                             ("model_release_id", None)):
            with self.subTest(field=field), self.assertRaises(refresh.RefreshError):
                self.read(dict(p, **{field: value}))

    def test_schema_controls_eligibility_flags_and_reason_types_cannot_be_forged(self):
        for field, value in (("diagnostic_only", False), ("forecast_authority_granted", True),
                             ("requested_simulations", True), ("requested_simulations", 12000),
                             ("seed", 1), ("status", "failed"), ("status", "production_ready"),
                             ("reason_codes", []), ("reason_codes", ["duplicate", "duplicate"]),
                             ("reason_codes", [["nested"]]), ("reason_codes", ["raw secret / header"]),
                             ("publication_manifest_sha256", "a"*64)):
            with self.subTest(field=field, value=value), self.assertRaises(refresh.RefreshError):
                self.read(dict(self.report, **{field: value}))
        extra = dict(self.report, production_eligible=True)
        with self.assertRaises(refresh.RefreshError):
            self.read(extra)

    def test_old_or_future_and_noncanonical_clocks_cannot_rebind_an_old_diagnostic(self):
        for field, value in (("requested_cutoff_utc", self.utc(self.now-dt.timedelta(days=1))),
                             ("completed_at_utc", self.utc(self.now+dt.timedelta(minutes=6))),
                             ("completed_at_utc", self.utc(self.now-dt.timedelta(seconds=1))),
                             ("requested_cutoff_utc", "2026-11-06T03:00:00+01:00"),
                             ("requested_cutoff_utc", "2026-99-99T00:00:00Z")):
            with self.subTest(field=field), self.assertRaises(refresh.RefreshError):
                self.read(dict(self.report, **{field: value}))

    def test_missing_oversized_and_symlinked_diagnostic_files_fail_closed(self):
        with self.assertRaises(refresh.RefreshError):
            refresh.read_cl_build_diagnostic(self.root, 10000, self.now, self.now)
        self.path.write_text(" "*32769)
        with self.assertRaises(refresh.RefreshError):
            refresh.read_cl_build_diagnostic(self.root, 10000, self.now, self.now)
        self.path.unlink()
        foreign = self.root / "declared-external.json"
        foreign.write_text(json.dumps(self.report))
        self.path.symlink_to(foreign)
        with self.assertRaises(refresh.RefreshError):
            refresh.read_cl_build_diagnostic(self.root, 10000, self.now, self.now)

    def test_configurable_cl_precision_retains_the_fixed_disabled_default(self):
        args = refresh.parse_args([])
        self.assertEqual(args.cl_forecasts, "disabled")
        self.assertEqual(args.cl_simulations, 10000)
        self.assertEqual(refresh.parse_args(["--cl-simulations=9600"]).cl_simulations, 9600)
        self.assertEqual(refresh.parse_args(["--cl-simulations=100000"]).cl_simulations, 100000)
        for value in ("100", "9599", "100001", "10000.5"):
            with self.subTest(value=value), contextlib.redirect_stderr(io.StringIO()), self.assertRaises(SystemExit):
                refresh.parse_args(["--cl-simulations="+value])


if __name__ == "__main__":
    unittest.main()
