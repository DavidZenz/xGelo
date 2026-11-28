#!/usr/bin/env python3
"""Independent arithmetic audit of accepted NL results and published forecasts.

This checks the actual tables in Python, without importing production R helpers.
It does not certify model quality, current predictor freshness or release rights.
"""
import argparse
from collections import Counter, defaultdict
import csv
import datetime as dt
import hashlib
import io
import json
import math
from pathlib import Path

parser = argparse.ArgumentParser(description=__doc__)
parser.add_argument("--project", type=Path, default=Path(__file__).resolve().parents[2])
parser.add_argument("--output", type=Path, required=True)
args = parser.parse_args()
root = args.project.resolve()
paths = {
    "results": "data/competition/accepted/uefa_nations_league_2026_27/results.csv",
    "forecasts": "outputs/competition/uefa_nations_league_2026_27/state/forecasts.csv",
    "forecast_status": "outputs/competition/uefa_nations_league_2026_27/state/forecast_status.csv",
    "state_manifest": "outputs/competition/uefa_nations_league_2026_27/audit/state_manifest.csv",
    "payload": "docs/competitions/nations-league/payload.json",
}
raw = {key: (root / value).read_bytes() for key, value in paths.items()}
tables = {key: list(csv.DictReader(io.StringIO(value.decode("utf-8"))))
          for key, value in raw.items() if key != "payload"}
payload = json.loads(raw["payload"])
meta = payload["metadata"]
assert payload["edition_id"] == "uefa_nations_league_2026_27"


def instant(value):
    parsed = dt.datetime.fromisoformat(value.replace("Z", "+00:00"))
    assert parsed.tzinfo is not None
    return parsed


now = dt.datetime.now(dt.timezone.utc)
checked = instant(meta["last_refresh_at_utc"])
assert checked <= now + dt.timedelta(hours=1)
matches = tables["results"]
assert len({row["fixture_id"] for row in matches}) == len(matches)
matches_by_id = {row["fixture_id"]: row for row in matches}
expected, groups, settled, eligible = {}, defaultdict(set), set(), set()
fields = ("played", "wins", "draws", "losses", "goals_for", "goals_against", "goal_difference", "points")
for row in matches:
    group = row["group_id"]
    home, away = row["home_team_id"], row["away_team_id"]
    assert home and away and home != away
    for team in (home, away):
        key = (group, team)
        expected.setdefault(key, dict.fromkeys(fields, 0))
        groups[group].add(team)
    if row["counts_for_standings"].upper() == "TRUE":
        assert row["match_status"] == "completed"
        assert instant(row["scheduled_at_utc"]) < checked
        hg, ag = int(row["regulation_home_goals"]), int(row["regulation_away_goals"])
        assert hg >= 0 and ag >= 0
        settled.add(row["fixture_id"])
        for team, goals_for, goals_against in ((home, hg, ag), (away, ag, hg)):
            stats = expected[(group, team)]
            stats["played"] += 1
            stats["wins"] += int(goals_for > goals_against)
            stats["draws"] += int(goals_for == goals_against)
            stats["losses"] += int(goals_for < goals_against)
            stats["goals_for"] += goals_for
            stats["goals_against"] += goals_against
            stats["goal_difference"] += goals_for - goals_against
            stats["points"] += 3 * int(goals_for > goals_against) + int(goals_for == goals_against)
    elif (row["match_status"] == "scheduled" and row["kickoff_confirmed"].upper() == "TRUE"
          and instant(row["scheduled_at_utc"]) > now):
        eligible.add(row["fixture_id"])

standings = payload["current_standings"]
assert len({(str(row["group_id"]), row["team_id"]) for row in standings}) == len(standings)
assert {(str(row["group_id"]), row["team_id"]) for row in standings} == set(expected)
rank_sets = defaultdict(list)
for row in standings:
    key = (str(row["group_id"]), row["team_id"])
    for field in fields:
        assert row[field] == expected[key][field], (key, field, row[field], expected[key][field])
    assert row["state_cutoff_utc"] == meta["accepted_data_cutoff_utc"]
    rank_sets[key[0]].append(row["computed_rank"])
for group, ranks in rank_sets.items():
    assert sorted(ranks) == list(range(1, len(groups[group]) + 1))

forecasts = tables["forecasts"]
forecast_ids = {row["fixture_id"] for row in forecasts}
assert len(forecast_ids) == len(forecasts) and forecast_ids == eligible
assert not forecast_ids & settled
status_rows = tables["forecast_status"]
assert len({row["fixture_id"] for row in status_rows}) == len(status_rows)
assert {row["fixture_id"] for row in status_rows if row["forecast_status"] == "available"} == eligible
errors = []
for row in forecasts:
    assert row["model_release_id"] == meta["model_release_id"]
    assert row["release_manifest_sha256"] == meta["release_manifest_sha256"]
    match = matches_by_id[row["fixture_id"]]
    assert row["kickoff_utc"] == match["scheduled_at_utc"]
    cutoff, evidence = instant(row["feature_cutoff_utc"]), instant(row["latest_evidence_at_utc"])
    assert evidence <= checked and evidence < cutoff < instant(row["kickoff_utc"])
    for columns in (("p_home", "p_draw", "p_away"), ("p_home_raw", "p_draw_raw", "p_away_raw")):
        values = [float(row[column]) for column in columns]
        assert all(math.isfinite(value) and 0 <= value <= 1 for value in values)
        errors.append(abs(sum(values) - 1))
    for column in ("expected_home_goals", "expected_away_goals"):
        assert math.isfinite(float(row[column])) and float(row[column]) >= 0
assert max(errors, default=0) < 1e-12
out = dict(
    observed_at_utc=now.isoformat(), status="arithmetic_and_lifecycle_pass",
    scope="Eight current standings fields per team, rank permutations, unique future forecast coverage, raw/calibrated probability sums, accepted release identifiers and prior evidence. No tie-order, model-quality, predictor-freshness or production-authority certification.",
    batch_id=meta["batch_id"], source_checked_at_utc=meta["last_refresh_at_utc"],
    accepted_results=len(settled), future_confirmed_fixtures=len(eligible), match_forecasts=len(forecasts),
    standings_teams=len(standings), groups=len(groups), standings_statistic_checks=len(standings) * len(fields),
    maximum_probability_sum_error=max(errors, default=0),
    forecast_latest_evidence_times=dict(Counter(row["latest_evidence_at_utc"] for row in forecasts)),
    forecast_recorded_generation_times=dict(Counter(row["generated_at_utc"] for row in forecasts)),
    recorded_state_validation=dict(Counter(row["validation_status"] for row in tables["state_manifest"])),
    recorded_state_failure_reasons=dict(Counter(row["failure_reason"] for row in tables["state_manifest"])),
    production_readiness_claim=False,
    input_sha256={paths[key]: hashlib.sha256(value).hexdigest() for key, value in raw.items()},
)
args.output.parent.mkdir(parents=True, exist_ok=True)
args.output.write_text(json.dumps(out, indent=2) + "\n")
print(json.dumps(out, indent=2))
