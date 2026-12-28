"""Replay the private assessment from pinned text lines and score-free forecasts."""
import csv
import hashlib
import json
import math
import operator
import re
import shutil
import statistics
import subprocess
from collections import Counter, defaultdict
from pathlib import Path

REVIEW = Path("data/club/production_protocol/review/calibration-2026-12-22")
OUTPUT = Path("outputs/club_model/diagnostics/forward-2026-12-22")
RAW = Path("data/club/local_raw/forward-2026-12-22")
MODELS = ("candidate", "incumbent")
mean = statistics.fmean


def require(ok, label):
    if not ok:
        raise ValueError(f"Independent replay failed for {label}")


def read(path):
    with path.open(encoding="utf-8", newline="") as stream:
        return list(csv.DictReader(stream))


def outcomes():
    sources = {}
    for pin in read(REVIEW / "forward_sources.csv"):
        if pin["status"] == "excluded_incomplete_parse":
            continue
        data = (RAW / (pin["sha256"] + ".txt")).read_bytes()
        require(hashlib.sha256(data).hexdigest() == pin["sha256"], pin["competition"])
        sources[pin["sha256"]] = data.decode("utf-8").splitlines()
    result = {}
    for fixture in read(REVIEW / "forward_fixtures.csv"):
        line_id = fixture["source_match_id"]
        key = f'forward_{fixture["competition"]}_{line_id}'
        line = sources[fixture["source_sha256"]][int(line_id.removeprefix("line_")) - 1]
        require(key not in result and line.index(fixture["home_name"]) <
                line.index(fixture["away_name"]), key)
        # Standalone final score only. Half-time scores are parenthesized.
        matches = re.findall(r"(?<!\S)(\d+)-(\d+)(?!\S)", line)
        require(len(matches) == 1, key)
        home, away = map(int, matches[0])
        result[key] = 0 if home > away else 1 if home == away else 2
    require(len(sources) == 10 and len(result) == 498, "assessment coverage")
    return result


def score(rows, labels):
    bins = defaultdict(list)
    rps, brier, loss = [], [], []
    for key, p in rows.items():
        y = labels[key]
        require(all(0 <= v <= 1 for v in p) and abs(sum(p) - 1) < 1e-10, key)
        residual = [v - int(j == y) for j, v in enumerate(p)]
        rps.append((residual[0] ** 2 + residual[2] ** 2) / 2)
        brier.append(sum(x*x for x in residual))
        loss.append(-math.log(max(p[y], 1e-15)))
        for j, v in enumerate(p):
            bins[j, min(9, int(v*10))].append(residual[j])
    ece = sum(abs(math.fsum(xs)) for xs in bins.values()) / (3*len(rows))
    return dict(rps=mean(rps), brier=mean(brier), log_loss=mean(loss), calibration_error=ece)


def bootstrap(deltas, seed):
    # Reuse R's registered RNG, independently generate the index matrix and
    # compute the type-8 upper quantile using Python order statistics.
    program = """
    set.seed(as.integer(commandArgs(TRUE)[1]),kind="L'Ecuyer-CMRG")
    cat(sample.int(20L, 200000L, replace=TRUE))
    """
    rscript = shutil.which("Rscript") or "/opt/homebrew/opt/r/bin/Rscript"
    raw = subprocess.check_output([rscript, "--vanilla", "-e", program, str(seed)], text=True)
    draws = [deltas[int(i)-1] for i in raw.split()]
    require(len(draws) == 200000, "bootstrap size")
    means = sorted(mean(draws[i:i+20]) for i in range(0, len(draws), 20))
    h = (len(means) + 1/3)*.975 + 1/3
    k = int(h)
    return means[k-1] + (h-k)*(means[k]-means[k-1])


def main():
    audit = json.loads((OUTPUT / "audit.json").read_text())
    require(audit["runs"] == 2 and audit["release_authorized"] is False, "scope")
    require(audit["bootstrap_seed"] == 1903003, "approved seed")
    for field, path in (("runner", Path("scripts/club_forward_experiment.R")),
                        ("inventory", REVIEW / "forward/review_manifest.csv"),
                        ("review", REVIEW / "forward/owner_review.json")):
        require(hashlib.sha256(path.read_bytes()).hexdigest() == audit["code"][field], field)
    repeat = read(OUTPUT / "reproducibility.csv")
    require(len(repeat) == 20 and [r["fold_id"] for r in repeat] == list(audit["fold_hashes"]),
            "reproducibility inventory")
    cache = Path("outputs/club_model/production/checkpoints/forward-2026-12-22")
    for i, record in enumerate(repeat, 1):
        require(record["execution_sha256"] == audit["fold_hashes"][record["fold_id"]] and
                record["run_a_rds_sha256"] == record["run_b_rds_sha256"], record["fold_id"])
        if cache.exists():
            for tag in "AB":
                digest = hashlib.sha256((cache / f"{tag}{i:02}.rds").read_bytes()).hexdigest()
                require(digest == record["run_a_rds_sha256"], record["fold_id"])
    labels = outcomes()
    index = read(REVIEW / "forward/assessment_index.csv")
    registry = read(REVIEW / "forward/fold_registry.csv")
    predictions = defaultdict(dict)
    for row in read(OUTPUT / "assessment_probabilities.csv"):
        pair = row["fold_id"], row["model"]
        key = row["fixture_id"]
        require(key not in predictions[pair], pair)
        predictions[pair][key] = [float(row[k]) for k in ("p_home", "p_draw", "p_away")]
    summaries = read(OUTPUT / "fold_metrics.csv")
    require(len(registry) == len(summaries) == 20 and len(predictions) == 40, "fold count")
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
            {"rolling_origin_league_season": 10, "heldout_league_transport": 10}, "family weights")
    deltas = [a["rps"]-b["rps"] for _, a, b in losses]
    values = [mean(deltas), bootstrap(deltas, audit["bootstrap_seed"])]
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
        require(key == row["gate_id"] and row["required"] == "TRUE" and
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
    print("Verified 498 score lines, 40 model/fold outputs, 8 statistical metrics and 24 gate decisions.")


if __name__ == "__main__":
    main()
