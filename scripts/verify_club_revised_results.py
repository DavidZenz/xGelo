"""Independent replay of the revised CL assessment using pinned regulation scores."""
import hashlib
import json
import operator
import re
import shutil
import subprocess
from collections import Counter, defaultdict
from pathlib import Path

from verify_club_forward_results import read, require, score, mean
from verify_club_revised_folds import verify

REVIEW = Path("data/club/production_protocol/review/calibration-revised-2026-12-22")
OUTPUT = Path("outputs/club_model/diagnostics/revised-2026-12-22")
RAW = Path("data/club/local_raw/revised-2026-12-22")
MODELS = ("candidate", "incumbent")


def outcomes():
    clubs = {r["proposed_club_id"]: r for r in read(REVIEW / "identities.csv")}
    index = read(REVIEW / "assessment_index.csv")
    result = {}
    files = {"england": "pl.json", "germany": "bl1.json", "netherlands": "ere.json",
             "czech-republic": "2026-27_cz1.txt"}
    for pin in read(REVIEW / "sources.csv"):
        comp = pin["competition"]
        data = (RAW / files[comp]).read_bytes()
        require(hashlib.sha256(data).hexdigest() == pin["source_sha256"], comp)
        if comp == "czech-republic":
            lines = data.decode("utf-8").splitlines()
        else:
            games = {str(g["matchID"]): g for g in json.loads(data)}
        for fixture in (r for r in index if r["competition_id"] == comp):
            key, source = fixture["match_id"], fixture["source_match_id"]
            pair = [clubs[fixture[k+"_club_id"]] for k in ("home", "away")]
            require(key not in result and fixture["source_sha256"] == pin["source_sha256"], key)
            if comp == "czech-republic":
                line = lines[int(source.removeprefix("line_")) - 1]
                require(line.index(pair[0]["source_name"]) < line.index(pair[1]["source_name"]), key)
                matches = re.findall(r"(?<!\S)(\d+)-(\d+)(?!\S)", line)
                require(len(matches) == 1, key)
                home, away = map(int, matches[0])
            else:
                g = games[source]
                require(g["matchIsFinished"] is True and g["matchDateTimeUTC"] == fixture["kickoff_utc"]
                        and [str(g[t]["teamId"]) for t in ("team1", "team2")] ==
                        [c["source_id"] for c in pair], key)
                final, = [r for r in g["matchResults"] if r["resultTypeKind"] == "After90Minutes"]
                home, away = final["pointsTeam1"], final["pointsTeam2"]
            require(all(type(g) is int and g >= 0 for g in (home, away)), key)
            result[key] = 0 if home > away else 1 if home == away else 2
    require(len(result) == 340, "assessment coverage")
    return result


def bootstrap(deltas, seed):
    # Reuse R's registered RNG, independently generate the index matrix and
    # compute the type-8 bounds using Python order statistics.
    program = """
    set.seed(as.integer(commandArgs(TRUE)[1]),kind="L'Ecuyer-CMRG")
    cat(sample.int(8L, 80000L, replace=TRUE))
    """
    rscript = shutil.which("Rscript") or "/opt/homebrew/opt/r/bin/Rscript"
    raw = subprocess.check_output([rscript, "--vanilla", "-e", program, str(seed)], text=True)
    draws = [deltas[int(i)-1] for i in raw.split()]
    require(len(draws) == 80000, "bootstrap size")
    means = sorted(mean(draws[i:i+8]) for i in range(0, len(draws), 8))
    def quantile(p):
        h = (len(means) + 1/3)*p + 1/3
        k = int(h)
        return means[k-1] + (h-k)*(means[k]-means[k-1])

    return quantile(.025), quantile(.975)


