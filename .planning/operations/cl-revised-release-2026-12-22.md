# Champions League release on 22 December 2026

## Match forecasts

The owner approved production promotion after both independent evaluations passed all 24 required gates. Each assessed the same 340 distinct domestic results in the chronological and cross-league folds. The measured calibration gap of 0.009657 was close to the 0.010000 limit. Those results do not establish accuracy on CL matches.

The [release model card](../../outputs/releases/club/club-v3-4a1b78ff0cbfc6cee30c3b9a/reports/model_card.md) describes the Elo and negative-binomial refit, odds bands, partial draw pooling and 5% raw blend. The ratings use history available before 27 October 2026. All 36 current clubs have connected history. The accepted fixture feed is newer than the training history.

- The selector points to `club-v3-4a1b78ff0cbfc6cee30c3b9a`. The manifest SHA-256 is `fd5f516ff4c1813e70c3392ea71f7d6882c0169467b33a1c9d69ebebe9815a54`.
- Independent production refits had identical bytes. The final live build reproduced all 36 probability triples and raw 41 by 41 score grids. The dashboard displays calibrated match outcomes and raw expected goals and likely scores.
- The accepted source at 02:01:24 UTC contained 108 finished matches, 36 timed fixtures and no pending results. Each club appears twice among the remaining matches.
- Run `20261222T114154Z-2ffbfacc` validated and installed batch `phase21-daa43fc60d493874f51904f3`. Run `20261222T114407Z-b2359bc5` published [the public files](https://github.com/DavidZenz/xGelo/commit/f52193f3ed6d6673da0c0c65c157e2b90afd8f33). All 14 files matched over HTTPS at 11:45:45 UTC.
- The scheduled refresh requests the approved model. An explicit `--cl-forecasts=disabled` overrides that selection. The publication controller only pushes validated competition pages.

## Tournament forecasts

The original publication failed with `rank_parent_mismatch`. The rank table carried the league simulation ID after the knockout simulation assigned a new ID to the full tournament. The production export now compares every rank field by iteration and club, rebinds the table to the full run and passes the result through the existing writer and independent reader. The approved policy, reader and release gates are unchanged.

The recovery retained the 11:47:46 UTC cutoff, seed 20260921 and run `ucl-full-34b7e60bc5ce6c7f6c5bc4e83c5df37e`. All 360,000 rows matched the saved ranks. Only the run ID changed. The other 16 data files matched byte for byte. The original generation remains in place. The former pointer, failed diagnostic and validation log are under `logs/competition-refresh/recovery-38f43caa363c75a03384de74/`. The current diagnostic records recovery after validation and grants no forecast authority.

- The independent reader and its second validation passed for manifest `38f43caa363c75a03384de7467116b20e8119eb946dea28b443815a1954d1422`. Seven targeted R suites and 118 refresh tests passed.
- All 1,296 rank counts and 288 progression counts matched the 10,000 simulations. The 230,000 knockout ties produced exactly 10,000 champions. The 36 published match predictions stayed unchanged.
- Run `20261222T191052Z-0f7d59b3` staged and validated batch `phase21-c56dfbfde9773d9c8f1390b3`. Run `20261222T210719Z-733bd519` published [the validated dashboards](https://github.com/DavidZenz/xGelo/commit/7a6f6cc91842023d4b42eed27736cb552d592187). All 14 files matched over HTTPS at 22:07:22 UTC. The public page showed the simulation count, pre-draw explanation and winner probabilities.
- The example bracket illustrates one possible draw. Intervals describe Monte Carlo sampling error only. Reusing the simulations leaves the separate repeat-run reproducibility check open.

Use the scheduled controller or `Rscript --vanilla scripts/refresh_ucl_outcomes.R --simulations=10000` for fresh builds. The controller allows four hours for construction and validation. Direct use of the pinned low-level builder with `--write` bypasses the production rank correction. To reuse an eligible generation, run `python3 -B scripts/competition_refresh.py --restage-only --cl-forecasts=approved --skip-push` and check both forecast statuses before publishing.

## Review and reproduction

The current tournament decision is in [owner_review.json](../../data/competition/rules/reviews/ucl-forecast-policy-v1/owner_review.json). The original policy text describes the pre-approval state. The updated decision covers the 41-file inventory, including the publication reader. The previous decision and its 40-file inventory are archived in `previous-40`. All six assumptions remain unchanged.

For historical replay use a separate checkout at `78ec889` with the reviewed input snapshots, accepted source generation and both runs' local fold checkpoints. Run `python3 -B scripts/verify_club_revised_results.py` there. The original review hashes include the previous selector. Its byte-exact copy is in `reports/evaluation_selector.csv` in the promoted release. Never replace the production selector for a historical test.

To independently rebuild, copy the two release scripts and promotion receipt from `6b479fb` into that evaluation checkout. Run `Rscript --vanilla scripts/stage_revised_club_release.R /absolute/path/to/production-checkout` there. It obtains the production code hashes from the target checkout, checks both refits and the original evaluation, and writes a private stage. Compare its manifest to the pinned release before any installation.

The sealed historical test for retained and candidate goal means uses the evaluation checkout's selector via `XGELO_PROJECT_ROOT`. The pending-policy test in `test_ucl_live_outcomes.R` requires a clean R process without the approved policy module loaded into the global environment. Both passed separately. Running them together against the promoted selector fails these historical assumptions. The current production tests separately check the approved inventory, live calibration, coverage and rejection of altered releases. The refresh suite passed 118 tests.
