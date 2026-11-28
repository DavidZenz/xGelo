#!/usr/bin/env python3
"""Independent arithmetic replay of actual NL-local Elo inputs, without R imports.

Checks causal inputs and persisted state. It does not authorize a model, certify
forecast accuracy, or substitute for the production source/release validators.
"""
import argparse
from collections import Counter, defaultdict
import csv
import datetime as dt
import hashlib
import json
import math
from pathlib import Path


def instant(value):
    parsed = dt.datetime.fromisoformat(value.replace("Z", "+00:00"))
    assert parsed.tzinfo is not None
    return parsed


def rows(root, path):
    with (root / path).open(newline="") as handle:
        return list(csv.DictReader(handle))


def truth(value):
    assert str(value).lower() in ("true", "false", "t", "f", "1", "0")
    return str(value).lower() in ("true", "t", "1")


def audit(root, reference=None):
    edition = Path("outputs/competition/uefa_nations_league_2026_27")
    provenance_path = edition / "forecast_inputs/elo_provenance.json"
    ratings_path = edition / "forecast_inputs/elo_ratings.csv"
    provenance = json.loads((root / provenance_path).read_text())
    assert provenance["schema_version"] == "nl-local-elo-v1"
    parent_paths = {
        "ratings_sha256": ratings_path,
        "seed_sha256": Path("data/processed/elo_ratings.csv"),
        "results_sha256": Path("data/competition/accepted/uefa_nations_league_2026_27/results.csv"),
        "team_identity_sha256": Path("data/competition/registries/team_identity.csv"),
        "policy_sha256": Path("R/elo/runner_optimized.R"),
    }
    for key, path in parent_paths.items():
        assert hashlib.sha256((root / path).read_bytes()).hexdigest() == provenance[key], key
    results = rows(root, parent_paths["results_sha256"])
    assert len({row["fixture_id"] for row in results}) == len(results)
    team_ids = {row[side] for row in results for side in ("home_team_id", "away_team_id")}
    identities = rows(root, parent_paths["team_identity_sha256"])
    names = {row["team_id"]: row["canonical_name"] for row in identities if row["team_id"] in team_ids}
    assert set(names) == team_ids and len(set(names.values())) == len(team_ids)
    cutoff = instant(provenance["as_of_utc"])
    base = min(instant(row["scheduled_at_utc"]).date() for row in results)
    assert instant(provenance["base_cutoff_utc"]) == dt.datetime.combine(base, dt.time(), dt.timezone.utc)
    history = defaultdict(list)
    for index, row in enumerate(rows(root, parent_paths["seed_sha256"])):
        day = dt.date.fromisoformat(row["date"])
        if truth(row["is_post_match"]) and day < base:
            history[row["team"]].append((day, index, row))
    expected, state, used = {}, {}, Counter()
    for team, name in names.items():
        past = sorted(history[name])
        assert past, (team, "missing seed")
        day, _, last = past[-1]
        counts = Counter(item[0].year for item in past)
        years = sorted(counts)
        evidence = dt.datetime.combine(day, dt.time(), dt.timezone.utc)
        value = float(last["rating"])
        assert math.isfinite(value)
        state[team] = dict(rating=value, day=day, evidence=evidence,
                           current=counts[years[-1]], previous=counts[years[-2]] if len(years) > 1 else 0)
        expected[(team, last["match_id"])] = (value, evidence, "pre_edition_seed")
    batches = defaultdict(list)
    completed = []
    for row in results:
        counted = truth(row["counts_for_form"])
        assert not counted or row["match_status"] == "completed"
        if not counted:
            continue
        kickoff = instant(row["scheduled_at_utc"])
        evidence = instant(row["evidence_completed_at_utc"])
        assert instant(provenance["base_cutoff_utc"]) < evidence <= cutoff and kickoff <= evidence
        completed.append(row)
        batches[kickoff].append(row)
    for kickoff, batch in sorted(batches.items()):
        batch.sort(key=lambda row: row["fixture_id"])
        participants = [row[side] for row in batch for side in ("home_team_id", "away_team_id")]
        assert len(participants) == len(set(participants))
        before = {team: dict(state[team]) for team in participants}
        for row in batch:
            home, away = row["home_team_id"], row["away_team_id"]
            h, a = before[home], before[away]
            assert h["evidence"] < kickoff and a["evidence"] < kickoff
            hg, ag = float(row["final_home_goals"]), float(row["final_away_goals"])
            assert hg.is_integer() and ag.is_integer() and min(hg, ag) >= 0
            day = kickoff.date()
            hr = h["rating"] * math.pow(0.995, (day - h["day"]).days / 365)
            ar = a["rating"] * math.pow(0.995, (day - a["day"]).days / 365)
            # Exact existing frozen elo_update policy, including its is_home seam.
            neutral = truth(row["neutral"]) if row.get("neutral") else False
            adjusted_home, adjusted_away = (hr, ar + 60) if neutral else (hr + 60, ar)
            expected_home = 1 / (1 + math.pow(10, (adjusted_away - adjusted_home) / 400))
            actual = 1 if hg > ag else 0.5 if hg == ag else 0
            kh = 20 if h["current"] + h["previous"] >= 15 else 40
            ka = 20 if a["current"] + a["previous"] >= 15 else 40
            values = {home: hr + kh * (actual - expected_home),
                      away: ar + ka * ((1 - actual) - (1 - expected_home))}
            evidence = instant(row["evidence_completed_at_utc"])
            for team in (home, away):
                current = dict(before[team])
                if current["day"].year != day.year:
                    current["previous"], current["current"] = current["current"], 1
                else:
                    current["current"] += 1
                current.update(rating=values[team], day=day, evidence=evidence)
                state[team] = current
                used[team] += 1
                key = (team, row["fixture_id"])
                assert key not in expected
                expected[key] = (values[team], evidence, "accepted_nl_result")
    ratings = rows(root, ratings_path)
    assert len(ratings) == len(expected) == len(team_ids) + 2 * len(completed)
    seen, errors, ratings_by_team = set(), [], defaultdict(list)
    for row in ratings:
        key = row["team_id"], row["match_id"]
        assert key not in seen
        seen.add(key)
        value, evidence, kind = expected[key]
        observed = float(row["rating"])
        assert math.isfinite(observed)
        errors.append(abs(observed - value))
        assert instant(row["evidence_at_utc"]) == evidence and row["source_kind"] == kind
        ratings_by_team[row["team_id"]].append(row)
    assert seen == set(expected) and max(errors, default=0) < 1e-9
    manifest = rows(root, edition / "audit/state_manifest.csv")
    assert len(manifest) == 11 and {row["validation_status"] for row in manifest} == {"valid"}
    provenance_hash = hashlib.sha256((root / provenance_path).read_bytes()).hexdigest()
    for row in manifest:
        assert row["elo_input_sha256"] == provenance["ratings_sha256"]
        assert row["elo_input_provenance_sha256"] == provenance_hash
        assert row["source_bundle_sha256"] == provenance["source_bundle_sha256"]
        assert cutoff <= instant(row["generated_at_utc"]) <= dt.datetime.now(dt.timezone.utc) + dt.timedelta(minutes=5)
    generated = {row["generated_at_utc"] for row in manifest}
    assert len(generated) == 1
    forecasts = rows(root, edition / "state/forecasts.csv")
    forecasts_by_id = {row["fixture_id"]: row for row in forecasts}
    assert len(forecasts_by_id) == len(forecasts)
    future = {row["fixture_id"]: row for row in results if row["match_status"] == "scheduled" and instant(row["scheduled_at_utc"]) > cutoff}
    assert set(forecasts_by_id) == set(future)
    latest = Counter()
    for fixture_id, forecast in forecasts_by_id.items():
        fixture = future[fixture_id]
        feature_cutoff = instant(forecast["feature_cutoff_utc"])
        assert feature_cutoff < instant(fixture["scheduled_at_utc"])
        selected = []
        for side in ("home_team_id", "away_team_id"):
            candidates = [row for row in ratings_by_team[fixture[side]]
                          if instant(row["evidence_at_utc"]) < feature_cutoff
                          and (row["evidence_precision"] != "date" or dt.date.fromisoformat(row["date"]) < feature_cutoff.date())]
            selected.append(max(instant(row["evidence_at_utc"]) for row in candidates))
        assert instant(forecast["latest_evidence_at_utc"]) == max(selected)
        assert forecast["generated_at_utc"] in generated
        latest[forecast["latest_evidence_at_utc"]] += 1
        for columns in (("p_home", "p_draw", "p_away"), ("p_home_raw", "p_draw_raw", "p_away_raw")):
            probabilities = [float(forecast[key]) for key in columns]
            assert all(math.isfinite(value) and 0 <= value <= 1 for value in probabilities)
            assert abs(sum(probabilities) - 1) < 1e-12
    result = dict(status="independent_local_elo_and_forecast_input_checks_pass", teams=len(team_ids),
                  completed_results=len(completed), rating_rows=len(ratings), forecast_count=len(forecasts),
                  maximum_replayed_rating_error=max(errors, default=0),
                  consumed_team_results=dict(sorted(used.items())), source_as_of_utc=provenance["as_of_utc"],
                  actual_state_generated_at_utc=next(iter(generated)),
                  per_fixture_latest_evidence_times=dict(latest),
                  input_sha256={str(path): hashlib.sha256((root / path).read_bytes()).hexdigest() for path in [*parent_paths.values(), provenance_path]},
                  production_readiness_claim=False,
                  scope="Independent Python rating arithmetic, physical input hashes, causal evidence and state/forecast coverage; no model-quality, tournament or public-release certification")
    if reference:
        old = {row["fixture_id"]: row for row in rows(reference, edition / "state/forecasts.csv")}
        assert set(old) == set(forecasts_by_id)
        columns = ("p_home", "p_draw", "p_away", "expected_home_goals", "expected_away_goals")
        result["reference_forecast_differences"] = {
            "changed_forecasts": sum(any(abs(float(row[key]) - float(old[fixture_id][key])) > 1e-12 for key in columns)
                                     for fixture_id, row in forecasts_by_id.items()),
            "max_absolute_change": {key: max(abs(float(row[key]) - float(old[fixture_id][key])) for fixture_id, row in forecasts_by_id.items()) for key in columns},
        }
    return result


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--project", type=Path, required=True)
    parser.add_argument("--reference", type=Path)
    parser.add_argument("--output", type=Path, required=True)
    args = parser.parse_args()
    result = audit(args.project.resolve(), args.reference.resolve() if args.reference else None)
    result["observed_at_utc"] = dt.datetime.now(dt.timezone.utc).isoformat()
    args.output.parent.mkdir(parents=True, exist_ok=True)
    args.output.write_text(json.dumps(result, indent=2) + "\n")
    print(json.dumps({key: value for key, value in result.items() if key not in ("consumed_team_results", "input_sha256")}, indent=2))