def main():
    verify()
    audit = json.loads((OUTPUT / "audit.json").read_text())
    require(audit["runs"] == 2 and audit["release_authorized"] is False, "scope")
    require(audit["bootstrap_seed"] == 1903003, "approved seed")
    for field, path in (("runner", Path("scripts/fit_club_revised.R")),
                        ("scorer", Path("scripts/evaluate_club_revised.R")),
                        ("verifier", Path(__file__)),
                        ("inventory", REVIEW / "review_manifest.csv"),
                        ("review", REVIEW / "owner_review.json")):
        require(hashlib.sha256(path.read_bytes()).hexdigest() == audit["code"][field], field)
    repeat = read(OUTPUT / "reproducibility.csv")
    require(len(repeat) == 8 and [r["fold_id"] for r in repeat] == list(audit["fold_hashes"]),
            "reproducibility inventory")
    cache = Path("outputs/club_model/production/checkpoints/revised-2026-12-22")
    for i, record in enumerate(repeat, 1):
        require(record["execution_sha256"] == audit["fold_hashes"][record["fold_id"]] and
                record["run_a_rds_sha256"] == record["run_b_rds_sha256"], record["fold_id"])
        if cache.exists():
            for tag in "AB":
                digest = hashlib.sha256((cache / f"{tag}{i:02}.rds").read_bytes()).hexdigest()
                require(digest == record["run_a_rds_sha256"], record["fold_id"])
    labels = outcomes()
    index = read(REVIEW / "assessment_index.csv")
    registry = read(REVIEW / "fold_registry.csv")
    predictions = defaultdict(dict)
    for row in read(OUTPUT / "assessment_probabilities.csv"):
        pair = row["fold_id"], row["model"]
        key = row["fixture_id"]
        require(key not in predictions[pair], pair)
        predictions[pair][key] = [float(row[k]) for k in ("p_home", "p_draw", "p_away")]
    summaries = read(OUTPUT / "fold_metrics.csv")
    require(len(registry) == len(summaries) == 8 and len(predictions) == 16, "fold count")
    losses = []
    for f, summary in zip(registry, summaries):
        name = f["fold_id"]
        expected = {r["match_id"] for r in index if r["competition_id"] == f["assessment_competition_id"]}
        require(name == summary["fold_id"] and len(expected) == int(f["assessment"]) ==
                int(summary["fixture_count"]) and f["fold_family"] == summary["fold_family"], name)
        scores = []
        for model in MODELS:
            values = predictions[name, model]
            require(set(values) == expected, name)
            scores.append(score(values, labels))
            for metric, value in scores[-1].items():
                require(abs(float(summary[model+"_"+metric])-value) < 1e-11, (name, model, metric))
        require(abs(scores[0]["rps"]-scores[1]["rps"]-float(summary["rps_delta"])) < 1e-11, name)
        losses.append((f["fold_family"], *scores))
    require(Counter(f for f, _, _ in losses) ==
            {"rolling_origin_league_season": 4, "heldout_league_transport": 4}, "family weights")
    deltas = [a["rps"]-b["rps"] for _, a, b in losses]
    lower, upper = bootstrap(deltas, audit["bootstrap_seed"])
    interval, = read(OUTPUT / "bootstrap.csv")
    require(interval["resampling_unit"] == "fold" and int(interval["quantile_type"]) == 8
            and int(interval["replicates"]) == 10000 and int(interval["seed"]) == audit["bootstrap_seed"]
            and abs(float(interval["estimate"])-mean(deltas)) < 1e-11
            and abs(float(interval["lower"])-lower) < 1e-11
            and abs(float(interval["upper"])-upper) < 1e-11, "paired interval")
    values = [mean(deltas), upper]
    for family in ("rolling_origin_league_season", "heldout_league_transport"):
        values.append(mean(a["rps"] < b["rps"] for f, a, b in losses if f == family))
    values.append(max(0, max(deltas)))
    for metric in ("brier", "log_loss"):
        values.append(mean(a[metric]/b[metric]-1 for _, a, b in losses))
    values.append(mean(a["calibration_error"]-b["calibration_error"] for _, a, b in losses))
    gates = read(OUTPUT / "experimental_gates.csv")
    policy = read(Path("data/club/model_protocol/gate_registry.csv"))
    require(len(gates) == len(policy) == 24, "gate registry")
    ops = {"<=": operator.le, "<": operator.lt, ">=": operator.ge, "==": operator.eq}
    for i, (row, gate) in enumerate(zip(gates, policy)):
        key = gate["gate_id"]
        require(key == row["gate_id"] and row["required"] == row["applicable"] == "TRUE" and
                row["operator"] == gate["operator"] and
                abs(float(row["threshold"])-float(gate["threshold"])) < 1e-12, key)
        # Coverage and integrity are checked in the R runner. Check every
        # published comparator against the original registry here.
        actual = float(row["value"])
        if i < 8:
            require(abs(values[i]-actual) < 1e-11, key)
        passed = ops[gate["operator"]](actual, float(gate["threshold"]))
        require(passed == (row["passed"] == "TRUE"), key)
    failed = audit["failed"]
    require(([failed] if isinstance(failed, str) else failed) ==
            [row["gate_id"] for row in gates if row["passed"] == "FALSE"], "failure inventory")
    print("Verified 340 regulation results, 16 model/fold outputs, 8 statistical metrics and 24 gate decisions.")


if __name__ == "__main__":
    main()
