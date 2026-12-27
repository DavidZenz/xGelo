#!/usr/bin/env python3
"""Offline, disposable rehearsal of first EURO activation, including two fresh R replays.

Run from a current pre-draw snapshot with the registered, unplayed NL quarter-finals.
This takes considerably longer than the unit tests. No production tree, model, fixture
time, network provider, or Git index is written. The private site is deleted on exit.
"""
import argparse
import csv
import datetime as dt
import filecmp
import json
import os
from pathlib import Path
import shutil
import subprocess
import sys
import tempfile

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT/"scripts"))
import competition_refresh as ctrl

NL = ctrl.ROUTES["nations-league"]

# Only the network inputs are injected. In particular this still exercises Phase
# 13 source admission, the EURO score release and all production read-backs.
NL_INPUT = """
set.seed(16017L)
stopifnot(basename(getwd()) == "rehearsal", !file.exists(".git"))
acq <- new.env()
sys.source("scripts/acquire_uefa_snapshot.R", acq)
acq$phase13_acquire_fetch_structured_url <- function(url, ...) {
  raw <- readBin("synthetic-nl.json", "raw", 12e6)
  list(payload=jsonlite::fromJSON(rawToChar(raw), simplifyVector=FALSE), raw_bytes=raw, source_url=url)
}
acq$phase13_acquire_main(c("--official-uefa-nations-league", "--edition-id",
  "uefa_nations_league_2026_27", "--operator", "automation",
  "--operator-action", "isolated first activation test", "--validation-passed", "true", "--publish-accepted"))
"""

EURO_INPUT = """
set.seed(16017L)
stopifnot(basename(getwd()) == "euro-candidate", !file.exists(".git"))
source("scripts/refresh_euro_qualifying.R")
original <- euro_refresh_runtime
euro_refresh_runtime <- function(root) {
  rt <- original(root)
  sys.source("tests/testthat/helper-euro-live.R", rt$api)
  draw <- rt$api$test_euro_draw(root)
  raw <- charToRaw(as.character(jsonlite::toJSON(draw$payload, auto_unbox=TRUE)))
  rt$acquisition$phase13_acquire_fetch_structured_url <- function(url, ...) {
    stopifnot(identical(url, rt$api$euro_matches_url()))
    list(raw_bytes=raw, source_url=url)
  }
  rt
}
euro_refresh_main("--candidate")
"""


class OfflineRun(ctrl.Run):
    def command(self, phase, args, cwd=None, env=None, **options):
        if phase == "euro_qualifying":
            helper = Path("tests/testthat/helper-euro-live.R")
            (cwd/helper).parent.mkdir(parents=True)
            shutil.copyfile(self.root/helper, cwd/helper)
            args = [args[0], "--vanilla", "-e", EURO_INPUT]
        try:
            super().command(phase, args, cwd=cwd, env=env, **options)
        except Exception:
            print(self.log.read_text()[-2200:], file=sys.stderr)
            raise
        if phase == "euro_qualifying" and ctrl.read_json(cwd/"euro-check.json").get("status") == "validated":
            # Simulate the review in this disposable test only. Use the same
            # evidence comparison as a fresh run against the same football facts.
            report = ctrl.read_json(cwd/"euro-check.json")
            self.inspection.record["euro_qualifying"] = report
            if ctrl.euro_first_review(self.inspection, cwd, report):
                raise RuntimeError("The first candidate skipped inspection")


def snapshot(project):
    copy = ctrl.snapshot_copy_function()
    for path in ("R", "scripts", "data/competition", "outputs/releases",
                 "outputs/competition/"+NL, ctrl.EURO_OUTPUT):
        shutil.copytree(ROOT/path, project/path, copy_function=copy,
                        ignore=shutil.ignore_patterns("__pycache__", "checkpoints", "*.lock"))
    for path in ("DESCRIPTION", "renv.lock", ".planning/PROJECT.md", "data/processed/elo_ratings.csv",
                 "tests/testthat/helper-euro-live.R", ctrl.EURO_SCHEDULE,
                 "outputs/benchmarks/rolling_tournaments/phase09-baselines-frozen/manifests/model_manifests.csv"):
        if (ROOT/path).is_file():
            (project/path).parent.mkdir(parents=True, exist_ok=True)
            copy(ROOT/path, project/path)
    (project/"docs").mkdir()


