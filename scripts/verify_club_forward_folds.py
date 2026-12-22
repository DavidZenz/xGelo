"""Independent, read-only replay of forward role assignments. No score columns used."""
import csv
import gzip
import hashlib
import json
from pathlib import Path

parent = Path("data/club/production_protocol/review/calibration-2026-12-22")
base = parent / "forward"
history_path = Path("data/club/history_generations") / json.loads(
    Path("data/club/history_current.json").read_text())["accepted_generation_id"] / "accepted/matches.csv"


def check(ok, context):
    if not ok:
        raise ValueError(f"Forward inventory mismatch: {context}")


def csv_rows(path):
    opener = gzip.open if path.suffix == ".gz" else open
    with opener(path, "rt", encoding="utf-8", newline="") as stream:
        return list(csv.DictReader(stream))


def digest(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()


def verify():
    csv.field_size_limit(2_000_000)
    check(digest(parent / "review_manifest.csv") ==
          "bf72344ec74bb02ff8d51d4eff250520db38365df886546f3ed2edfa537fc041", "proposal")
    for item in csv_rows(parent / "review_manifest.csv"):
        check(digest(Path(item["artifact_path"])) == item["sha256"], item["artifact_path"])
    check(digest(history_path) ==
          "346341256c5d5dbe5ccfe85e3173d1fc5e65b832424ad752015a6954e9914d7d", "history")
    history = []
    for row in csv_rows(history_path):
        if row["counts_for_model"] == "TRUE":
            day = row["kickoff_utc"] or row["event_date"] + "T00:00:00Z"
            available = max(day, row["completion_not_before_utc"], row["evidence_available_at_utc"])
            history.append((day, available, row["competition_id"], row["match_id"]))
    history.sort()
    fixtures = csv_rows(parent / "forward_fixtures.csv")
    forward = csv_rows(base / "assessment_index.csv")
    by_id = {row["match_id"]: row for row in forward}
    check(len(fixtures) == len(forward) == len(by_id) == 498, "assessment coverage")
    for f in fixtures:
        row = by_id[f'forward_{f["competition"]}_{f["source_match_id"]}']
        for field in ("event_date", "source_match_id", "source_sha256"):
            check(f[field] == row[field], field)
        check((row["home_club_id"], row["away_club_id"], row["competition_id"]) ==
              (f["home_id"], f["away_id"], f["competition"]), row["match_id"])
    check(not set(by_id).intersection(r[3] for r in history), "historic overlap")
    registry = csv_rows(base / "fold_registry.csv")
    roles = csv_rows(base / "role_inventory.csv.gz")
    inventory = {(r["fold_id"], r["role"]): r for r in roles}
    check(len(registry) == 20 and len(inventory) == len(roles) == 80, "role counts")
    expected = {(f["competition"], fam) for f in fixtures for fam in
                ("rolling_origin_league_season", "heldout_league_transport")}
    for fold in registry:
        comp = fold["assessment_competition_id"]
        expected.remove((comp, fold["fold_family"]))
        excluded = comp if fold["fold_family"] == "heldout_league_transport" else ""
        assessment = [r for r in forward if r["competition_id"] == comp]
        outer = min(r["event_date"] for r in assessment) + "T00:00:00Z"
        check(fold["assessment_start_utc"] == outer and
              fold["held_out_competition_id"] == excluded, comp)
        prior = [r for r in history if r[1] < outer and r[2] != excluded]
        preferred = prior[-max(240, (len(prior) + 4) // 5)][0]
        cutoff = next(day for day in sorted({r[0] for r in prior if r[0] >= preferred})
                      if sum(r[1] < day for r in prior) >= 600)
        cal = [r for r in prior if r[0] >= cutoff]
        middle = cal[len(cal) // 2 - 1][0]
        selection = [r for r in cal if r[0] > middle]
        start = selection[0][0]
        check(len(cal) >= 240 and len(selection) >= 60 and
              fold["training_cutoff_exclusive"] == cutoff and fold["selection_start"] == start, comp)
        targets = dict(fit=[r[3] for r in prior if r[1] < cutoff],
                       temperature=[r[3] for r in cal if r[1] < start],
                       selection=[r[3] for r in selection],
                       assessment=[r["match_id"] for r in assessment])
        check(len(targets["temperature"]) >= 60, comp)
        for role, ids in targets.items():
            row = inventory[fold["fold_id"], role]
            check(int(fold[role]) == int(row["fixture_count"]) == len(set(ids)) and
                  row["fixture_ids"].split("|") == sorted(ids), (comp, role))
    check(not expected, "missing folds")
    print("Verified 20 folds, 80 exact roles, 498 unique assessments, 10 paired leagues.")


if __name__ == "__main__":
    verify()
