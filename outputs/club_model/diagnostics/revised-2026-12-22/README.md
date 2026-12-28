# CL revised calibration evaluation · 22 December 2026

**Both runs passed all 24 required gates.** The [owner decision](../../../../data/club/production_protocol/review/calibration-revised-2026-12-22/owner_review.json) covers the method, four sources, 72 club identities and eight exact folds in the [sealed proposal](../../../../data/club/production_protocol/review/calibration-revised-2026-12-22/README.md). The proposal records the state before approval. The experiment leaves the production model, release selector and dashboard unchanged.

## Results

The Elo model beat the venue baseline on ranked probability score in all four chronological and all four held-out league folds. Lower values are better. The held-out Czech result was nearly tied, with a difference of −0.0000082. See [fold results](fold_metrics.csv), [paired bootstrap](bootstrap.csv) and [all gates](experimental_gates.csv).

| Measure | Observed | Required |
|---|---:|---:|
| Mean ranked probability score difference | −0.006838 | ≤ −0.003 |
| 95% paired interval upper bound | −0.003136 | < 0 |
| Chronological folds improved | 4/4 | ≥ 2/3 |
| Held-out league folds improved | 4/4 | ≥ 2/3 |
| Worst increase in ranked probability score | 0 | ≤ 0.015 |
| Mean relative Brier score change | −2.082% | ≤ 1% |
| Mean relative log loss change | −1.864% | ≤ 1% |
| Fixed-bin calibration error difference | +0.009657 | ≤ 0.010000 |

**The calibration margin was narrow.** Mean calibration error was 0.039055 for Elo and 0.029398 for venue. The excess of 0.9657 percentage points was 0.0343 points inside the permitted limit. Seven of the eight folds had higher calibration error for Elo. The largest increase was 3.12 points in the Dutch chronological fold. The registered gate compares the aggregate difference. No threshold or bin changed.

The [340 matches](../../../../data/club/production_protocol/review/calibration-revised-2026-12-22/assessment_index.csv) came from four domestic leagues. Each match appears once in each fold family. The 10,000 resamples use folds as required by policy. The two executions test reproducibility on the same fixtures. This evidence is limited for estimating calibration on Champions League matches. All 340 results are now used for evaluation and cannot serve as fresh evidence for a new candidate.

## Verification and release status

- A fresh rebuild matched the accepted historical, current roster and protocol inputs exactly. All 36 current CL clubs share connected historical data.
- Each fold ran in two separate R processes with independent tuning, fitting, calibration and prior selection. [All 16 model and fold combinations](selection.csv) selected their calibrated view. The eight pairs of [serialized outputs](reproducibility.csv) matched byte for byte before scoring. The [probability file](assessment_probabilities.csv) contains historical test predictions only.
- Both sets of fold scores, bootstrap results and gate decisions matched exactly. An independent Python replay read the pinned regulation results, recomputed scores and the interval using the registered R random draws, and checked all 24 decisions. The [audit](audit.json) records input and code hashes.
- Production still requires a release that carries the revised calibration into live inference, passes release validation and resolves through the club selector. The [live reader](../../../../R/club/live_predictions.R) requires a promoted Elo model. The current dashboard keeps forecasts unavailable.

## Reproduction

From the repository root, with the [pinned sources and licences](../../../../data/club/production_protocol/review/calibration-revised-2026-12-22/sources.csv) in the local cache, run `python3 -B scripts/verify_club_revised_results.py` to verify the evidence. To rebuild from an empty revised checkpoint directory, run `Rscript --vanilla scripts/fit_club_revised.R` followed by `Rscript --vanilla scripts/evaluate_club_revised.R`. Training refuses to overwrite an existing checkpoint directory. Neither command installs a release.