def synthetic_inputs(project):
    if ctrl.euro_lifecycle(project) != "pre_draw":
        raise RuntimeError("The first-activation rehearsal requires a pre-draw snapshot")
    fixtures = project/"data/competition/local_raw"/NL/"nl-2026-27-official-uefa-v2/fixtures.json"
    matches = json.loads(fixtures.read_bytes())
    ties = [m for m in matches if not m.get("group") and m["round"]["metaData"]["type"] == "QUARTER_FINALS"]
    if len(ties) != 8 or any(m["status"] != "UPCOMING" for m in ties):
        raise RuntimeError("The rehearsal needs the eight scheduled quarter-final legs")
    for match in ties:
        leg = match["leg"]["number"]
        day = "2026-12-15" if leg == 1 else "2026-12-20"
        match["status"] = "FINISHED"
        match["kickOffTime"].update(date=day, dateTime=day+"T17:00:00Z")
        match["fullTimeAt"] = day+"T18:55:07.456Z"
        score = dict(home=2-leg, away=0)
        match["score"] = dict(regular=score, total=score)
        win = dict(reason="WIN_REGULAR", team=match["homeTeam"]) if leg == 1 else dict(reason="DRAW")
        match["winner"] = dict(match=win)
    (project/"synthetic-nl.json").write_text(json.dumps(matches, separators=(",", ":"), ensure_ascii=False))
    # Keep the actual spread, including the mismatches the former grid rejected.
    history = "data/processed/elo_ratings.csv"
    if not filecmp.cmp(project/history, ROOT/history, shallow=False):
        raise RuntimeError("The rehearsal must use unmodified national ratings")


def check_score_releases(project):
    def read_rows(path):
        with (project/path).open(newline="") as stream:
            return list(csv.DictReader(stream))

    parent, = read_rows("outputs/releases/approved_release.csv")
    selected, = read_rows("outputs/releases/euro/approved_release.csv")
    path = Path("outputs/releases/euro")/selected["release_manifest_path"]
    contract, = read_rows(path)
    directory = Path("outputs/releases")/parent["release_id"]
    fit = ctrl.read_json(project/directory/"model_contract.json")
    if (ctrl.sha(project/path) != selected["manifest_sha256"] or
            contract["release_id"] != selected["release_id"] or contract["edition_id"] != ctrl.EURO_ID or
            contract["parent_manifest_sha256"] != parent["manifest_sha256"] or
            contract["parent_selector_sha256"] != parent["row_sha256"] or
            contract["parent_release_id"] != parent["release_id"] or
            contract["model_sha256"] != ctrl.sha(project/directory/fit["model_artifact"]) or
            contract["calibrator_sha256"] != ctrl.sha(project/directory/fit["calibrator_artifact"]) or
            contract["calibration_gate_sha256"] != fit["calibration_gate_sha256"] or
            fit["score_support_g"] != 40 or contract["score_support_max"] != "80" or
            contract["raw_tail_tolerance"] != "1e-10" or
            contract["publication_authority"] != "FALSE"):
        raise RuntimeError("EURO scoring release is not bound to the approved model")
    # NL group play has finished, so check the live legs as well as state.
    legs = ctrl.read_json(project/"outputs/competition"/NL/"official_leg_forecasts/forecasts.json")
    if (not legs["rows"] or legs["release_id"] != parent["release_id"] or
            legs["release_selector_sha256"] != parent["row_sha256"] or
            legs["release_manifest_sha256"] != parent["manifest_sha256"] or
            any(leg["model_release_id"] != parent["release_id"] or
                leg["model_sha256"] != contract["model_sha256"] or
                leg["calibrator_sha256"] != contract["calibrator_sha256"] for leg in legs["rows"])):
        raise RuntimeError("NL knockout forecasts changed release")
    for edition, selection, support in ((NL, parent, 40), (ctrl.EURO_ID, selected, 80)):
        base = Path("outputs/competition")/edition
        rows = read_rows(base/"state/forecasts.csv")
        manifest = read_rows(base/"audit/state_manifest.csv")
        if len(manifest) != 11 or (edition == ctrl.EURO_ID and
                (len(rows) != 192 or len({row["fixture_id"] for row in rows}) != 192)):
            raise RuntimeError(f"Incomplete scoring rehearsal in {edition}")
        for row in rows + manifest:
            if (row["model_release_id"] != selection["release_id"] or
                    row["release_manifest_sha256"] != selection["manifest_sha256"] or
                    row["release_selector_sha256"] != selection["row_sha256"] or
                    row["model_sha256"] != contract["model_sha256"] or
                    row["calibrator_sha256"] != contract["calibrator_sha256"]):
                raise RuntimeError(f"Wrong release lineage in {edition}")
        for row in rows:
            if (int(row["score_support_min"]) != 0 or int(row["score_support_max"]) != support or
                    int(row["score_cell_count"]) != (support + 1)**2 or
                    not 0 <= float(row["raw_tail_mass"]) <= 1e-10 or
                    row["calibration_gate_sha256"] != contract["calibration_gate_sha256"]):
                raise RuntimeError(f"Invalid grid or calibration in {edition}")
    outcomes = read_rows(ctrl.EURO_OUTPUT/"outcomes/outcomes_manifest.csv")
    for row in outcomes:
        parents = dict(zip(row["parent_paths"].split("|"), row["parent_sha256"].split("|")))
        if (row["model_release_id"] != selected["release_id"] or
                row["release_manifest_sha256"] != selected["manifest_sha256"] or
                row["release_selector_sha256"] != selected["row_sha256"] or
                row["model_sha256"] != contract["model_sha256"] or
                row["calibrator_sha256"] != contract["calibrator_sha256"]):
            raise RuntimeError("EURO outcomes have stale scoring lineage")
        if (Path(row["artifact_path"]).name in {"qualification_ledger.csv", "team_path_probabilities.csv",
                                                "simulation_metadata.csv"} and
                parents.get(path.as_posix()) != selected["manifest_sha256"]):
            raise RuntimeError("EURO outcomes refer to the wrong scoring manifest")
    print("Verified EURO G=80, NL G=40 and identical national model and calibration hashes", flush=True)


