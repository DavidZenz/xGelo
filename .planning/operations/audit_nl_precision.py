#!/usr/bin/env python3
"""Independently audit recorded NL numeric events and Wilson intervals."""
import argparse
import csv
import datetime as dt
import hashlib
import io
import json
import math
from pathlib import Path
from statistics import NormalDist

parser = argparse.ArgumentParser(description=__doc__)
parser.add_argument("input", type=Path)
parser.add_argument("--count", type=int, required=True)
parser.add_argument("--output", type=Path, required=True)
options = parser.parse_args()
names = ["input_manifest.json", "benchmark_report.json",
         f"event_probabilities_{options.count}.csv", f"event_intervals_{options.count}.csv"]
raw = {name: (options.input / name).read_bytes() for name in names}
manifest, report = (json.loads(raw[name]) for name in names[:2])
events, intervals = (list(csv.DictReader(io.StringIO(raw[name].decode()))) for name in names[2:])
probabilities = {row["key"]: float(row["probability"]) for row in events}
assert len(probabilities) == len(events), "Duplicate event key"
assert len({row["key"] for row in intervals}) == len(intervals), "Duplicate interval key"
assert set(probabilities) == {row["key"] for row in intervals}, "Interval/event key mismatch"
assert all(math.isfinite(value) and 0 <= value <= 1 for value in probabilities.values())
run = report["runs"][str(options.count)]
assert len(events) == run["resolved_event_count"]
assert not run["unavailable_event_count"]
assert manifest["source_bundle_sha256"] == report["source_bundle_sha256"]
assert manifest["state_manifest_sha256"] == report["state_manifest_sha256"]
z = NormalDist().inv_cdf(0.975)
maximum_error = 0.0
for row in intervals:
    count, n = int(row["count"]), int(row["simulation_count"])
    assert n == options.count and 0 <= count <= n
    p = count / n
    denominator = 1 + z * z / n
    centre = (p + z * z / (2 * n)) / denominator
    half = z * math.sqrt(p * (1 - p) / n + z * z / (4 * n * n)) / denominator
    expected = [p, p, math.sqrt(p * (1 - p) / n), centre - half, centre + half]
    actual = [probabilities[row["key"]], float(row["estimate"]), float(row["mc_standard_error"]),
              float(row["mc_lower_95"]), float(row["mc_upper_95"])]
    maximum_error = max(maximum_error, *(abs(a - b) for a, b in zip(actual, expected)))
assert maximum_error < 1e-12, "Count/probability/standard-error/Wilson disagreement"
rank_team, rank_position = {}, {}
for key, value in probabilities.items():
    parts = key.split("::")
    if parts[0] == "projected_standings":
        assert len(parts) == 6 and parts[-1] == "probability"
        team_key, position_key = tuple(parts[1:4]), (parts[1], parts[2], parts[4])
        rank_team[team_key] = rank_team.get(team_key, 0) + value
        rank_position[position_key] = rank_position.get(position_key, 0) + value
assert rank_team and rank_position
assert max(abs(value - 1) for value in rank_team.values()) < 1e-12
assert max(abs(value - 1) for value in rank_position.values()) < 1e-12
expected_knockout = dict(p_quarter_final=8, p_semi_final=4, p_third_place=2, p_final=2, p_champion=1)
paths = {}
for key, value in probabilities.items():
    parts = key.split("::")
    if parts[0] == "team_path_probabilities":
        assert len(parts) == 4
        paths.setdefault(tuple(parts[1:3]), {})[parts[3]] = value
assert len(paths) == len(rank_team)
assert all(set(expected_knockout) <= set(path) for path in paths.values())
observed_knockout = {field: sum(path[field] for path in paths.values()) for field in expected_knockout}
assert all(abs(observed_knockout[field] - expected) < 1e-12 for field, expected in expected_knockout.items())
for path in paths.values():
    assert path["p_champion"] <= path["p_final"] + 1e-12
    assert path["p_final"] <= path["p_semi_final"] + 1e-12
    assert path["p_semi_final"] <= path["p_quarter_final"] + 1e-12
    assert abs(path["p_third_place"] + path["p_final"] - path["p_semi_final"]) < 1e-12
result = dict(observed_at_utc=dt.datetime.now(dt.timezone.utc).isoformat(), status="pass",
    simulation_count=options.count, numeric_events=len(events), interval_rows=len(intervals),
    maximum_numeric_error=maximum_error, team_rank_mass_checks=len(rank_team),
    group_rank_mass_checks=len(rank_position), source_bundle_sha256=manifest["source_bundle_sha256"],
    state_manifest_sha256=manifest["state_manifest_sha256"], production_claim=False,
    expected_knockout_participant_mass=expected_knockout, observed_knockout_participant_mass=observed_knockout,
    nested_team_paths=len(paths),
    scope="Recorded event bounds, counts, sampling intervals, group rank masses and knockout conservation/nesting only; no model or publication authority",
    input_sha256={name: hashlib.sha256(body).hexdigest() for name, body in raw.items()})
options.output.parent.mkdir(parents=True, exist_ok=True)
options.output.write_text(json.dumps(result, indent=2) + "\n")
print(json.dumps(result, indent=2))
