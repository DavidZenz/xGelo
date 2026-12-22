"""Independent membership and chronology replay for the second CL proposal."""
import csv
from pathlib import Path
from prepare_club_revised_sources import BASE as base, OLD, openliga, SOURCES, czech
from verify_club_forward_folds import csv_rows, check, digest, history_path


def verify():
    csv.field_size_limit(2_000_000)
    if (base / "review_manifest.csv").exists():
        for item in csv_rows(base / "review_manifest.csv"):
            artifact = Path(item["artifact_path"])
            check(digest(artifact) == item["sha256"] and artifact.stat().st_size == int(item["bytes"]), artifact)
    check(digest(history_path) == "346341256c5d5dbe5ccfe85e3173d1fc5e65b832424ad752015a6954e9914d7d", "history")
    history = []
    for row in csv_rows(history_path):
        if row["counts_for_model"] == "TRUE":
            day = row["kickoff_utc"] or row["event_date"] + "T00:00:00Z"
            available = max(day, row["completion_not_before_utc"], row["evidence_available_at_utc"])
            history.append((day, available, row["competition_id"], row["match_id"]))
    history.sort()
    old = csv_rows(OLD / "forward_fixtures.csv")
    cache = Path("data/club/local_raw/revised-2026-12-22")
    pins = csv_rows(base / "sources.csv")
    check(len(pins) == 4, "source count")
    for pin in pins:
        filename = "LICENSE.md" if pin["licence"] == "CC0-1.0" else "licence.html"
        check(digest(cache / filename) == pin["licence_sha256"], "licence evidence")
    forward = csv_rows(base / "assessment_index.csv")
    pairs = {(r["home_club_id"], r["away_club_id"]) for r in forward}
    check(len(forward) == len(pairs) == len({r["match_id"] for r in forward}) == 340, "coverage")
    check(not pairs.intersection((r["home_id"], r["away_id"]) for r in old), "prior overlap")
    check(min(r["event_date"] for r in forward) >= "2026-07-31" > history[-1][0][:10], "cutoff")
    rows, teams = czech()
    check(rows[:8] == csv_rows(base / "excluded_early.csv"), "early exclusions")
    rows = rows[8:]
    for key in SOURCES:
        selected, roster, _ = openliga(key, old)
        rows.extend(selected)
        teams.extend(roster)
    for pin in pins:
        keep = [r for r in rows if r["competition_id"] == pin["competition"]]
        check(len(keep) == int(pin["selected"]) and
              all(r["source_sha256"] == pin["source_sha256"] for r in keep), "source pin")

    def as_text(record):
        return {key: str(value) for key, value in record.items()}
    check([as_text(r) for r in sorted(rows, key=lambda x: x["match_id"])] == forward, "source replay")
    check([as_text(r) for r in teams] == csv_rows(base / "identities.csv"), "identities")
    registry = csv_rows(base / "fold_registry.csv")
    roles = csv_rows(base / "role_inventory.csv.gz")
    inventory = {(r["fold_id"], r["role"]): r for r in roles}
    check(len(registry) == 8 and len(inventory) == len(roles) == 32, "role counts")
    expected = {(f["competition_id"], fam) for f in forward for fam in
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
    print("Verified 8 folds in 4 pairs, 32 role sets and 340 fresh assessments.")


if __name__ == "__main__":
    verify()