def check_completed_leg(public):
    """Test the serialized forecast gate on a private in-memory result transition."""
    data = ctrl.read_json(public/"euro-qualifying/payload.json")
    key = ctrl.EURO_ID+"-2051063"

    def leg(section):
        row, = (r for r in data["sections"][section]["rows"] if r["fixture_id"] == key)
        return row

    now = dt.datetime.fromisoformat(data["metadata"]["last_refresh_at_utc"].replace("Z", "+00:00"))
    data["metadata"]["lifecycle_state"] = "in_progress"
    kickoff = (now - dt.timedelta(hours=3)).strftime("%Y-%m-%dT%H:%M:%SZ")
    leg("fixtures").update(source_status="FINISHED", scheduled_at_utc=kickoff, confirmed_kickoff_at_utc=kickoff)
    leg("results").update(match_status="completed", source_status="FINISHED", home_goals=0, away_goals=3,
                          scheduled_at_utc=kickoff, confirmed_kickoff_at_utc=kickoff)
    forecast = leg("match_forecasts")
    forecast.update(forecast_status="unavailable", suppression_reason="status_ineligible",
                    p_home=None, p_draw=None, p_away=None, expected_home_goals=None, expected_away_goals=None)
    if ctrl.validate_euro_public(data, now)["available_matches"] != 191:
        raise RuntimeError("The completed leg changed the remaining forecast inventory")
    for field in ("p_home", "p_draw", "p_away", "forecast_status"):
        previous = forecast[field]
        forecast[field] = "available" if field == "forecast_status" else 0.5
        try:
            ctrl.validate_euro_public(data, now)
        except ctrl.RefreshError:
            pass
        else:
            raise RuntimeError(f"Finished match wrongly accepted {field}")
        finally:
            forecast[field] = previous
    print("Verified that a finished match cannot regain odds or available status", flush=True)


def exercise(project, browser):
    executable, _ = ctrl.discover_rscript(ROOT)
    git_dir = subprocess.check_output(["git", "-C", str(ROOT), "rev-parse", "--absolute-git-dir"], text=True).strip()
    env = dict(os.environ, GIT_DIR=git_dir, GIT_WORK_TREE=str(project), GIT_OPTIONAL_LOCKS="0")
    run = OfflineRun(project, dry_run=True)

    def invoke(phase, *args):
        run.command(phase, [executable, "--vanilla", *args], env=env)

    invoke("synthetic_nl", "-e", NL_INPUT)
    invoke("nl_state", "scripts/refresh_nations_league_state.R")
    invoke("nl_simulation", "scripts/build_nations_league_outcomes.R", "--edition-id", NL,
           "--simulations", "10000", "--workers", "2", "--seed", "15017", "--write",
           "--precision-report-dir", str(project/"precision"))
    invoke("nl_legs", "scripts/build_nl_official_leg_forecasts.R")
    run.inspection = ctrl.Run(project, dry_run=True)
    ctrl.refresh_euro_candidate(run, project, executable, env, run.inspection.id)
    if run.record.get("euro_review", {}).get("status") != "reviewed":
        raise RuntimeError("Synthetic inspection failed")
    receipt = run.record["euro_qualifying"]
    if receipt["status"] != "validated":
        raise RuntimeError(receipt)
    ctrl.validate_euro_trial(project, receipt)
    check_score_releases(project)
    public = project/ctrl.PUBLIC
    # CL facts only inside this disposable test. Nothing is pushed or installed.
    invoke("render", "scripts/stage_non_wc_dashboards.R", "--stage-root", str(project/"docs/test-stage"),
           "--cl-forecasts=disabled", "--publish")
    invoke("independent_validation", "scripts/validate_non_wc_publication.R", "--public-root", str(public))
    checks = ctrl.validate_payloads(public)["euro-qualifying"]
    if checks["available_matches"] != 192 or checks["qualification_teams"] != 54:
        raise RuntimeError(checks)
    check_completed_leg(public)
    if browser:
        subprocess.run(["node", str(ROOT/"tests/euro_active_dashboard_browser.cjs"),
                        str(public/"euro-qualifying")], cwd=project, check=True)
    print("Rehearsal passed", checks, flush=True)


if __name__ == "__main__":
    cli = argparse.ArgumentParser(description=__doc__)
    cli.add_argument("--run", action="store_true", required=True, help="run the full isolated test")
    cli.add_argument("--browser", action="store_true", help="also run the local Playwright suite")
    opts = cli.parse_args()
    with tempfile.TemporaryDirectory(prefix="xgelo-euro-test-") as directory:
        root = Path(directory).resolve()/"rehearsal"
        snapshot(root)
        synthetic_inputs(root)
        exercise(root, opts.browser)
