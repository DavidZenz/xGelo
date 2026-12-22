# CL forward evaluation · 22 December 2026

**Do not promote.** The Elo challenger passed 23 of the 24 frozen gates. The live selector remains on the venue baseline. Match forecasts and tournament simulations remain disabled.

## What failed

The mean ten-bin calibration error was 0.075277 for Elo and 0.042991 for venue. The difference of **0.032286** exceeds the 0.010000 limit. Both families exceeded that limit when summarized separately. The chronological gap was 0.048139 and the held-out-league gap was 0.016433. These family summaries are descriptive. The decision uses the unadjusted equal-family comparison.

| Measure | Observed | Required |
|---|---:|---:|
| Ranked probability score difference | −0.017891 | ≤ −0.003 |
| Paired bootstrap upper bound | −0.011962 | < 0 |
| Chronological folds won | 10/10 | ≥ 2/3 |
| Held-out leagues won | 9/10 | ≥ 2/3 |
| Worst fold regression | 0.000626 | ≤ 0.015 |
| Brier score change | −5.56% | ≤ 1% |
| Log loss change | −4.59% | ≤ 1% |
| Calibration difference | **0.032286** | **≤ 0.010** |

The 16 remaining coverage and integrity checks passed, including connectivity of all 36 current clubs. The [full gate table](experimental_gates.csv) contains all comparisons. [Fold scores](fold_metrics.csv) and [bootstrap estimates](bootstrap.csv) use the existing fold weights and 10,000 resamples.

## Scope and reproducibility

The [exact approved inventory](../../../../data/club/production_protocol/review/calibration-2026-12-22/forward/README.md) contains 498 unique domestic results in ten partial seasons. Each result was assessed twice in paired families. These data cannot establish CL-specific calibration in isolation. Each of the 20 folds used a 27-setting tuning grid and separate fit, temperature, selection and assessment roles. No assessment outcome entered training, calibration, view selection or rating updates.

The [prior selection checks](selection.csv) chose the proposed band calibration in 17 folds. In the held-out Austrian, German and Portuguese folds, raw Elo was retained under the Brier rule. Portugal also exceeded the prior log loss limit. Venue used temperature calibration in every fold. No challenger was changed in response to the assessment.

Two runs used fresh R 4.6.2 processes per fold. Both used the same approved memberships and the production training functions. The in-memory inputs matched a fresh read of all three production parents. All [20 pairs of serialized outputs](reproducibility.csv) matched byte for byte before scoring. The [audit](audit.json) binds the model code, approval, parents, seeds and fold identities. The [assessment probabilities](assessment_probabilities.csv) contain historical test predictions only.

Run `python3 scripts/verify_club_forward_results.py` from the repository root with the approved sources cached locally. This reads the regulation scores directly from pinned source lines, independently computes every fold metric and the eight statistical gates, and checks all 24 decisions against the registry. It uses R for the frozen random number stream. The R runner verifies model and input integrity. Both local execution sets are retained in the ignored checkpoint directory.

These assessments are now spent for model selection. A revised challenger needs fresh, untouched assessment evidence under the existing policy.
