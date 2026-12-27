"""EURO first activation and failure containment. Never contact UEFA."""
import csv
import datetime as dt
import json
from pathlib import Path
import tempfile
import unittest
from unittest import mock
import sys

sys.path.insert(0, str(Path(__file__).resolve().parents[2]/"scripts"))
import competition_refresh as ctrl


class EuroTrialTests(unittest.TestCase):
    def setUp(self):
        private = tempfile.TemporaryDirectory()
        self.addCleanup(private.cleanup)
        self.root = Path(private.name).resolve()/"project"
        for item in (ctrl.EURO_OUTPUT, "outputs/releases", "outputs/competition/uefa_nations_league_2026_27",
                     "R", "scripts", "data/competition/registries"):
            (self.root/item).mkdir(parents=True)
        self.current = self.root/ctrl.EURO_OUTPUT/"existing"
        self.current.write_text("before")
        self.lifecycle(self.root, "pre_draw")
        self.run = ctrl.Run(self.root, dry_run=True)
        self.report = dict(edition_id=ctrl.EURO_ID, status="pending", forecast_authority_granted=False,
                           source_ready=False, missing_utc=["2050960"], pending_slots=[], unresolved_status=[])

    @staticmethod
    def lifecycle(root, value):
        (root/"data/competition/registries/competition_editions.csv").write_text(
            "edition_id,lifecycle_state\n"+ctrl.EURO_ID+","+value+"\n")

    def build(self, phase, args, cwd, env, timeout):
        self.assertEqual(timeout, ctrl.EURO_BUILD_TIMEOUT)
        self.assertEqual(phase, "euro_qualifying")
        self.assertEqual(env["XGELO_EURO_CANDIDATE"], str(cwd))
        self.assertEqual(env["GIT_WORK_TREE"], str(cwd))
        self.assertEqual(cwd.name, "euro-candidate")
        self.assertFalse((cwd/"docs").exists())
        self.assertFalse((cwd/"tools").exists())
        self.assertNotEqual(cwd, self.root)
        (cwd/ctrl.EURO_OUTPUT/"existing").write_text("candidate")
        self.lifecycle(cwd, "scheduled")
        self.assertEqual(self.current.read_text(), "before")
        for name, folder, count in (("state", "audit", 11), ("outcomes", "outcomes", 9)):
            directory = cwd/ctrl.EURO_OUTPUT/folder
            directory.mkdir()
            with (directory/(name+"_manifest.csv")).open("w", newline="") as stream:
                writer = csv.writer(stream)
                writer.writerow(["manifest_sha256","validation_status","edition_id"])
                for _ in range(count):
                    writer.writerow(["a"*64, "valid", ctrl.EURO_ID])
        if self.report.get("status") == "validated":
            source = cwd/"data/competition/accepted"/ctrl.EURO_ID
            outcome = cwd/ctrl.EURO_OUTPUT/"outcomes"
            for folder, filename, fields, count in (
                (source, "source_bundle_manifest", "source_bundle_sha256", 5),
                (source, "groups", "source_group_id display_name", 12),
                (source, "fixtures", "uefa_source_fixture_id source_group_id home_team_id away_team_id "
                 "confirmed_kickoff_at_utc source_status", 192),
                (source, "results", "uefa_source_fixture_id final_home_goals final_away_goals evidence_completed_at_utc", 192),
                (outcome, "simulation_metadata", "model_release_id release_manifest_sha256 ruleset_sha256 "
                 "draw_policy_sha256 simulation_count simulation_seed", 1),
                (outcome, "team_path_probabilities", "team_id path_id", 324),
                (outcome, "fixture_forecast_form", "fixture_id forecast_status suppression_reason model_sha256 "
                 "p_home p_draw p_away", 192),
                (outcome, "qualification_ledger", "team_id place_type qualification_status "
                 "qualification_eligibility_status probability reason", 378)):
                folder.mkdir(parents=True, exist_ok=True)
                with (folder/(filename+".csv")).open("w", newline="") as stream:
                    writer = csv.writer(stream)
                    writer.writerow(fields.split())
                    for i in range(count):
                        writer.writerow([str(i)]*len(fields.split()))
            verification = cwd/ctrl.EURO_OUTPUT/"verification"
            verification.mkdir()
            (verification/"qualification.json").write_text("{}")
        (cwd/"euro-check.json").write_text(json.dumps(self.report))
        if self.report.get("status") == "blocked":
            self.run.record["stages"].append(dict(phase=phase, exit_code=1))
            raise ctrl.RefreshError("candidate failed")

    def execute(self, command=None, reviewed_run=None):
        with mock.patch.object(self.run, "command", side_effect=command or self.build):
            ctrl.refresh_euro_candidate(self.run, self.root, "Rscript", {}, reviewed_run)

    def inspect(self):
        self.eligible()
        self.execute()
        self.verify_unchanged()
        self.assertEqual(self.run.record["euro_review"]["status"], "awaiting_review")
        reviewed = self.run.id
        self.run = ctrl.Run(self.root, dry_run=True)
        return reviewed

    def verify_unchanged(self):
        self.assertEqual(self.current.read_text(), "before")
        self.assertEqual(ctrl.euro_lifecycle(self.root), "pre_draw")
        self.assertEqual(list(self.root.parent.glob("qualification-*")), [])

    def eligible(self):
        self.report.update(status="validated", groups=12, fixtures=192, confirmed_utc=192, registered_teams=54,
                           conditional_fixtures=0, missing_utc=[], simulations=10000, replay_verified=True,
                           source_ready=True, state_manifest_sha256="a"*64, outcomes_manifest_sha256="a"*64)

    def test_partial_draw_discards_both_trees(self):
        self.execute()
        self.verify_unchanged()
        self.assertTrue(self.run.record["euro_trial_finished"])
        self.assertEqual(self.run.record["euro_qualifying"]["missing_utc"], ["2050960"])

    def test_failed_first_model_cannot_activate(self):
        self.report.update(status="blocked", source_ready=True, reason="score grid")
        self.execute()
        self.verify_unchanged()
        self.assertEqual(self.run.record["euro_qualifying"]["reason"], "score grid")

    def test_incumbent_live_release_cannot_revert_to_placeholder(self):
        self.lifecycle(self.root, "in_progress")
        for status in ("pending", "blocked"):
            self.report["status"] = status
            with self.assertRaisesRegex(ctrl.RefreshError, "Active EURO"):
                self.execute()
            self.assertEqual(ctrl.euro_lifecycle(self.root), "in_progress")
            self.assertEqual(self.current.read_text(), "before")

    def test_timing_out_is_never_an_expected_hold(self):
        with self.assertRaisesRegex(ctrl.RefreshError, "exceeded"):
            self.execute(ctrl.RefreshError("exceeded"))
        self.verify_unchanged()

    def test_incomplete_receipts_fail(self):
        for key, value in (("state_manifest_sha256","b"*64), ("outcomes_manifest_sha256",None),
                           ("confirmed_utc",191), ("missing_utc",["fixture"]), ("registered_teams",53),
                           ("replay_verified",False), ("simulations",1000), ("forecast_authority_granted",True)):
            with self.subTest(field=key):
                self.eligible()
                self.report[key] = value
                with self.assertRaises(ctrl.RefreshError):
                    self.execute()
                self.verify_unchanged()

    def test_candidate_exchange_rolls_back_if_second_swap_fails(self):
        swap = ctrl.exchange_directories
        def fail_second(a, b):
            if b == self.root/ctrl.EURO_OUTPUT:
                raise OSError("second exchange")
            swap(a,b)
        reviewed = self.inspect()
        with mock.patch.object(ctrl, "exchange_directories", side_effect=fail_second), self.assertRaises(OSError):
            self.execute(reviewed_run=reviewed)
        self.verify_unchanged()
        self.assertFalse(self.run.record.get("euro_trial_finished", False))

    def test_first_activation_cannot_use_another_draw_or_altered_review(self):
        reviewed = self.inspect()

        def change_draw(phase, args, cwd, env, timeout):
            self.build(phase, args, cwd, env, timeout)
            fixture = cwd/"data/competition/accepted"/ctrl.EURO_ID/"fixtures.csv"
            fixture.write_text(fixture.read_text().replace("1,1,1,1,1,1", "1,1,1,1,7,1"))

        with self.assertRaisesRegex(ctrl.RefreshError, "inspected"):
            self.execute(change_draw, reviewed)
        self.verify_unchanged()
        (self.run.base/"euro-review"/reviewed/ctrl.EURO_OUTPUT/"outcomes/qualification_ledger.csv").write_text("replaced")
        with self.assertRaisesRegex(ctrl.RefreshError, "inspected"):
            self.execute(reviewed_run=reviewed)
        self.verify_unchanged()

    def test_first_activation_cannot_inherit_review_from_another_score_release(self):
        reviewed = self.inspect()
        for field in ("model_release_id", "release_manifest_sha256"):
            def change_release(phase, args, cwd, env, timeout):
                self.build(phase, args, cwd, env, timeout)
                path = cwd/ctrl.EURO_OUTPUT/"outcomes/simulation_metadata.csv"
                with path.open(newline="") as stream:
                    row, = csv.DictReader(stream)
                row[field] = "euro-2028-open-nb-g80-v1" if field == "model_release_id" else "e"*64
                with path.open("w", newline="") as stream:
                    writer = csv.DictWriter(stream, fieldnames=row.keys())
                    writer.writeheader()
                    writer.writerow(row)

            with self.subTest(field=field), self.assertRaisesRegex(ctrl.RefreshError, "inspected"):
                self.execute(change_release, reviewed)
            self.verify_unchanged()

    def test_complete_replay_only_enters_private_workspace(self):
        reviewed = self.inspect()
        self.execute(reviewed_run=reviewed)
        self.assertEqual(self.run.record["euro_review"]["status"], "reviewed")
        self.assertEqual(ctrl.euro_lifecycle(self.root), "scheduled")
        self.assertEqual(self.current.read_text(), "candidate")
        self.assertFalse((self.root/"docs").exists())
        self.assertFalse(self.run.record["euro_qualifying"]["forecast_authority_granted"])
        self.assertTrue(self.run.record["euro_trial_finished"])


class EuroPublicChecks(unittest.TestCase):
    def test_preview_does_not_authorize_projections(self):
        meta = {"source_status": "accepted", "production_eligible": False, "forecast_status": "pre_draw"}
        payload = dict(edition_id=ctrl.EURO_ID, metadata=meta, sections={}, schedule_preview={})
        with self.assertRaisesRegex(ctrl.RefreshError, "EURO"):
            ctrl.validate_euro_public(payload, dt.datetime.now(dt.timezone.utc))
